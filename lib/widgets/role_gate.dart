import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:drc/services/role_service.dart';
import 'package:drc/constants/app_constants.dart';
import '../screens/verify_email_page.dart';

/// RoleGate: shows [child] only when current user's role (from /users/{uid})
/// is in [allowedRoles]. While loading, shows a CircularProgressIndicator.
/// If access denied or no user, shows a simple Access Denied UI.
///
/// **Key Features:**
/// - Real-time role change detection: if role changes in Firestore, UI updates immediately
/// - Automatic suspension detection: if user becomes suspended, redirects to login
/// - Fallback routes: if user loses access, can redirect to a fallback route
class RoleGate extends StatefulWidget {
  final Widget child;
  final List<String> allowedRoles;

  /// Route to redirect to if access is denied (optional).
  /// If not provided, shows access denied screen.
  final String? deniedRoute;

  const RoleGate({
    required this.child,
    required this.allowedRoles,
    this.deniedRoute,
    super.key,
  });

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  late final User? _user;
  String? _role;
  bool _loading = true;
  bool _hasNavigated = false;

  // Listeners: user doc snapshot and role changes
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userDocSub;
  Function? _cancelRoleListener;

  @override
  void initState() {
    super.initState();
    _user = FirebaseAuth.instance.currentUser;
    // ignore: avoid_print
    print('RoleGate.initState: user uid=${_user?.uid}');
    _loadRoleAndSetupListeners();
  }

  /// Load role from Firestore and setup real-time listeners for:
  /// 1. Role changes (via RoleService)
  /// 2. Account suspension (via direct user doc listener)
  Future<void> _loadRoleAndSetupListeners() async {
    if (_user == null) {
      setState(() {
        _loading = false;
        _role = null;
      });
      return;
    }

    try {
      // Ensure user's email is verified before proceeding with role load.
      try {
        await FirebaseAuth.instance.currentUser?.reload();
        final reloaded = FirebaseAuth.instance.currentUser;
        debugPrint('RoleGate: Email verified: ${reloaded?.emailVerified}');
        if (reloaded != null && !reloaded.emailVerified) {
          // Not verified: sign out and redirect to verification flow
          debugPrint('RoleGate: Blocking access - email not verified');
          await FirebaseAuth.instance.signOut();
          if (!mounted) return;
          try {
            AppSnackbar.showError(context, 'Please verify your email before signing in.');
          } catch (_) {}
          try {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => VerifyEmailPage(email: reloaded.email ?? '')));
          } catch (_) {}
          return;
        }
      } catch (e) {
        // ignore: avoid_print
        print('RoleGate: failed to reload user for email verification check: $e');
      }
      // Fetch initial role
      final doc = await FirebaseFirestore.instance
          .collection(AppConstants.collectionUsers)
          .doc(_user!.uid)
          .get();

