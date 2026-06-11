import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';

class SavedSheltersPage extends StatelessWidget {
  const SavedSheltersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Scaffold(body: Center(child: Text('Please sign in')));
    final coll = FirebaseFirestore.instance.collection('users').doc(user.uid).collection('saved_shelters').orderBy('savedAt', descending: true);

    return Scaffold(
      appBar: AppBar(title: const Text('Saved Shelters')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: coll.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Failed to load'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) return Center(child: Text('No saved shelters', style: GoogleFonts.poppins(color: Colors.grey[700])));

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final d = docs[index];
              final data = d.data();
              final name = data['shelterName'] as String? ?? 'Unnamed';
              final id = data['shelterId'] as String? ?? d.id;
              return Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 6,
                child: ListTile(
                  title: Text(name, style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                  subtitle: Text('Saved', style: GoogleFonts.poppins(color: Colors.grey[600])),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _confirmRemove(context, d.id, user.uid),
                  ),
                  onTap: () => Navigator.pushNamed(context, '/shelter_detail', arguments: {'id': id}),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _confirmRemove(BuildContext context, String docId, String uid) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(title: const Text('Remove saved shelter'), content: const Text('Remove this shelter from your saved list?'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove'))]));
    if (ok != true) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).collection('saved_shelters').doc(docId).delete();
      if (context.mounted) AppSnackbar.showSuccess(context, 'Removed');
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
    }
  }
}
