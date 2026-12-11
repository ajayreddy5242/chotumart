# chotumart

## ChatGPT admin tools

The app includes a ChatGPT tab in the admin dashboard. API credentials stay in Firebase
Functions, not in the Flutter app.

1. Install and configure the Firebase CLI.
2. Set the secret:
   `firebase functions:secrets:set OPENAI_API_KEY`
3. Deploy:
   `firebase deploy --only functions`

Only users whose `users/{uid}.role` field is `admin` can call the function.