      if (doc.exists) {
        final data = doc.data();
        final suspended =
            data?[AppConstants.fieldIsSuspended] == true ||
            (data?[AppConstants.fieldAccountStatus]?.toString().toLowerCase() ==
                AppConstants.statusSuspended);

        if (suspended) {
          // If suspended, force sign out and redirect to login only once.
          if (!_hasNavigated) {
            _hasNavigated = true;
            await FirebaseAuth.instance.signOut();
            if (!mounted) return;
            try {
              // ignore: avoid_print
              print(
                'RoleGate: user is suspended, signing out and redirecting to login',
              );
              Navigator.pushNamedAndRemoveUntil(
                context,
                '/login',
                (r) => false,
              );
              AppSnackbar.showError(
                context,
                'Your account has been suspended. Please contact administrator.',
              );
            } catch (_) {}
          }
          return;
        }

        final role = (data != null && data[AppConstants.fieldRole] is String)
            ? (data[AppConstants.fieldRole] as String).toLowerCase()
            : null;

        // ignore: avoid_print
        print('RoleGate: initial role loaded: uid=${_user!.uid}, role=$role');

        setState(() {
          _role = role;
          _loading = false;
        });

        // Setup real-time listeners
        _setupRoleChangeListener();
        _setupSuspensionListener();
      } else {
        // ignore: avoid_print
        print('RoleGate: user doc does not exist: uid=${_user!.uid}');
        setState(() {
          _role = null;
          _loading = false;
        });
      }
    } catch (e) {
      // ignore: avoid_print
      print('RoleGate: error loading role: $e');
      setState(() {
        _role = null;
        _loading = false;
      });
    }
  }

  /// Setup real-time listener for role changes using RoleService.
  /// When role changes, update UI and check if user still has access.
  void _setupRoleChangeListener() {
    try {
      _cancelRoleListener = RoleService.listenToRoleChanges(_user!.uid, (
        newRole,
      ) {
        // ignore: avoid_print
        print(
          'RoleGate: role changed for uid=${_user!.uid}, new role=$newRole',
        );
        if (!mounted) return;

        setState(() {
          _role = newRole.toLowerCase();
        });

        // Check if user still has access
        if (!widget.allowedRoles.contains(_role)) {
          // ignore: avoid_print
          print(
            'RoleGate: role changed but user no longer has access, role=$_role, allowedRoles=${widget.allowedRoles}',
          );
          if (!_hasNavigated) {
            _hasNavigated = true;
            // Do not show user-facing role-change message; log for debugging.
            debugPrint(
              'RoleGate: user role changed and user no longer has access. Redirecting.',
            );
            // Then redirect
            Future.delayed(const Duration(milliseconds: 500), () {
              if (!mounted) return;
              final route = widget.deniedRoute ?? '/';
              Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
            });
          }
        } else {
          // ignore: avoid_print
          print(
            'RoleGate: role changed and user still has access, role=$_role',
          );
        }
      });
    } catch (e) {
      // ignore: avoid_print
      print('RoleGate: failed to setup role change listener: $e');
    }
  }

  /// Setup real-time listener for account suspension.
  /// If suspended, sign out and redirect to login.
  void _setupSuspensionListener() {
    try {
      _userDocSub = FirebaseFirestore.instance
          .collection(AppConstants.collectionUsers)
          .doc(_user!.uid)
          .snapshots()
          .listen(
            (doc) {
              try {
                final data = doc.data();
                final suspended =
                    data?[AppConstants.fieldIsSuspended] == true ||
                    (data?[AppConstants.fieldAccountStatus]
                            ?.toString()
                            .toLowerCase() ==
                        AppConstants.statusSuspended);

                if (suspended && !_hasNavigated) {
                  // ignore: avoid_print
                  print('RoleGate: user became suspended, signing out');
                  _hasNavigated = true;
                  FirebaseAuth.instance.signOut().then((_) {
                    if (!mounted) return;
                    try {
                      Navigator.pushNamedAndRemoveUntil(
                        context,
                        '/login',
                        (r) => false,
                      );
                      AppSnackbar.showError(
                        context,
                        'Your account has been suspended. Please contact administrator.',
                      );
                    } catch (_) {}
                  });
                }
              } catch (e) {
                // ignore: avoid_print
                print('RoleGate: error processing suspension listener: $e');
              }
            },
            onError: (e) {
              // ignore: avoid_print
              print('RoleGate: suspension listener error: $e');
            },
          );
    } catch (e) {
      // ignore: avoid_print
      print('RoleGate: failed to setup suspension listener: $e');
    }
  }

  @override
  void dispose() {
    _cancelRoleListener?.call();
    _userDocSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_user == null || _role == null) {
      return _accessDenied(context, 'Access Denied');
    }

    // Check if user has allowed role
    if (widget.allowedRoles.contains(_role)) {
      return widget.child;
    }

    // ignore: avoid_print
    print(
      'RoleGate: access denied, user role=$_role, allowedRoles=${widget.allowedRoles}',
    );
    return _accessDenied(context, 'Access Denied');
  }

  Widget _accessDenied(BuildContext context, String message) {
    return Scaffold(
      appBar: AppBar(title: const Text('Access Denied')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 64, color: Colors.grey),
              const SizedBox(height: 12),
              Text(message, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text('You do not have permission to view this page.'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/',
                  (r) => false,
                ),
                child: const Text('Go to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
