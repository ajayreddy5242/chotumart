const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");

admin.initializeApp();
const openAiKey = defineSecret("OPENAI_API_KEY");

async function requireAdmin(auth) {
  if (!auth?.uid) throw new HttpsError("unauthenticated", "Sign in required.");
  const user = await admin.firestore().doc(`users/${auth.uid}`).get();
  if (user.data()?.role !== "admin") {
    throw new HttpsError("permission-denied", "Admin access required.");
  }
}

async function openAiAnswer(apiKey, systemPrompt, userPrompt) {
  const response = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      "Authorization": `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model: "gpt-4o-mini",
      messages: [
        { role: "system", content: systemPrompt },
        { role: "user", content: userPrompt },
      ],
      temperature: 0.3,
    }),
  });

  const body = await response.json();
  if (!response.ok) {
    throw new HttpsError("internal", body.error?.message || "ChatGPT request failed.");
  }
  return body.choices?.[0]?.message?.content?.trim() || "No response returned.";
}

exports.chatGptAdmin = onCall({ secrets: [openAiKey], region: "us-central1" }, async (request) => {
  await requireAdmin(request.auth);
  if (!openAiKey.value()) throw new HttpsError("failed-precondition", "OPENAI_API_KEY is not configured.");

  const mode = request.data?.mode;
  const prompt = String(request.data?.prompt || "").slice(0, 3000);
  let systemPrompt;
  let userPrompt;

  if (mode === "summarize_orders") {
    const snapshot = await admin.firestore().collection("orders").get();
    const openOrders = snapshot.docs
      .map((doc) => ({ id: doc.id, ...doc.data() }))
      .filter((order) => order.status !== "delivered")
      .slice(0, 100);
    systemPrompt = "You are an operations assistant for a grocery delivery store. Summarize open orders, highlight urgent or unusual issues, and suggest the next actions.";
    userPrompt = JSON.stringify(openOrders);
  } else if (mode === "draft_product") {
    systemPrompt = "Write concise, accurate grocery product descriptions for Chotu Mart. Do not invent ingredients, quantities, or prices.";
    userPrompt = prompt || "Create a brief customer-facing description for a grocery product.";
  } else if (mode === "answer") {
    systemPrompt = "Answer briefly and accurately as a grocery store administrator. Do not invent store data.";
    userPrompt = prompt;
  } else {
    throw new HttpsError("invalid-argument", "Unknown ChatGPT mode.");
  }

  const answer = await openAiAnswer(openAiKey.value(), systemPrompt, userPrompt);
  return { answer };
});
