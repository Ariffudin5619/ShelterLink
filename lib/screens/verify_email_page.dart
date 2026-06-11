import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:math' as math;
import 'package:drc/utils/app_snackbar.dart';

class VerifyEmailPage extends StatefulWidget {
  final String? email;
  const VerifyEmailPage({super.key, this.email});

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  bool _canResend = true;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  Timer? _pollTimer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    // start polling for email verification every 3 seconds
    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await _checkVerified();
    });
  }

  Future<void> _checkVerified() async {
    if (_checking) return;
    _checking = true;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await user.reload();
      final reloaded = FirebaseAuth.instance.currentUser;
      if (reloaded != null && reloaded.emailVerified) {
        // sync to Firestore
        try {
          await FirebaseFirestore.instance.collection('users').doc(reloaded.uid).update({'emailVerified': true, 'accountStatus': 'active'});
        } catch (_) {}
        _pollTimer?.cancel();
        if (!mounted) return;
        AppSnackbar.showSuccess(context, 'Email verified. Redirecting...');
        // navigate to landing which will redirect appropriately
        Navigator.pushNamedAndRemoveUntil(context, '/', (r) => false);
      }
    } catch (_) {}
    _checking = false;
  }

  Future<void> _resend() async {
    if (!_canResend) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await user.sendEmailVerification();
      // record sent time
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'verificationSentAt': FieldValue.serverTimestamp()});
      } catch (_) {}
      setState(() {
        _canResend = false;
        _cooldown = 30;
      });
      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        setState(() {
          _cooldown -= 1;
          if (_cooldown <= 0) {
            _canResend = true;
            t.cancel();
          }
        });
      });
      AppSnackbar.showSuccess(context, 'Verification email resent');
    } catch (e) {
      AppSnackbar.showError(context, 'Failed to resend verification: $e');
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xFF43A5F5), Color(0xFF0B79D0)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 16,
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(children: [
                          Expanded(child: Text('Verify your email', style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w800))),
                          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))
                        ]),
                        const SizedBox(height: 12),
                        Text('Welcome to ShelterLink! A verification email has been sent to ${widget.email ?? 'your email'}. Please check your inbox and click the verification link to continue.', style: GoogleFonts.poppins(color: Colors.grey[800])),
                        const SizedBox(height: 18),
                        LayoutBuilder(builder: (context, constraints) {
                          final isNarrow = constraints.maxWidth < 360;
                          final illustrationWidth = math.min(240.0, constraints.maxWidth * 0.6);
                          final resendBtn = ElevatedButton(onPressed: _canResend ? _resend : null, child: Text(_canResend ? 'Resend email' : 'Resend ($_cooldown)s'));
                          final checkBtn = OutlinedButton(onPressed: _checkVerified, child: const Text('I verified, check now'));
                          final logoutBtn = TextButton(onPressed: () async {
                            await FirebaseAuth.instance.signOut();
                            Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
                          }, child: const Text('Logout'));

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Illustration placeholder (responsive width)
                              Container(height: 140, width: illustrationWidth, decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(12)), child: Center(child: Icon(Icons.email_outlined, size: 72, color: Colors.blue.shade700))),
                              const SizedBox(height: 18),
                              // Actions: wrap on wide screens, stack vertically on narrow screens
                              if (isNarrow) ...[
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    resendBtn,
                                    const SizedBox(height: 8),
                                    checkBtn,
                                    const SizedBox(height: 8),
                                    logoutBtn,
                                  ],
                                ),
                              ] else ...[
                                Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 8, children: [resendBtn, checkBtn, logoutBtn]),
                              ],
                            ],
                          );
                        }),
                        const SizedBox(height: 8),
                        Text('If you don\'t see the email, check spam or try resending.', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                ).animate().fadeIn(duration: 300.ms),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
