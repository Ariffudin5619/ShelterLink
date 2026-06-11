import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// NotificationService: singleton to manage FCM and local notifications
/// - Initializes flutter_local_notifications
/// - Creates Android notification channel
/// - Requests permissions (via permission_handler elsewhere)
/// - Listens to Firestore `devices/{device}/distance_logs` latest doc
/// - Applies per-device cooldown using SharedPreferences
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  static const String channelId = 'flood_alerts';
  static const String channelName = 'Flood Alerts';
  static const String channelDesc = 'Emergency flood warnings';

  static const int defaultCooldownSeconds = 600; // 10 minutes

  AndroidNotificationChannel? _androidChannel;
  SharedPreferences? _prefs;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _fireSub;
  static const String _topicKey = 'subscribed_flood_alerts';

  /// Initialize NotificationService. Call before `runApp()` during startup.
  Future<void> initialize({
    required String deviceId,
    int cooldownSeconds = defaultCooldownSeconds,
    bool enableFirestoreListener = true,
  }) async {
    _prefs = await SharedPreferences.getInstance();

    // Android channel
    _androidChannel = const AndroidNotificationChannel(
      channelId,
      channelName,
      description: channelDesc,
      importance: Importance.max,
      playSound: true,
    );

    // Initialize flutter_local_notifications
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final iosInit = DarwinInitializationSettings();
    final initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );
    await _local.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (resp) {
        // Handle notification tap
        debugPrint('Notification tapped, payload=${resp.payload}');
      },
    );

    // Create channel on Android
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_androidChannel!);

    // Foreground messages: show as local notifications and log
    FirebaseMessaging.onMessage.listen((RemoteMessage msg) async {
      try {
        final title =
            msg.notification?.title ?? msg.data['title'] ?? 'Flood Alert';
        final body =
            msg.notification?.body ??
            msg.data['body'] ??
            (msg.data['distance'] != null
                ? 'Distance: ${msg.data['distance']} cm'
                : 'Flood detected');
        debugPrint(
          'onMessage received: title=$title body=$body data=${msg.data}',
        );
        await showNotification(
          title: title,
          body: body,
          payload: jsonEncode(msg.data),
        );
      } catch (e, st) {
        debugPrint('onMessage handling failed: $e $st');
      }
    });

    // When a notification opens the app from background/terminated
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
      try {
        debugPrint('onMessageOpenedApp: ${msg.messageId} data=${msg.data}');
      } catch (e) {
        debugPrint('onMessageOpenedApp handler error: $e');
      }
    });

    // Optionally start Firestore listener
    if (enableFirestoreListener)
      startDeviceListener(deviceId, cooldownSeconds: cooldownSeconds);

    // Ensure token logging and refresh listener for debugging
    try {
      final token = await _fcm.getToken();
      debugPrint('NotificationService: FCM token: $token');
    } catch (e) {
      debugPrint('NotificationService: failed to get FCM token: $e');
    }
    _fcm.onTokenRefresh.listen((newToken) {
      debugPrint('NotificationService: FCM token refreshed: $newToken');
    });

    // Request permissions (iOS + Android 13+) and subscribe to topic
    try {
      await requestPermission();
    } catch (e) {
      debugPrint('NotificationService: requestPermission failed: $e');
    }
    // Subscribe to flood alerts topic for every device
    try {
      await subscribeToFloodAlerts();
    } catch (e) {
      debugPrint('NotificationService: subscribeToFloodAlerts failed: $e');
    }
  }

  /// Request notification permission (iOS and Android 13+)
  Future<NotificationSettings> requestPermission() async {
    try {
      // iOS / macOS
      final settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      debugPrint('NotificationService: iOS permission: $settings');
      // Log human-friendly permission result
      try {
        switch (settings.authorizationStatus) {
          case AuthorizationStatus.authorized:
            debugPrint('NotificationService: permission AUTHORIZED');
            break;
          case AuthorizationStatus.provisional:
            debugPrint('NotificationService: permission PROVISIONAL');
            break;
          case AuthorizationStatus.denied:
            debugPrint('NotificationService: permission DENIED');
            break;
          case AuthorizationStatus.notDetermined:
            debugPrint('NotificationService: permission NOT_DETERMINED');
            break;
          default:
            debugPrint(
              'NotificationService: permission status: ${settings.authorizationStatus}',
            );
        }
      } catch (e) {
        debugPrint(
          'NotificationService: error reading authorizationStatus: $e',
        );
      }

      // Android 13+ runtime permission (POST_NOTIFICATIONS) may be requested
      // elsewhere in the app (e.g. using `permission_handler`). This method
      // focuses on FirebaseMessaging permission APIs which cover iOS/macOS.
      return settings;
    } catch (e) {
      debugPrint('NotificationService: requestPermission exception: $e');
      rethrow;
    }
  }

  /// Subscribe this device to the `flood_alerts` topic. Safe to call many times.
  Future<void> subscribeToFloodAlerts() async {
    try {
      final already = _prefs?.getBool(_topicKey) ?? false;
      if (already) {
        debugPrint(
          'NotificationService: already subscribed to flood_alerts (cached)',
        );
        return;
      }
      await _fcm.subscribeToTopic('flood_alerts');
      await _prefs?.setBool(_topicKey, true);
      debugPrint('Subscribed to flood_alerts');
    } catch (e, st) {
      debugPrint('Failed to subscribe to flood_alerts: $e $st');
      rethrow;
    }
  }

  /// Unsubscribe from the `flood_alerts` topic.
  Future<void> unsubscribeFromFloodAlerts() async {
    try {
      await _fcm.unsubscribeFromTopic('flood_alerts');
      await _prefs?.setBool(_topicKey, false);
      debugPrint('Unsubscribed from flood_alerts');
    } catch (e, st) {
      debugPrint('Failed to unsubscribe from flood_alerts: $e $st');
      rethrow;
    }
  }

  /// Show a local notification
  Future<void> showNotification({
    required String title,
    required String body,
    String? payload,
    int id = 0,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      _androidChannel?.id ?? channelId,
      _androidChannel?.name ?? channelName,
      channelDescription: _androidChannel?.description ?? channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    final details = NotificationDetails(android: androidDetails);
    await _local.show(id, title, body, details, payload: payload);
  }

  /// Static helper for background isolates to show a notification without full service init
  static Future<void> showNotificationFromBackground({
    required String title,
    required String body,
    String? payload,
  }) async {
    final FlutterLocalNotificationsPlugin plugin =
        FlutterLocalNotificationsPlugin();
    const AndroidInitializationSettings android = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    final InitializationSettings settings = InitializationSettings(
      android: android,
    );
    await plugin.initialize(settings);
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDesc,
          importance: Importance.max,
          priority: Priority.high,
        );
    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
    );
    await plugin.show(0, title, body, details, payload: payload);
  }

  Future<bool> _canNotify(
    String deviceId, {
    int cooldownSeconds = defaultCooldownSeconds,
  }) async {
    final key = 'last_notify_$deviceId';
    final last = _prefs?.getInt(key) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (now - last >= cooldownSeconds) {
      await _prefs?.setInt(key, now);
      return true;
    }
    return false;
  }

  /// Listen to latest distance_log document and notify if threshold breached.
  void startDeviceListener(
    String deviceId, {
    int cooldownSeconds = defaultCooldownSeconds,
  }) {
    _fireSub?.cancel();
    final coll = FirebaseFirestore.instance
        .collection('devices')
        .doc(deviceId)
        .collection('distance_logs')
        .orderBy('timestamp', descending: true)
        .limit(1);
    _fireSub = coll.snapshots().listen((snap) async {
      if (snap.docs.isEmpty) return;
      final data = snap.docs.first.data();
      final raw = data['distance'];
      double? distance;
      if (raw is num)
        distance = raw.toDouble();
      else if (raw is String)
        distance = double.tryParse(raw);
      if (distance == null) return;
      debugPrint('Device $deviceId latest distance: $distance');
      if (distance < 10.0) {
        final ok = await _canNotify(deviceId, cooldownSeconds: cooldownSeconds);
        if (ok) {
          final title = 'Flood Warning';
          final body =
              'High water level at $deviceId — ${distance.toStringAsFixed(1)} cm';
          await showNotification(
            title: title,
            body: body,
            payload: jsonEncode({'deviceId': deviceId, 'distance': distance}),
          );
        } else {
          debugPrint('Cooldown active, skipping notification for $deviceId');
        }
      }
    }, onError: (e) => debugPrint('Firestore listener error: $e'));
  }

  Future<void> dispose() async {
    await _fireSub?.cancel();
    _fireSub = null;
  }
}
