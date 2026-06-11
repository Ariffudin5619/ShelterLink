import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'notification_service.dart';
import 'package:drc/constants/app_constants.dart';
import 'package:drc/services/role_service.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'screens/landing_screen.dart';
import 'screens/verify_email_page.dart';
import 'widgets/role_gate.dart';
import 'screens/public_home_screen.dart';
import 'screens/shelter_list_screen.dart';
import 'screens/shelter_detail_screen.dart';
import 'screens/distress_report_screen.dart';
import 'screens/report_detail_screen.dart';
import 'screens/login_screen.dart';
import 'screens/sign_in_page.dart';
import 'screens/register_page.dart';
import 'screens/profile_page.dart';
import 'screens/emergency_contacts_page.dart';
import 'screens/saved_shelters_page.dart';
import 'screens/admin_dashboard_screen.dart';
import 'screens/shelter_form_screen.dart';
import 'screens/state_management_screen.dart';
import 'screens/officer_dashboard_screen.dart';
import 'screens/shelter_manager_screen.dart';
import 'screens/splash_screen.dart';
import 'theme/app_theme.dart';

// will use navigatorKey + FCM for foreground notifications
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Top-level background message handler required by `firebase_messaging`.
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      // Ignore duplicate-app errors which can occur when the background
      // handler runs in contexts where the default app is already initialized.
      // Log for visibility but don't crash the background handler.
      // ignore: avoid_print
      print('main: Firebase.initializeApp error (ignored): $e');
    }
  }
  // Attempt anonymous sign-in to allow reading RTDB if rules require auth.
  // This is a non-destructive fallback useful for quick debugging.
  try {
    await FirebaseAuth.instance.signInAnonymously();
    // ignore: avoid_print
    print('main: signed in anonymously for RTDB access');
  } catch (e) {
    // ignore: avoid_print
    print('main: anonymous sign-in failed: $e');
  }
  // Debug: print current user and databaseURL to ensure RTDB config
  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    // ignore: avoid_print
    print('main: currentUser uid=$uid');
  } catch (e) {
    // ignore: avoid_print
    print('main: error reading currentUser: $e');
  }
  try {
    // Firebase.app() is available from firebase_core
    final dbUrl = Firebase.app().options.databaseURL;
    // ignore: avoid_print
    print('main: FirebaseOptions.databaseURL=$dbUrl');
  } catch (e) {
    // ignore: avoid_print
    print('main: error reading FirebaseOptions.databaseURL: $e');
  }
  // no-op for now
  // Show a local notification for background messages using the lightweight helper.
  try {
    final title =
        message.notification?.title ?? message.data['title'] ?? 'Flood Alert';
    final body =
        message.notification?.body ??
        message.data['body'] ??
        (message.data['distance'] != null
            ? 'Distance: ${message.data['distance']} cm'
            : 'Flood detected');
    await NotificationService.showNotificationFromBackground(
      title: title,
      body: body,
      payload: message.data.isNotEmpty ? message.data.toString() : null,
    );
  } catch (e) {
    // ignore: avoid_print
    print('background notification display failed: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialize Firebase only if not already initialized to avoid duplicate-app errors.
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // ignore: avoid_print
      print('main: Firebase.initializeApp completed');
    } else {
      // ignore: avoid_print
      print('main: Firebase already initialized, skipping initializeApp');
    }
  } catch (e) {
    // Some platforms/plugins may initialize Firebase automatically; handle duplicate-app gracefully.
    // ignore: avoid_print
    print('main: Firebase.initializeApp error (${e.runtimeType}): $e');
  }
  // Do NOT perform automatic anonymous sign-in on app startup. Automatically
  // signing in anonymous users makes the app appear "signed in" and can
  // cause unintended routing (for example auto-redirecting management users).
  // Anonymous sign-in should occur only when needed (explicitly), or in
  // background isolates where the app requires a user to access protected
  // resources.

  // Log auth state changes for debugging (prints uid and anonymity)
  try {
    // Attach an auth state listener that also monitors the corresponding
    // Firestore `users/{uid}` document for realtime suspension changes and role changes.
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? userDocSub;
    Function? cancelRoleListener;

    FirebaseAuth.instance.authStateChanges().listen((user) async {
      // ignore: avoid_print
      print(
        'main: authStateChanges -> uid=${user?.uid} isAnonymous=${user?.isAnonymous}',
      );

      // Cancel previous listeners when auth changes
      userDocSub?.cancel();
      cancelRoleListener?.call();

      if (user == null || user.isAnonymous) {
        // ignore: avoid_print
        print('main: user is null or anonymous, disposing role service');
        RoleService.dispose();
        return;
      }

      // Ensure email is verified before treating user as authenticated.
      try {
        await FirebaseAuth.instance.currentUser?.reload();
        final reloaded = FirebaseAuth.instance.currentUser;
        debugPrint('Email verified: ${reloaded?.emailVerified}');
        if (reloaded != null && !reloaded.emailVerified) {
          debugPrint('Blocking login because email is not verified');
          // Force sign out and navigate to verification screen
          await FirebaseAuth.instance.signOut();
          final nav = navigatorKey.currentState;
          if (nav != null) {
            try {
              if (nav.context.mounted) {
                AppSnackbar.showError(nav.context, 'Please verify your email before signing in.');
              }
            } catch (_) {}
            try {
              nav.pushReplacement(MaterialPageRoute(builder: (_) => VerifyEmailPage(email: reloaded?.email ?? '')));
            } catch (_) {}
          }
          RoleService.dispose();
          return;
        }
      } catch (e) {
        // ignore: avoid_print
        print('main: error reloading user for emailVerified check: $e');
      }

      // Subscribe to the user's Firestore document and force sign-out if
      // the account becomes suspended or role changes.
      try {
        userDocSub = FirebaseFirestore.instance
            .collection(AppConstants.collectionUsers)
            .doc(user.uid)
            .snapshots()
            .listen((doc) async {
              try {
                final data = doc.data();
                final suspended =
                    data?[AppConstants.fieldIsSuspended] == true ||
                    (data?[AppConstants.fieldAccountStatus]
                            ?.toString()
                            .toLowerCase() ==
                        AppConstants.statusSuspended);
                if (suspended) {
                  // Force sign out and navigate to login. Use navigatorKey
                  // to perform navigation from here safely.
                  // ignore: avoid_print
                  print('main: user suspended, signing out');
                  await FirebaseAuth.instance.signOut();
                  final nav = navigatorKey.currentState;
                  if (nav != null) {
                    try {
                      nav.pushNamedAndRemoveUntil('/login', (r) => false);
                      // show a suspension message if possible
                      final ctx = nav.overlay?.context;
                      if (ctx != null)
                        AppSnackbar.showError(
                          ctx,
                          'Your account has been suspended. Please contact administrator.',
                        );
                    } catch (_) {}
                  }
                }
              } catch (_) {}
            });
      } catch (e) {
        // ignore: avoid_print
        print('main: failed to subscribe to user doc snapshots: $e');
      }

      // Set up real-time role change listener to detect when role changes in Firestore.
      // When role changes, redirect user to the appropriate dashboard or home if they
      // no longer have access to the current page.
      try {
        cancelRoleListener = RoleService.listenToRoleChanges(user.uid, (
          newRole,
        ) {
          // ignore: avoid_print
          print('main: role changed for uid=${user.uid}, new role=$newRole');

          // Get current route - if user is on a role-gated page, check if they still have access
          final nav = navigatorKey.currentState;
          final currentRoute = nav?.context;

          if (currentRoute != null) {
            // We could check if the user still has access to the current route here,
            // but since RoleGate handles this, we just log it.
            // Do NOT show any user-facing message here; log for debugging instead.
            debugPrint('User role updated. Refreshing access.');
          }
        });
      } catch (e) {
        // ignore: avoid_print
        print('main: failed to set up role change listener: $e');
      }
    });
  } catch (e) {
    // ignore: avoid_print
    print('main: failed to attach authStateChanges listener: $e');
  }

  // Quick test read to check Firestore permissions for the `Map` collection.
  // This will produce a clear console message if denied.
  try {
    final snapshot = await FirebaseFirestore.instance
        .collection('shelters')
        .limit(1)
        .get();
    // ignore: avoid_print
    print(
      'main: test read of Map collection succeeded, docs=${snapshot.docs.length}',
    );
  } catch (e) {
    // ignore: avoid_print
    print('main: test read of Map collection failed: $e');
  }
  // Setup FCM background handler (single registration)
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // Initialize local notification service (creates channel, requests permissions,
  // subscribes to `flood_alerts`, starts Firestore listener)
  try {
    await NotificationService.instance.initialize(
      deviceId: 'kedah_01',
      enableFirestoreListener: true,
    );
  } catch (e) {
    // ignore: avoid_print
    print('NotificationService initialize failed: $e');
  }

  // Enable Firestore offline persistence (mobile platforms)
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
    // ignore: avoid_print
    print('main: Firestore persistence enabled');
  } catch (e) {
    // ignore: avoid_print
    print('main: enabling Firestore persistence failed: $e');
  }
  // Note: background handler already registered above; avoid duplicate registration.

  // Show foreground FCM messages as in-app SnackBars using navigatorKey
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    final body = message.notification?.body ?? message.data['body'] ?? '';
    final title =
        message.notification?.title ?? message.data['title'] ?? 'Notification';
    final ctx = navigatorKey.currentState?.overlay?.context;
    if (ctx != null) {
      AppSnackbar.showInfo(ctx, '$title: $body');
    }
  });

  // Topic subscription handled by NotificationService.initialize():
  // It will request permissions and subscribe this device to `flood_alerts`.

  // Retrieve and print the current FCM token so it appears in `flutter logs`.
  try {
    final token = await FirebaseMessaging.instance.getToken();
    // ignore: avoid_print
    print('FCM token: $token');
    // UI display of FCM token intentionally removed to avoid exposing tokens to users.
  } catch (e) {
    // ignore: avoid_print
    print('main: failed to get FCM token: $e');
  }

  // Listen for token refreshes and print them.
  FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
    // ignore: avoid_print
    print('FCM token refreshed: $newToken');
    // UI display of refreshed token intentionally removed.
  });

  // Request notification permissions (iOS and Android 13+)
  try {
    // iOS: request via FirebaseMessaging
    final iosSettings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    // ignore: avoid_print
    print('FCM iOS permission: $iosSettings');

    // Android: request POST_NOTIFICATIONS at runtime (API 33+)
    if (Platform.isAndroid) {
      final status = await Permission.notification.status;
      if (!status.isGranted) {
        final req = await Permission.notification.request();
        // ignore: avoid_print
        print('Android notification permission: $req');
      }
    }
  } catch (e) {
    // ignore: avoid_print
    print('main: notification permission request failed: $e');
  }

  // Handle when a user taps a notification to open the app
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    // ignore: avoid_print
    print('onMessageOpenedApp: ${message.messageId}');
  });

  // For iOS foreground presentation options
  try {
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
  } catch (_) {}

  runApp(const DrcApp());
}

