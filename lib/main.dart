import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_functions/firebase_functions.dart';
import 'firebase_options.dart';

final db = FirebaseFirestore.instance;
const flow = ['placed', 'accepted', 'out for delivery', 'delivered'];
Future<Map<String, dynamic>> cfg() async => (await db.doc('settings/shop').get()).data() ?? {};
num rateOf(Map<String, dynamic> c) => c['rate'] ?? 10;
Future<XFile?> pick() => ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 80);
Future<String> uploadPic(XFile f) async {
  final ref = FirebaseStorage.instance.ref('products/${DateTime.now().millisecondsSinceEpoch}.jpg');
  await ref.putData(await f.readAsBytes(), SettableMetadata(contentType: 'image/jpeg'));
  return ref.getDownloadURL();
}

Widget bannerStrip() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db.collection('banners').snapshots(),
      builder: (c, s) {
        final docs = s.data?.docs ?? [];
        final items = docs.isEmpty
            ? [<String, dynamic>{'title': 'Groceries in one minute', 'sub': 'Add items, place the order and send it on WhatsApp.', 'c': 's'}]
            : docs.map((d) => d.data()).toList();
        return SizedBox(
          height: 120,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(8),
            children: items.map((b) {
              final g = b['c'] == 'g';
              final fg = g ? Colors.white : const Color(0xFF1F2A1C);
              return Container(
                width: 300,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: g ? const Color(0xFF1F7A4D) : const Color(0xFFF2A900), borderRadius: BorderRadius.circular(20)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${b['title']}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: fg)),
                  Text('${b['sub'] ?? ''}', style: TextStyle(color: fg)),
                ]),
              );
            }).toList(),
          ),
        );
      },
    );

final messengerKey = GlobalKey<ScaffoldMessengerState>();
String? _pushRole;

Future<void> setupPush(String role) async {
  if (_pushRole == role) return;
  _pushRole = role;
  final m = FirebaseMessaging.instance;
  try {
    if (role == 'delivery' || role == 'admin') {
      await m.requestPermission();
      await m.subscribeToTopic(role);
      await m.unsubscribeFromTopic(role == 'admin' ? 'delivery' : 'admin');
    } else {
      await m.unsubscribeFromTopic('delivery');
      await m.unsubscribeFromTopic('admin');
    }
  } catch (_) {}
}

Future<void> stopPush() async {
  _pushRole = null;
  try {
    await FirebaseMessaging.instance.unsubscribeFromTopic('delivery');
    await FirebaseMessaging.instance.unsubscribeFromTopic('admin');
  } catch (_) {}
}

typedef Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  FirebaseMessaging.onMessage.listen((msg) {
    messengerKey.currentState?.showSnackBar(SnackBar(content: Text(msg.notification?.body ?? 'New order')));
  });
  runApp(MaterialApp(
    scaffoldMessengerKey: messengerKey,
    title: 'Chotu Mart',
    theme: ThemeData(colorSchemeSeed: const Color(0xFF1F7A4D), scaffoldBackgroundColor: const Color(0xFFFFF8E7), useMaterial3: true),
    home: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (c, s) => s.data == null ? const Login() : Home(s.data!),
    ),
  ));
}

AppBar bar(String t, [PreferredSizeWidget? b]) => AppBar(title: Text(t), bottom: b, actions: [
      IconButton(icon: const Icon(Icons.logout), onPressed: () async { await stopPush(); await FirebaseAuth.instance.signOut(); })
    ]);
const loader = Scaffold(body: Center(child: CircularProgressIndicator()));

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginS();
}

class _LoginS extends State<Login> {
  final e = TextEditingController(), p = TextEditingController();
  String err = '';
  Future<void> go(bool reg) async {
    try {
      final a = FirebaseAuth.instance;
      if (reg) {
        final c = await a.createUserWithEmailAndPassword(email: e.text.trim(), password: p.text);
        await db.doc('users/${c.user!.uid}').set({'email': e.text.trim(), 'role': 'customer'});
      } else {
        await a.signInWithEmailAndPassword(email: e.text.trim(), password: p.text);
      }
    } on FirebaseAuthException catch (x) {
      setState(() => err = x.message ?? 'Error');
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Chotu Mart', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
              TextField(controller: e, decoration: const InputDecoration(labelText: 'Email')),
              TextField(controller: p, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
              Text(err, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => go(false), child: const Text('Sign in')),
              TextButton(onPressed: () => go(true), child: const Text('Create customer account')),
            ]),
          ),
        ),
      );
}

