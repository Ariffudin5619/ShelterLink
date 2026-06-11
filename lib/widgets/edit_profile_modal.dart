import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';

class EditProfileModal extends StatefulWidget {
  const EditProfileModal({super.key});

  @override
  State<EditProfileModal> createState() => _EditProfileModalState();
}

class _EditProfileModalState extends State<EditProfileModal> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();

  User? get _user => FirebaseAuth.instance.currentUser;
  String? _photoUrl;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final u = _user;
    if (u == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(u.uid).get();
    final data = doc.data() ?? {};
    _fullNameCtrl.text = (data['fullName'] as String?) ?? (data['name'] as String?) ?? '';
    _phoneCtrl.text = (data['phoneNumber'] as String?) ?? '';
    _bioCtrl.text = (data['bio'] as String?) ?? '';
    _photoUrl = (data['photoUrl'] as String?) ?? '';
    setState(() {});
  }

  Future<void> _pick(ImageSource src) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: src, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
      if (picked == null) return;
      setState(() => _loading = true);
      final file = File(picked.path);
      await _uploadFile(file);
    } catch (e) {
      AppSnackbar.showError(context, 'Image pick failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uploadFile(File file) async {
    final u = _user;
    if (u == null) return;
    final ref = FirebaseStorage.instance.ref().child('profile_photos').child(u.uid).child('profile.jpg');
    try {
      // replace existing file
      await ref.putFile(file);
      final url = await ref.getDownloadURL();
      _photoUrl = url;
      setState(() {});
    } catch (e) {
      AppSnackbar.showError(context, 'Upload failed: $e');
    }
  }

  Future<void> _removePhoto() async {
    final u = _user;
    if (u == null) return;
    final ref = FirebaseStorage.instance.ref().child('profile_photos').child(u.uid).child('profile.jpg');
    try {
      await ref.delete();
    } catch (_) {}
    _photoUrl = '';
    setState(() {});
  }

  bool _validPhone(String v) {
    final s = v.replaceAll(RegExp(r'[^0-9+]'), '');
    return s.length >= 7 && s.length <= 15;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final u = _user;
    if (u == null) return;
    setState(() => _loading = true);
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(u.uid);
      await ref.set({
        'fullName': _fullNameCtrl.text.trim(),
        'name': _fullNameCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'phoneNumber': _phoneCtrl.text.trim(),
        'bio': _bioCtrl.text.trim(),
        'photoUrl': _photoUrl ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Try updating FirebaseAuth displayName for consistency
      try {
        await u.updateDisplayName(_fullNameCtrl.text.trim());
      } catch (_) {}

      if (!mounted) return;
      AppSnackbar.showSuccess(context, 'Profile updated successfully');
      Navigator.of(context).pop(true);
    } catch (e) {
      AppSnackbar.showError(context, 'Failed to save profile: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uid = _user?.uid ?? '';
    final initials = (_fullNameCtrl.text.isNotEmpty ? _fullNameCtrl.text[0] : 'U').toUpperCase();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(top: 8.0),
        child: FractionallySizedBox(
          heightFactor: 0.92,
          child: Material(
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 14),
                  Text('Edit Profile', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  // Avatar and photo actions
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: theme.colorScheme.primary.withOpacity(0.12),
                    backgroundImage: (_photoUrl != null && _photoUrl!.isNotEmpty) ? NetworkImage(_photoUrl!) as ImageProvider : null,
                    child: (_photoUrl == null || _photoUrl!.isEmpty) ? Text(initials, style: GoogleFonts.poppins(fontSize: 36, fontWeight: FontWeight.w700, color: theme.colorScheme.onPrimary)) : null,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    children: [
                      TextButton.icon(onPressed: () => _pick(ImageSource.camera), icon: const Icon(Icons.camera_alt), label: const Text('Take Photo')),
                      TextButton.icon(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Choose From Gallery')),
                      TextButton.icon(onPressed: _photoUrl == null || _photoUrl!.isEmpty ? null : _removePhoto, icon: const Icon(Icons.delete_outline), label: const Text('Remove Photo')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 8),
                            Text('Email', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextFormField(initialValue: _user?.email ?? '', enabled: false, decoration: const InputDecoration(filled: true)),
                            const SizedBox(height: 12),
                            Text('Full Name', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextFormField(controller: _fullNameCtrl, decoration: const InputDecoration(filled: true, hintText: 'Your full name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter your name' : null),
                            const SizedBox(height: 12),
                            Text('Phone Number', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextFormField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(filled: true, hintText: '+60 12 345 6789'), validator: (v) => (v == null || v.trim().isEmpty) ? null : (_validPhone(v) ? null : 'Enter a valid phone number')),
                            const SizedBox(height: 12),
                            Text('Emergency Information', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            TextFormField(controller: _bioCtrl, maxLines: 4, decoration: const InputDecoration(filled: true, hintText: 'Medical conditions, allergies, special needs')),
                            const SizedBox(height: 18),
                            ElevatedButton(
                              onPressed: _loading ? null : _save,
                              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                              child: _loading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Save Profile'),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
