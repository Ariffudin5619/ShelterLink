import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

class AppSession {
  AppSession._internal();

  static final AppSession instance = AppSession._internal();

  String? uid;
  StreamSubscription<User?>? _sub;

  bool get isSignedIn => uid != null;

  /// Initialize AppSession: cache current user and subscribe to user changes.
  Future<void> init() async {
    // cache current user if present
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
      _sub?.cancel();
      _sub = FirebaseAuth.instance.userChanges().listen((user) {
        uid = user?.uid;
      });
      // If not signed in, attempt anonymous sign-in as a fallback
      if (uid == null) {
        try {
          final cred = await FirebaseAuth.instance.signInAnonymously();
          uid = cred.user?.uid;
        } catch (_) {
          // ignore errors; leave uid null
        }
      }
    } catch (_) {
      // ignore errors
    }
  }

  void dispose() {
    _sub?.cancel();
    _sub = null;
  }
}
