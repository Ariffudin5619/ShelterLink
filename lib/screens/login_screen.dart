import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../widgets/skeleton_components.dart';
import '../widgets/skeleton_wrapper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'verify_email_page.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _show = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => setState(() => _show = true));
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      if (!mounted) return;
      AppSnackbar.showError(context, 'Please enter email and password');
      return;
    }

    setState(() => _loading = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // Ensure latest emailVerified state
      await FirebaseAuth.instance.currentUser?.reload();
      final user = FirebaseAuth.instance.currentUser;
      // Prevent login if email not verified
      if (user != null && !user.emailVerified) {
        // Send verification email and navigate to verification flow.
        try {
          await user.sendEmailVerification();
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'verificationSentAt': FieldValue.serverTimestamp()});
        } catch (_) {}
        // Sign out to ensure no session is active
        await FirebaseAuth.instance.signOut();
        if (!mounted) return;
        AppSnackbar.showError(context, 'Please verify your email before signing in.');
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => VerifyEmailPage(email: email)));
        return;
      }
      // Debug: log uid for diagnosing rule/auth issues
      // ignore: avoid_print
      print('login: signed in uid=${user?.uid}');
      String? resolvedRole;
      if (user != null) {
        try {
          // Try doc by UID first
          final doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
          if (doc.exists) {
            final data = doc.data();
            if (data != null && data['role'] is String) {
              resolvedRole = data['role'] as String;
            }
            // Check suspension status
            if (data != null && (data['isSuspended'] == true || data['accountStatus']?.toString().toLowerCase() == 'suspended')) {
              // immediately sign out and inform user
              await FirebaseAuth.instance.signOut();
              if (!mounted) return;
              AppSnackbar.showError(context, 'Your account has been suspended. Please contact administrator.');
              return;
            }
          } else {
            // Fallback: query by email field if doc not present
            final q = await FirebaseFirestore.instance
                .collection('users')
                .where('email', isEqualTo: email)
                .limit(1)
                .get();
            if (q.docs.isNotEmpty) {
              final d = q.docs.first.data();
              if (d['role'] is String) resolvedRole = d['role'] as String;
            }
          }
        } on FirebaseException catch (e) {
          // Handle Firestore permission errors with an actionable message
          // ignore: avoid_print
          print('login: Firestore read failed: ${e.code} ${e.message}');
          if (!mounted) return;
          String userMessage = 'Failed to read user profile from Firestore.';
          if (e.code == 'permission-denied') {
            userMessage = 'Permission denied accessing Firestore.\nPlease check Firestore Rules and Authentication (enable Anonymous or allow authenticated users to read their own `users/{uid}` document).';
          }
          AppSnackbar.showError(context, userMessage);
          // Sign out to keep app in consistent state
          await FirebaseAuth.instance.signOut();
          return;
        }
      }

      if (!mounted) return;
        if (resolvedRole == null || resolvedRole.isEmpty) {
        // No role found — sign out and inform user
        await FirebaseAuth.instance.signOut();
        if (!mounted) return;
        AppSnackbar.showError(context, 'No role assigned to this account');
        return;
      }

      // Show success toast then navigate
      // Sync emailVerified flag to Firestore (best-effort)
      try {
        if (user != null) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'emailVerified': user.emailVerified});
        }
      } catch (_) {}

      AppSnackbar.showSuccess(context, 'Signed in successfully');
      if (resolvedRole == 'admin') {
        Navigator.pushReplacementNamed(context, '/admin');
      } else if (resolvedRole == 'officer') {
        Navigator.pushReplacementNamed(context, '/officer');
      } else {
        Navigator.pushReplacementNamed(context, '/shelter_manager');
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String message = 'Authentication failed';
      if (e.code == 'user-not-found') message = 'No user found for that email.';
      if (e.code == 'wrong-password') message = 'Wrong password provided.';
      AppSnackbar.showError(context, message);
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      if (!mounted) return;
        AppSnackbar.showError(context, 'Please enter email and password');
      return;
    }

    setState(() => _loading = true);
    try {
      // Create user in Firebase Auth
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user ?? FirebaseAuth.instance.currentUser;

      if (user == null) throw Exception('User creation failed');

      // Create Firestore document using UID as doc id
      final docRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      await docRef.set({
        'email': email,
        'role': 'officer', // default role
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
        AppSnackbar.showSuccess(context, 'Registration successful');

      // Send verification email, sign out, and navigate to verification flow
      try {
        await user.sendEmailVerification();
        try {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'verificationSentAt': FieldValue.serverTimestamp()});
        } catch (_) {}
      } catch (_) {}
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      AppSnackbar.showError(context, 'Please verify your email before signing in.');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => VerifyEmailPage(email: email)));
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String message = 'Registration failed';
      if (e.code == 'email-already-in-use') message = 'Email already in use.';
      if (e.code == 'weak-password') message = 'Password is too weak.';
        AppSnackbar.showError(context, message);
    } catch (e) {
      if (!mounted) return;
        AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final modalWidth = width > 600 ? 420.0 : width * 0.9;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: Center(
        child: AnimatedOpacity(
          opacity: _show ? 1 : 0,
          duration: const Duration(milliseconds: 420),
          child: AnimatedScale(
            scale: _show ? 1 : 0.96,
            duration: const Duration(milliseconds: 420),
            child: Card(
              elevation: 24,
              shadowColor: Colors.black26,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: modalWidth),
                child: SkeletonWrapper(
                  loading: _loading,
                  skeleton: const LoginSkeleton(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Sign In',
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: Icon(
                                Icons.close,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Email
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Theme.of(
                              context,
                            ).colorScheme.surfaceVariant,
                            prefixIcon: const Icon(Icons.email_outlined),
                            labelText: 'Email',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Password
                        TextField(
                          controller: _passwordController,
                          obscureText: true,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Theme.of(
                              context,
                            ).colorScheme.surfaceVariant,
                            prefixIcon: const Icon(Icons.lock_outline),
                            labelText: 'Password',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Secondary actions row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: _loading ? null : _register,
                              child: const Text('Register'),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        // Primary action (full width)
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _loading ? null : _signIn,
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 6,
                            ),
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Sign In',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ).animate().scale(duration: 180.ms),
                        ),
                      ],
                    ),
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
