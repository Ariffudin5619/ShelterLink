import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:drc/constants/app_constants.dart';
import 'package:drc/services/role_service.dart';

import 'register_page.dart';
import 'verify_email_page.dart';
import '../services/family_service.dart';

// Modern Sign In Page
class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;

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
      AppSnackbar.showError(context, 'Please enter email and password');
      return;
    }

    setState(() => _loading = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // Reload to get fresh emailVerified state
      await FirebaseAuth.instance.currentUser?.reload();
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && !user.emailVerified) {
        // Sign out and redirect to verification flow with message
        await FirebaseAuth.instance.signOut();
        if (!mounted) return;
        AppSnackbar.showError(context, 'Please verify your email before signing in.');
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => VerifyEmailPage(email: email)),
        );
        return;
      }

      // Resolve role from Firestore (preserve existing navigation logic)
      String resolvedRole = AppConstants.rolePublic;
      bool suspended = false;
      try {
        if (user != null) {
          final doc = await FirebaseFirestore.instance
              .collection(AppConstants.collectionUsers)
              .doc(user.uid)
              .get();
          if (doc.exists) {
            final data = doc.data();
            if (data != null) {
              if (data[AppConstants.fieldRole] is String) {
                resolvedRole = (data[AppConstants.fieldRole] as String)
                    .toLowerCase();
              }
              suspended =
                  data[AppConstants.fieldIsSuspended] == true ||
                  (data[AppConstants.fieldAccountStatus]
                          ?.toString()
                          .toLowerCase() ==
                      AppConstants.statusSuspended);
            }
          } else {
            final q = await FirebaseFirestore.instance
                .collection(AppConstants.collectionUsers)
                .where(AppConstants.fieldEmail, isEqualTo: email)
                .limit(1)
                .get();
            if (q.docs.isNotEmpty) {
              final d = q.docs.first.data();
              if (d[AppConstants.fieldRole] is String) {
                resolvedRole = (d[AppConstants.fieldRole] as String)
                    .toLowerCase();
              }
            }
          }
        }
      } catch (e) {
        // ignore: avoid_print
        print('SignIn: Firestore read failed: $e');
      }

      // ignore: avoid_print
      print(
        'SignIn: user uid=${user?.uid}, resolved role=$resolvedRole, suspended=$suspended',
      );

      if (!mounted) return;
      // If account is suspended, immediately sign out and show message.
      if (suspended) {
        await FirebaseAuth.instance.signOut();
        AppSnackbar.showError(
          context,
          'Your account has been suspended. Please contact an administrator.',
        );
        return;
      }

      // Sync emailVerified state to Firestore
      try {
        if (user != null) {
          await FirebaseFirestore.instance
              .collection(AppConstants.collectionUsers)
              .doc(user.uid)
              .update({AppConstants.fieldEmailVerified: user.emailVerified});
        }
      } catch (_) {}

      AppSnackbar.showSuccess(context, 'Signed in');

      // If caller provided an after-login action (e.g., register to a shelter), honor it.
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['afterLogin'] is Map) {
        final after = args['afterLogin'] as Map;
        if (after['action'] == 'register' && after['shelterId'] != null) {
          final sid = after['shelterId'].toString();
          final sname = after['shelterName']?.toString();
          final familySvc = FamilyService();
          // Check if user already has an active registration anywhere
          bool hasOther = false;
          Map<String, String>? found;
          try {
            hasOther = await familySvc.hasActiveRegistrationAnywhere();
            if (hasOther)
              found = await familySvc.findActiveRegistrationForCurrentUser();
          } catch (_) {}

          if (hasOther) {
            // Redirect back to the selected shelter detail and ask user to view current shelter
            Navigator.pushReplacementNamed(
              context,
              '/shelter_detail',
              arguments: {
                'shelterId': sid,
                if (sname != null) 'shelterName': sname,
                'alreadyRegisteredAfterLogin': true,
                if (found != null && found['shelterId'] != null)
                  'foundShelterId': found['shelterId'],
              },
            );
            return;
          }

          // No active registration - open registration form on the shelter detail
          Navigator.pushReplacementNamed(
            context,
            '/shelter_detail',
            arguments: {
              'shelterId': sid,
              if (sname != null) 'shelterName': sname,
              'openRegistration': true,
            },
          );
          return;
        }
      }

      // Route to the correct dashboard based on resolved role
      // Use AppConstants.roleDashboardRoutes as single source of truth
      final dashboardRoute =
          AppConstants.roleDashboardRoutes[resolvedRole] ?? '/';
      // ignore: avoid_print
      print('SignIn: routing user to dashboard route=$dashboardRoute');
      Navigator.pushReplacementNamed(context, dashboardRoute);
    } on FirebaseAuthException catch (e) {
      String message = 'Authentication failed';
      if (e.code == 'user-not-found') message = 'No user found for that email.';
      if (e.code == 'wrong-password') message = 'Wrong password provided.';
      AppSnackbar.showError(context, message);
    } catch (e) {
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width > 700;
    // Account for outer padding on SingleChildScrollView (20 left + 20 right)
    final availableWidth = isWide ? 560.0 : (width - 40.0).clamp(0.0, width);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: availableWidth),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 20,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // App logo / title
                      // Responsive header: logo + flexible title/subtitle
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Logo
                          SizedBox(
                            width: 56,
                            height: 56,
                            child: Padding(
                              padding: const EdgeInsets.all(6.0),
                              child: Image.asset(
                                'assets/images/logot.png',
                                errorBuilder: (c, e, s) => const SizedBox(),
                              ),
                            ),
                          ).animate().fadeIn(duration: 300.ms),
                          const SizedBox(width: 12),

                          // Let texts take remaining space and wrap when needed
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ShelterLink',
                                  softWrap: true,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: isWide ? 18 : 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Sign in to manage shelters and reports',
                                  softWrap: true,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: isWide ? 13 : 12,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Email field
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.email_outlined),
                          labelText: 'Email',
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Password field
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.lock_outline),
                          labelText: 'Password',
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceVariant,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Actions
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pushNamed(context, '/forgot'),
                            child: const Text('Forgot password?'),
                          ),
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const RegisterPage(),
                                    ),
                                  ),
                            child: const Text('Register'),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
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
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Sign In',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ).animate().scale(duration: 160.ms),
                      ),
                      const SizedBox(height: 12),

                      // Divider + alternative
                      Row(
                        children: [
                          Expanded(child: Divider(color: Colors.grey.shade200)),
                          const SizedBox(width: 12),
                          Text(
                            'Public Access',
                            style: GoogleFonts.poppins(
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Divider(color: Colors.grey.shade200)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () =>
                            Navigator.pushReplacementNamed(context, '/public'),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          'Continue as Public',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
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
