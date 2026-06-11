import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../widgets/edit_profile_modal.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _bioController = TextEditingController();
  bool _loading = false;

  User? get _user => FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _ensureVerifiedAndLoad();
  }

  Future<void> _ensureVerifiedAndLoad() async {
    final u = _user;
    if (u != null) {
      try {
        await u.reload();
        final reloaded = FirebaseAuth.instance.currentUser;
        debugPrint('EditProfile: Email verified: ${reloaded?.emailVerified}');
        if (reloaded != null && !reloaded.emailVerified) {
          debugPrint('EditProfile: Blocking access because email is not verified');
          await FirebaseAuth.instance.signOut();
          if (!mounted) return;
          AppSnackbar.showError(context, 'Please verify your email before signing in.');
          Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
          return;
        }
      } catch (_) {}
    }
    await _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = _user;
    if (user == null) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    final data = doc.data() ?? {};
    _fullNameController.text = (data['fullName'] as String?) ?? (data['name'] as String?) ?? '';
    _phoneController.text = (data['phoneNumber'] as String?) ?? '';
    _bioController.text = (data['bio'] as String?) ?? '';
    setState(() {});
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = _user;
    if (user == null) return;
    setState(() => _loading = true);
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
      await ref.set({
        'fullName': _fullNameController.text.trim(),
        'phoneNumber': _phoneController.text.trim(),
        // photoUrl handled by the EditProfileModal which uploads to Storage
        'bio': _bioController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (!mounted) return;
      AppSnackbar.showSuccess(context, 'Profile updated');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, 'Failed to save: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // This page is deprecated — prefer the modal edit flow available from the Profile page.
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('The standalone Edit Profile page is deprecated.', style: GoogleFonts.poppins(fontSize: 16)),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  final res = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, backgroundColor: Colors.transparent, builder: (_) => const EditProfileModal());
                  if (res == true) AppSnackbar.showSuccess(context, 'Profile updated');
                },
                child: const Text('Open Edit Profile Modal'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
