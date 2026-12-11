part of 'main.dart';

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
        length: 5,
        child: Scaffold(
          appBar: bar('Admin', const TabBar(isScrollable: true, tabs: [Tab(text: 'Products'), Tab(text: 'Orders'), Tab(text: 'Staff'), Tab(text: 'Payouts'), Tab(text: 'Banners')])),
          floatingActionButton: FloatingActionButton(onPressed: () => addProduct(c), child: const Icon(Icons.add)),
          body: TabBarView(children: [
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: db.collection('products').snapshots(),
              builder: (c, s) => ListView(
                children: (s.data?.docs ?? []).map((d) => ListTile(
                      title: Text('${d.data()['emoji'] ?? ''} ${d['name']} · ₹${d['price']}'),
                      leading: Switch(value: d.data()['inStock'] != false, onChanged: (v) => d.reference.update({'inStock': v})),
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
                      title: Text('${d.data()['email'] ?? ''}'),
                      trailing: DropdownButton<String>(
                        value: ['customer', 'delivery', 'admin'].contains(d.data()['role']) ? d.data()['role'] as String : 'customer',
                        items: ['customer', 'delivery', 'admin'].map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                        onChanged: (v) => d.reference.update({'role': v}),
                      ),
                    )).toList(),
              ),
            ),
            const PayoutsTab(),
            const BannersTab(),
          ]),
        ),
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
          for (final d in s.data?.docs ?? <Doc>[]) {
            final k = (d.data()['courierName'] ?? 'Delivery').toString();
            by[k] = (by[k] ?? 0) + 1;
          }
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
                    subtitle: Text('${d.data()['sub'] ?? ''}'),
                    trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () => d.reference.delete()),
                  )).toList(),
            ),
          ),
        ),
      ]);
}