class Home extends StatelessWidget {
  final User u;
  const Home(this.u, {super.key});
  @override
  Widget build(BuildContext c) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: db.doc('users/${u.uid}').snapshots(),
        builder: (c, s) {
          if (!s.hasData) return loader;
          final r = s.data!.data()?['role'] ?? 'customer';
          WidgetsBinding.instance.addPostFrameCallback((_) => setupPush(r.toString()));
          return r == 'admin' ? const AdminPage() : r == 'delivery' ? const DeliveryPage() : const CustomerPage();
        },
      );
}

Widget orderTile(Doc d, [Widget? trailing]) {
  final o = d.data();
  final items = (o['items'] as List).map((i) => '${i['qty']}× ${i['name']}').join(', ');
  return Card(
    child: ListTile(
      title: Text('${o['name']} · ₹${o['total']} · ${o['status']}'),
      subtitle: Text('${o['phone']}\n${o['address']}\n$items'),
      isThreeLine: true,
      trailing: trailing,
    ),
  );
}

class CustomerPage extends StatefulWidget {
  const CustomerPage({super.key});
  @override
  State<CustomerPage> createState() => _CS();
}

class _CS extends State<CustomerPage> {
  int i = 0;
  final cart = <String, Map<String, dynamic>>{};
  final n = TextEditingController(), ph = TextEditingController(), ad = TextEditingController();
  num get total => cart.values.fold<num>(0, (a, v) => a + v['price'] * v['q']);

  void add(String id, Map d) => setState(() => cart.update(id, (v) {
        v['q']++;
        return v;
      }, ifAbsent: () => {'name': d['name'], 'price': d['price'], 'q': 1}));

  Future<void> place() async {
    if (cart.isEmpty || n.text.isEmpty || ph.text.isEmpty || ad.text.isEmpty) return;
    final items = cart.values.map((v) => '- ${v['q']} x ${v['name']}').join('\n');
    final sum = total;
    final ref = await db.collection('orders').add({
      'customerId': FirebaseAuth.instance.currentUser!.uid,
      'name': n.text, 'phone': ph.text, 'address': ad.text,
      'items': cart.values.map((v) => {'name': v['name'], 'qty': v['q'], 'price': v['price']}).toList(),
      'total': total, 'status': 'placed', 'createdAt': FieldValue.serverTimestamp(),
    });
    final wa = ((await cfg())['wa'] ?? '').toString();
    if (wa.isNotEmpty) {
      final text = 'New order #${ref.id.substring(0, 5).toUpperCase()}\n${n.text} (${ph.text})\n${ad.text}\n$items\nTotal ₹$sum (pay on delivery)';
      await launchUrl(Uri.parse('https://wa.me/$wa?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
    }
    setState(() { cart.clear(); i = 2; });
  }

  Widget shop() => Column(children: [bannerStrip(), Expanded(child: grid())]);

  Widget grid() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('products').snapshots(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return GridView.count(
            crossAxisCount: 2, padding: const EdgeInsets.all(8), childAspectRatio: 1.1,
            children: s.data!.docs.map((d) {
              final p = d.data();
              return Card(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  (p['img'] ?? '').toString().isNotEmpty
                      ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(p['img'], height: 64, width: 64, fit: BoxFit.cover))
                      : Text(p['emoji'] ?? '🛒', style: const TextStyle(fontSize: 36)),
                  Text(p['name']),
                  Text('₹${p['price']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  p['inStock'] == false
                      ? const Text('Out of stock')
                      : FilledButton.tonal(onPressed: () => add(d.id, p), child: Text('Add${cart[d.id] != null ? ' (${cart[d.id]!['q']})' : ''}')),
                ]),
              );
            }).toList(),
          );
        },
      );

  Widget cartTab() => ListView(padding: const EdgeInsets.all(12), children: [
        ...cart.entries.map((e) => ListTile(
              title: Text(e.value['name']),
              subtitle: Text('₹${e.value['price']} × ${e.value['q']}'),
              trailing: IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => setState(() { if (--e.value['q'] <= 0) cart.remove(e.key); })),
            )),
        Text('Total ₹$total', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        TextField(controller: n, decoration: const InputDecoration(labelText: 'Name')),
        TextField(controller: ph, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
        TextField(controller: ad, decoration: const InputDecoration(labelText: 'Building and flat, e.g. Tower B, 304')),
        const SizedBox(height: 12),
        FilledButton(onPressed: place, child: const Text('Place order and send on WhatsApp')),
      ]);

  Widget orders() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('orders').where('customerId', isEqualTo: FirebaseAuth.instance.currentUser!.uid).snapshots(),
        builder: (c, s) => ListView(children: (s.data?.docs ?? []).map((d) => orderTile(d)).toList()),
      );

  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: bar('Chotu Mart'),
        body: [shop(), cartTab(), orders()][i],
        bottomNavigationBar: NavigationBar(selectedIndex: i, onDestinationSelected: (v) => setState(() => i = v), destinations: [
          const NavigationDestination(icon: Icon(Icons.store), label: 'Shop'),
          NavigationDestination(icon: Badge(label: Text('${cart.length}'), child: const Icon(Icons.shopping_cart)), label: 'Cart'),
          const NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Orders'),
        ]),
      );
}