class DrcApp extends StatelessWidget {
  const DrcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'ShelterLink',
      theme: AppTheme.theme,
      // Paint a global linear gradient behind every route so Scaffolds
      // with transparent background reveal a consistent app-wide gradient.
      builder: (context, child) {
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFF8BDEDA),
                Color(0xFF43ADD0),
                Color(0xFF998EE0),
                Color(0xFFE17DC2),
                Color(0xFFEF9393),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: child,
        );
      },
      initialRoute: '/splash',
      routes: {
        '/splash': (_) => const SplashScreen(),
        '/': (_) => const LandingScreen(),
        '/public': (_) => const PublicHomeScreen(),
        '/shelters': (_) => const ShelterListScreen(),
        '/shelter_detail': (_) => const ShelterDetailScreen(),
        '/shelter_manager': (_) => RoleGate(
          allowedRoles: ['shelter_manager'],
          child: const ShelterManagerScreen(),
        ),
        // New explicit dashboard routes (aliases) per updated role-routing requirements
        '/adminDashboard': (_) => RoleGate(
          allowedRoles: ['admin'],
          child: const AdminDashboardScreen(),
        ),
        '/officerDashboard': (_) => RoleGate(
          allowedRoles: ['officer'],
          child: const OfficerDashboardScreen(),
        ),
        '/shelterManagerDashboard': (_) => RoleGate(
          allowedRoles: ['shelter_manager'],
          child: const ShelterManagerScreen(),
        ),
        '/login': (_) => const SignInPage(),
        '/profile': (_) => ProfilePage(),
        // '/edit_profile' route removed; use modal from ProfilePage instead.
        '/emergency_contacts': (_) => const EmergencyContactsPage(),
        '/saved_shelters': (_) => const SavedSheltersPage(),
        '/register': (_) => const RegisterPage(),
        '/admin': (_) => RoleGate(
          allowedRoles: ['admin'],
          child: const AdminDashboardScreen(),
        ),
        '/shelter_form': (_) => RoleGate(
          allowedRoles: ['admin', 'officer', 'shelter_manager'],
          child: const ShelterFormScreen(),
        ),
        '/state_mgmt': (_) => const StateManagementScreen(),
        '/officer': (_) => RoleGate(
          allowedRoles: ['officer'],
          child: const OfficerDashboardScreen(),
        ),
        '/report': (_) => const DistressReportScreen(),
        '/report_detail': (_) => const ReportDetailScreen(),
      },
      debugShowCheckedModeBanner: false,
    );
  }
}

// Compatibility wrapper: some existing tests expect `MyApp` from default template.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => const DrcApp();
}
