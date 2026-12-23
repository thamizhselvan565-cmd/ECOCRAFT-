import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

// ECO CRAFT - sends saved table designs to Firebase and shows them live on the owner's phone.
// Put this file in lib/orders.dart

const _primary = Color(0xFF1A6340);
const _bg = Color(0xFFF1F5EE);

/// CUSTOMER SIDE: call this from "Save my design".
class OrderService {
  static Future<void> saveDesign(Map<String, dynamic> design) async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user!;
    await FirebaseFirestore.instance.collection('orders').add({
      ...design,
      'customerId': user.uid,
      'status': 'new',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

/// OWNER SIDE: open this screen from a hidden button (for example, long-press
/// the app title). It asks you to sign in, then shows all orders live.
class OwnerOrdersGate extends StatelessWidget {
  const OwnerOrdersGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        final user = snap.data;
        if (user == null || user.isAnonymous) return const _OwnerLogin();
        return const OwnerOrdersScreen();
      },
    );
  }
}

class _OwnerLogin extends StatefulWidget {
  const _OwnerLogin();

  @override
  State<_OwnerLogin> createState() => _OwnerLoginState();
}

class _OwnerLoginState extends State<_OwnerLogin> {
  final email = TextEditingController();
  final password = TextEditingController();
  String? error;
  bool busy = false;

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email.text.trim(), password: password.text);
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.message ?? 'Sign-in failed');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(title: const Text('Owner sign in')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _primary),
                onPressed: busy ? null : _signIn,
                child: Text(busy ? 'Signing in...' : 'Sign in'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OwnerOrdersScreen extends StatelessWidget {
  const OwnerOrdersScreen({super.key});

  String _when(dynamic ts) {
    if (ts is! Timestamp) return 'just now';
    final d = ts.toDate().toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}  ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection('orders')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('Table orders'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Could not load orders:\n${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No orders yet'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i].data();
              final done = d['status'] == 'done';
              return Card(
                child: ListTile(
                  title: Text(
                      '${d['shape']} table · ${d['size_cm']} cm wide · ${d['height_cm']} cm high'),
                  subtitle: Text(
                      'Top: ${d['top_colour']} · ${d['top_thickness_cm']} cm thick\n'
                      'Legs: ${d['leg_colour']} ${d['leg_material']}\n'
                      'About ${d['weight_kg']} kg · ${_when(d['createdAt'])}'),
                  isThreeLine: true,
                  trailing: done
                      ? const Icon(Icons.check_circle, color: _primary)
                      : IconButton(
                          tooltip: 'Mark done',
                          icon: const Icon(Icons.check_circle_outline),
                          onPressed: () =>
                              docs[i].reference.update({'status': 'done'}),
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
