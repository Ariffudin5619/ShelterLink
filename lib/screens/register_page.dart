import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'verify_email_page.dart';

// Modern Register Page
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _showPassword = false;
  // Field error messages
  String? _nameError;
  String? _emailError;
  String? _phoneError;
  String? _passError;
  String? _confirmError;
  String _passwordStrength = '';

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _passFocus = FocusNode();
  final _confirmFocus = FocusNode();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _passFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmCtrl.text;
    // Clear previous errors
    setState(() {
      _nameError = null;
      _emailError = null;
      _phoneError = null;
      _passError = null;
      _confirmError = null;
    });

    // Local validations
    bool hasError = false;
    if (name.isEmpty) {
      _nameError = 'Please enter your full name';
      hasError = true;
    }
    final emailRegex = RegExp(r"^[\w-.]+@[\w-]+\.[a-zA-Z]{2,}");
    if (email.isEmpty || !emailRegex.hasMatch(email)) {
      _emailError = 'Please enter a valid email address';
      hasError = true;
    }
    if (phone.isNotEmpty) {
      final phoneDigits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      final malayRegex = RegExp(r'^(?:\+60|60|0)?1[0-9]{8,9}\$');
      if (!RegExp(r'^[0-9+\s-]+$').hasMatch(phone) ||
          !malayRegex.hasMatch(phoneDigits)) {
        _phoneError = 'Please enter a valid phone number';
        hasError = true;
      }
    }
    if (pass.length < 6) {
      _passError = 'Password must be at least 6 characters';
      hasError = true;
    }
    if (pass != confirm) {
      _confirmError = 'Passwords do not match';
      hasError = true;
    }
    if (hasError) {
      setState(() {});
      return;
    }

    setState(() => _loading = true);
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: pass,
      );
      final user = cred.user ?? FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('User creation failed');

      // Save profile to Firestore with default role = 'public'
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'fullName': name,
        'email': email,
        'phoneNumber': phone,
        'role': 'public', // default role for new users
        'createdAt': FieldValue.serverTimestamp(),
        'emailVerified': user.emailVerified,
      });

      // Send verification email
      try {
        await user.sendEmailVerification();
        // record verification sent time
        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .update({'verificationSentAt': FieldValue.serverTimestamp()});
        } catch (_) {}
      } catch (_) {}
      // Sign out immediately so the unverified user cannot access protected pages
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      if (!mounted) return;
      AppSnackbar.showError(context, 'Please verify your email before signing in.');
      // Navigate to verification page
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => VerifyEmailPage(email: email)),
      );
    } on FirebaseAuthException catch (e) {
      // Map Firebase errors to field messages
      if (e.code == 'email-already-in-use') {
        setState(() => _emailError = 'This email is already registered');
      } else if (e.code == 'invalid-email') {
        setState(() => _emailError = 'Please enter a valid email address');
      } else if (e.code == 'weak-password') {
        setState(() => _passError = 'Password must be at least 6 characters');
      } else {
        AppSnackbar.showError(context, 'Registration failed: ${e.message}');
      }
    } catch (e) {
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onPasswordChanged(String v) {
    final s = v;
    String strength = 'Weak';
    if (s.length >= 12 &&
        RegExp(r'(?=.*[A-Z])(?=.*[0-9])(?=.*[^A-Za-z0-9])').hasMatch(s))
      strength = 'Strong';
    else if (s.length >= 8 && RegExp(r'(?=.*[0-9])(?=.*[A-Za-z])').hasMatch(s))
      strength = 'Medium';
    else
      strength = 'Weak';
    setState(() => _passwordStrength = strength);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width > 700;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create account'),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      backgroundColor: Theme.of(context).colorScheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isWide ? 640 : width),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 16,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Create an account',
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Full name
                      TextField(
                        focusNode: _nameFocus,
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.person_outline),
                          labelText: 'Full name',
                          labelStyle: TextStyle(
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _nameError != null
                                  ? Colors.red
                                  : (_nameCtrl.text.isNotEmpty
                                        ? Colors.green
                                        : Colors.grey.shade300),
                              width: 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _nameError != null
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          suffixIcon:
                              _nameError == null && _nameCtrl.text.isNotEmpty
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Colors.green,
                                )
                              : null,
                        ),
                        onChanged: (_) => setState(() {
                          if (_nameError != null) _nameError = null;
                        }),
                      ),
                      const SizedBox(height: 6),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _nameError != null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  _nameError!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),

                      // Email
                      TextField(
                        focusNode: _emailFocus,
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.email_outlined),
                          labelText: 'Email',
                          labelStyle: TextStyle(
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _emailError != null
                                  ? Colors.red
                                  : (_emailCtrl.text.isNotEmpty
                                        ? Colors.green
                                        : Colors.grey.shade300),
                              width: 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _emailError != null
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          suffixIcon:
                              _emailError == null && _emailCtrl.text.isNotEmpty
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Colors.green,
                                )
                              : null,
                        ),
                        onChanged: (v) {
                          if (_emailError != null)
                            setState(() => _emailError = null);
                          final emailRegex = RegExp(
                            r"^[\w-.]+@[\w-]+\.[a-zA-Z]{2,}",
                          );
                          if (v.isNotEmpty && !emailRegex.hasMatch(v)) {
                            setState(
                              () => _emailError =
                                  'Please enter a valid email address',
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _emailError != null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  _emailError!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),

                      // Phone
                      TextField(
                        focusNode: _phoneFocus,
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.phone),
                          labelText: 'Phone (optional)',
                          labelStyle: TextStyle(
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _phoneError != null
                                  ? Colors.red
                                  : (_phoneCtrl.text.isNotEmpty
                                        ? Colors.green
                                        : Colors.grey.shade300),
                              width: 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _phoneError != null
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          suffixIcon:
                              _phoneError == null && _phoneCtrl.text.isNotEmpty
                              ? const Icon(
                                  Icons.check_circle,
                                  color: Colors.green,
                                )
                              : null,
                        ),
                        onChanged: (v) {
                          if (_phoneError != null)
                            setState(() => _phoneError = null);
                          if (v.isNotEmpty &&
                              !RegExp(r'^[0-9+\s-]+$').hasMatch(v)) {
                            setState(
                              () => _phoneError =
                                  'Please enter a valid phone number',
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _phoneError != null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  _phoneError!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),
                      // Password
                      TextField(
                        focusNode: _passFocus,
                        controller: _passCtrl,
                        obscureText: !_showPassword,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.lock_outline),
                          labelText: 'Password',
                          labelStyle: TextStyle(
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_passwordStrength.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Text(
                                    _passwordStrength,
                                    style: TextStyle(
                                      color: _passwordStrength == 'Strong'
                                          ? Colors.green
                                          : (_passwordStrength == 'Medium'
                                                ? Colors.orange
                                                : Colors.red),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              IconButton(
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                ),
                                onPressed: () => setState(
                                  () => _showPassword = !_showPassword,
                                ),
                              ),
                            ],
                          ),
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _passError != null
                                  ? Colors.red
                                  : (_passCtrl.text.isNotEmpty
                                        ? Colors.green
                                        : Colors.grey.shade300),
                              width: 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _passError != null
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          _onPasswordChanged(v);
                          if (_passError != null)
                            setState(() => _passError = null);
                        },
                      ),
                      const SizedBox(height: 6),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _passError != null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  _passError!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),

                      // Confirm password
                      TextField(
                        focusNode: _confirmFocus,
                        controller: _confirmCtrl,
                        obscureText: !_showPassword,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.lock_outline),
                          labelText: 'Confirm password',
                          labelStyle: TextStyle(
                            color: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.color,
                          ),
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _confirmError != null
                                  ? Colors.red
                                  : (_confirmCtrl.text.isNotEmpty
                                        ? Colors.green
                                        : Colors.grey.shade300),
                              width: 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: _confirmError != null
                                  ? Colors.red
                                  : Theme.of(context).colorScheme.primary,
                              width: 1.6,
                            ),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                          focusedErrorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.red,
                              width: 1.6,
                            ),
                          ),
                        ),
                        onChanged: (v) {
                          if (_confirmError != null)
                            setState(() => _confirmError = null);
                        },
                      ),
                      const SizedBox(height: 6),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: _confirmError != null
                            ? Padding(
                                padding: const EdgeInsets.only(top: 4.0),
                                child: Text(
                                  _confirmError!,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 12),

                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _loading ? null : _register,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 6,
                          ),
                          child: _loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Create account',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Back to sign in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
