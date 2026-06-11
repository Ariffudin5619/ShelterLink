import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/activity_log.dart';

/// Centralized activity logger service.
class ActivityLoggerService {
  ActivityLoggerService._private();
  static final ActivityLoggerService instance = ActivityLoggerService._private();

  final _db = FirebaseFirestore.instance;
  final _collection = 'activity_logs';

  /// Generic log helper. It will attempt to populate performedBy and performedByRole
  /// using the current authenticated user and the `users` collection.
  Future<void> logAction({
    required String actionType,
    required String description,
    required String userId,
    required String userName,
    required String userRole,
    String? targetId,
    String? targetType,
    Map<String, dynamic>? metadata,
    String? performedBy,
    String? performedByRole,
  }) async {
    try {
      final current = FirebaseAuth.instance.currentUser;
      String actor = performedBy ?? (current?.uid ?? 'system');
      String actorRole = performedByRole ?? 'system';

      if ((performedBy == null || performedByRole == null) && current != null) {
        // try to fetch role and name from users collection
        final doc = await _db.collection('users').doc(current.uid).get();
        if (doc.exists) {
          actorRole = performedByRole ?? (doc.data()?['role']?.toString() ?? actorRole);
        }
      }

      final log = ActivityLog(
        actionType: actionType,
        description: description,
        userId: userId,
        userName: userName,
        userRole: userRole,
        targetId: targetId,
        targetType: targetType,
        performedBy: actor,
        performedByRole: actorRole,
        metadata: metadata ?? {},
      );

      await _db.collection(_collection).add(log.toMap());
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Failed to write activity log: $e');
        debugPrintStack(stackTrace: st);
      }
    }
  }

  /// Stream logs for a specific user (real-time). Ordered newest first.
  Stream<QuerySnapshot<Map<String, dynamic>>> streamForUser(String userId, {int limit = 50}) {
    return _db.collection(_collection).where('userId', isEqualTo: userId).orderBy('timestamp', descending: true).limit(limit).snapshots();
  }
}
