// Generated file — do not edit by hand.
// Values taken from android/app/google-services.json where available.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAG16V-yr0-3_KlVSH5pdGxA7iMP2NireE',
    authDomain: 'wdrc-1dfa2.firebaseapp.com',
    projectId: 'wdrc-1dfa2',
    storageBucket: 'wdrc-1dfa2.firebasestorage.app',
    databaseURL:
        'https://wdrc-1dfa2-default-rtdb.asia-southeast1.firebasedatabase.app/',
    messagingSenderId: '996942372111',
    appId: '1:996942372111:web:PLACEHOLDER',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAG16V-yr0-3_KlVSH5pdGxA7iMP2NireE',
    appId: '1:996942372111:android:5b3b8c5abcc844b36cf27a',
    messagingSenderId: '996942372111',
    projectId: 'wdrc-1dfa2',
    storageBucket: 'wdrc-1dfa2.firebasestorage.app',
    databaseURL:
        'https://wdrc-1dfa2-default-rtdb.asia-southeast1.firebasedatabase.app/',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAG16V-yr0-3_KlVSH5pdGxA7iMP2NireE',
    appId: '1:996942372111:ios:PLACEHOLDER',
    messagingSenderId: '996942372111',
    projectId: 'wdrc-1dfa2',
    storageBucket: 'wdrc-1dfa2.firebasestorage.app',
    databaseURL:
        'https://wdrc-1dfa2-default-rtdb.asia-southeast1.firebasedatabase.app/',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAG16V-yr0-3_KlVSH5pdGxA7iMP2NireE',
    appId: '1:996942372111:macos:PLACEHOLDER',
    messagingSenderId: '996942372111',
    projectId: 'wdrc-1dfa2',
    storageBucket: 'wdrc-1dfa2.firebasestorage.app',
    databaseURL:
        'https://wdrc-1dfa2-default-rtdb.asia-southeast1.firebasedatabase.app/',
  );
}