class DeliveryPage extends StatelessWidget {
  const DeliveryPage({super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: bar('Deliveries'),
        body: Column(children: [
          FutureBuilder<Map<String, dynamic>>(
            future: cfg(),
            builder: (c, cf) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('orders').where('courierId', isEqualTo: FirebaseAuth.instance.currentUser!.uid).where('status', isEqualTo: 'delivered').snapshots(),
              builder: (c, s) {
                final k = s.data?.docs.length ?? 0;
                final rate = rateOf(cf.data ?? {});
                return Card(
                  color: const Color(0xFF1F7A4D),
                  child: ListTile(
                    title: Text('Your earnings ₹${k * rate}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                    subtitle: Text('$k delivered × ₹$rate', style: const TextStyle(color: Colors.white)),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('orders').where('status', whereIn: flow.sublist(0, 3)).snapshots(),
              builder: (c, s) => ListView(
                children: (s.data?.docs ?? []).map((d) {
                  final st = d['status'] as String;
                  final next = flow[flow.indexOf(st) + 1];
                  return orderTile(d, TextButton(
                    onPressed: () => d.reference.update({'status': next, 'courierId': FirebaseAuth.instance.currentUser!.uid, 'courierName': FirebaseAuth.instance.currentUser!.email ?? 'Delivery', if (next == 'delivered') 'deliveredAt': FieldValue.serverTimestamp()}),
                    child: Text('Mark\n$next', textAlign: TextAlign.center),
                  ));
                }).toList(),
              ),
            ),
          ),
        ]),
      );
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});

  Future<void> addProduct(BuildContext c) async {
    final n = TextEditingController(), p = TextEditingController(), e = TextEditingController();
    XFile? pic;
    await showDialog(
      context: c,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Add product'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: n, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: p, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price')),
            TextField(controller: e, decoration: const InputDecoration(labelText: 'Category')),
            TextButton.icon(
              icon: const Icon(Icons.photo),
              label: Text(pic == null ? 'Choose photo (optional)' : 'Photo selected'),
              onPressed: () async { final f = await pick(); set(() => pic = f); },
            ),
          ]),
          actions: [
            FilledButton(onPressed: () async {
              final img = pic == null ? '' : await uploadPic(pic!);
              await db.collection('products').add({'name': n.text, 'price': num.tryParse(p.text) ?? 0, 'cat': e.text.isEmpty ? 'Other' : e.text, 'img': img, 'inStock': true});
              if (c.mounted) Navigator.pop(c);
            }, child: const Text('Save')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => DefaultTabController(
        length: 6,
        child: Scaffold(
          appBar: bar('Admin', const TabBar(isScrollable: true, tabs: [Tab(text: 'Products'), Tab(text: 'Orders'), Tab(text: 'Staff'), Tab(text: 'Payouts'), Tab(text: 'Banners'), Tab(text: 'ChatGPT')])),
          floatingActionButton: FloatingActionButton(onPressed: () => addProduct(c), child: const Icon(Icons.add)),
          body: TabBarView(children: [
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('products').snapshots(),
              builder: (c, s) => ListView(
                children: (s.data?.docs ?? []).map((d) => ListTile(
                      title: Text('${d['emoji'] ?? ''} ${d['name']} · ₹${d['price']}'),
                      leading: Switch(value: d['inStock'] != false, onChanged: (v) => d.reference.update({'inStock': v})),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.photo_camera), onPressed: () async { final f = await pick(); if (f != null) d.reference.update({'img': await uploadPic(f)}); }),
                        IconButton(icon: const Icon(Icons.delete), onPressed: () => d.reference.delete()),
                      ]),
                    )).toList(),
              ),
            ),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('orders').snapshots(),
              builder: (c, s) => ListView(children: (s.data?.docs ?? []).map((d) => orderTile(d)).toList()),
            ),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('users').snapshots(),
              builder: (c, s) => ListView(
                children: (s.data?.docs ?? []).map((d) => ListTile(
                      title: Text(d['email']),
                      trailing: DropdownButton<String>(
                        value: d['role'],
                        items: ['customer', 'delivery', 'admin'].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                        onChanged: (v) => d.reference.update({'role': v}),
                      ),
                    )).toList(),
              ),
            ),
            const PayoutsTab(),
            const BannersTab(),
            const ChatGptAdminTab(),
          ]),
        ),
      );
}

