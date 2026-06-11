import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';

class EmergencyContactsPage extends StatefulWidget {
  const EmergencyContactsPage({super.key});

  @override
  State<EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends State<EmergencyContactsPage> {
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _ensureVerified();
  }

  Future<void> _ensureVerified() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.reload();
      final reloaded = FirebaseAuth.instance.currentUser;
      debugPrint('EmergencyContacts: Email verified: ${reloaded?.emailVerified}');
      if (reloaded != null && !reloaded.emailVerified) {
        debugPrint('EmergencyContacts: Blocking access because email is not verified');
        await FirebaseAuth.instance.signOut();
        if (!mounted) return;
        AppSnackbar.showError(context, 'Please verify your email before signing in.');
        Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
        setState(() => _blocked = true);
        return;
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_blocked) return const SizedBox.shrink();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return Scaffold(body: Center(child: Text('Please sign in')));
    final coll = FirebaseFirestore.instance.collection('users').doc(user.uid).collection('emergency_contacts').orderBy('createdAt', descending: true);

    return Scaffold(
      appBar: AppBar(title: const Text('Emergency Contacts')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: coll.snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Failed to load contacts'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.contact_phone, size: 64, color: Colors.grey[400]),
                const SizedBox(height: 12),
                Text('No emergency contacts', style: GoogleFonts.poppins(color: Colors.grey[600])),
                const SizedBox(height: 8),
                ElevatedButton.icon(onPressed: () => _showAddEdit(context), icon: const Icon(Icons.add), label: const Text('Add Contact'))
              ]),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final d = docs[index];
              final data = d.data();
              return _contactCard(context, d.id, data);
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddEdit(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _contactCard(BuildContext context, String id, Map<String, dynamic> data) {
    final name = data['name'] as String? ?? 'Unnamed';
    final relation = data['relationship'] as String? ?? '';
    final phone = data['phone'] as String? ?? '';
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?')),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(relation, style: GoogleFonts.poppins(color: Colors.grey[700])),
                const SizedBox(height: 6),
                Text(phone, style: GoogleFonts.poppins()),
              ]),
            ),
            IconButton(
              onPressed: () => _showAddEdit(context, id: id, data: data),
              icon: const Icon(Icons.edit),
            ),
            IconButton(
              onPressed: () => _confirmDelete(context, id),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddEdit(BuildContext context, {String? id, Map<String, dynamic>? data}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _ContactForm(id: id, data: data),
      ),
    );
  }

  void _confirmDelete(BuildContext context, String id) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(title: const Text('Delete contact'), content: const Text('Delete this contact?'), actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete'))]));
    if (ok != true) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).collection('emergency_contacts').doc(id).delete();
      if (context.mounted) AppSnackbar.showSuccess(context, 'Contact deleted');
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
    }
  }
}

class _ContactForm extends StatefulWidget {
  final String? id;
  final Map<String, dynamic>? data;
  const _ContactForm({this.id, this.data});

  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _relation = TextEditingController();
  final _phone = TextEditingController();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.data != null) {
      _name.text = widget.data!['name'] as String? ?? '';
      _relation.text = widget.data!['relationship'] as String? ?? '';
      _phone.text = widget.data!['phone'] as String? ?? '';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _relation.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    setState(() => _loading = true);
    final coll = FirebaseFirestore.instance.collection('users').doc(user.uid).collection('emergency_contacts');
    try {
      if (widget.id == null) {
        await coll.add({
          'name': _name.text.trim(),
          'relationship': _relation.text.trim(),
          'phone': _phone.text.trim(),
          'createdAt': FieldValue.serverTimestamp(),
        });
        if (context.mounted) AppSnackbar.showSuccess(context, 'Contact added');
      } else {
        await coll.doc(widget.id).set({
          'name': _name.text.trim(),
          'relationship': _relation.text.trim(),
          'phone': _phone.text.trim(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        if (context.mounted) AppSnackbar.showSuccess(context, 'Contact updated');
      }
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.id == null ? 'Add Contact' : 'Edit Contact', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Form(
          key: _formKey,
          child: Column(children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()), validator: (v) => (v==null || v.trim().isEmpty) ? 'Enter name' : null),
            const SizedBox(height: 8),
            TextFormField(controller: _relation, decoration: const InputDecoration(labelText: 'Relationship', border: OutlineInputBorder())),
            const SizedBox(height: 8),
            TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder()), validator: (v) => (v==null || v.trim().isEmpty) ? 'Enter phone' : null),
            const SizedBox(height: 12),
            Row(children: [Expanded(child: FilledButton(onPressed: _loading ? null : _save, child: _loading ? const SizedBox(width:20,height:20,child:CircularProgressIndicator()) : const Text('Save')))]),
          ]),
        )
      ]),
    );
  }
}