class ChatGptAdminTab extends StatefulWidget {
  const ChatGptAdminTab({super.key});

  @override
  State<ChatGptAdminTab> createState() => _ChatGptAdminTabState();
}

class _ChatGptAdminTabState extends State<ChatGptAdminTab> {
  final prompt = TextEditingController();
  String answer = '';
  bool loading = false;

  Future<void> run(String mode) async {
    final text = prompt.text.trim();
    if (text.isEmpty && mode == 'answer') return;
    setState(() {
      loading = true;
      answer = '';
    });
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('chatGptAdmin');
      final result = await callable.call<Map<String, dynamic>>({
        'mode': mode,
        'prompt': text,
      });
      setState(() => answer = (result.data['answer'] ?? '').toString());
    } on FirebaseFunctionsException catch (e) {
      setState(() => answer = e.message ?? e.code);
    } catch (e) {
      setState(() => answer = 'Could not reach ChatGPT: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ChatGPT admin tools', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.tonal(
              onPressed: loading ? null : () => run('summarize_orders'),
              child: const Text('Summarize open orders'),
            ),
            FilledButton.tonal(
              onPressed: loading ? null : () => run('draft_product'),
              child: const Text('Draft product description'),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: prompt,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Product details or question',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: loading ? null : () => run('answer'),
            child: loading
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Ask ChatGPT'),
          ),
          const SizedBox(height: 16),
          if (answer.isNotEmpty) Card(child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(answer))),
        ],
      );
}

class PayoutsTab extends StatefulWidget {
  const PayoutsTab({super.key});
  @override
  State<PayoutsTab> createState() => _PT();
}

class _PT extends State<PayoutsTab> {
  final wa = TextEditingController(), rate = TextEditingController(text: '10');
  @override
  void initState() {
    super.initState();
    cfg().then((c) => setState(() { wa.text = (c['wa'] ?? '').toString(); rate.text = '${rateOf(c)}'; }));
  }

  @override
  Widget build(BuildContext c) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: db.collection('orders').where('status', isEqualTo: 'delivered').snapshots(),
        builder: (c, s) {
          final by = <String, int>{};
          for (final d in s.data?.docs ?? []) { by[d['courierName'] ?? 'Delivery'] = (by[d['courierName'] ?? 'Delivery'] ?? 0) + 1; }
          final r = num.tryParse(rate.text) ?? 10;
          return ListView(padding: const EdgeInsets.all(12), children: [
            const Text('Delivery partner payouts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ...by.entries.map((e) => ListTile(title: Text(e.key), trailing: Text('${e.value} orders · ₹${e.value * r}'))),
            const Divider(),
            TextField(controller: wa, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Shop WhatsApp number with country code, e.g. 919876543210')),
            TextField(controller: rate, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Commission per delivered order (₹)')),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => db.doc('settings/shop').set({'wa': wa.text.replaceAll(RegExp(r'\D'), ''), 'rate': num.tryParse(rate.text) ?? 10}),
              child: const Text('Save settings'),
            ),
          ]);
        },
      );
}


class BannersTab extends StatelessWidget {
  const BannersTab({super.key});

  Future<void> add(BuildContext c) async {
    final t = TextEditingController(), u = TextEditingController();
    bool green = false;
    await showDialog(
      context: c,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Add banner'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: t, decoration: const InputDecoration(labelText: 'Title')),
            TextField(controller: u, decoration: const InputDecoration(labelText: 'Short line')),
            SwitchListTile(title: const Text('Green banner'), value: green, onChanged: (v) => set(() => green = v)),
          ]),
          actions: [
            FilledButton(onPressed: () async {
              if (t.text.isNotEmpty) await db.collection('banners').add({'title': t.text, 'sub': u.text, 'c': green ? 'g' : 's', 'at': FieldValue.serverTimestamp()});
              if (c.mounted) Navigator.pop(c);
            }, child: const Text('Save')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(icon: const Icon(Icons.add), label: const Text('Add banner'), onPressed: () => add(c))),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection('banners').snapshots(),
            builder: (c, s) => ListView(
              children: (s.data?.docs ?? []).map((d) => ListTile(
                    title: Text(d['title']),
                    subtitle: Text('${d['sub'] ?? ''}'),
                    trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () => d.reference.delete()),
                  )).toList(),
            ),
          ),
        ),
      ]);
}
