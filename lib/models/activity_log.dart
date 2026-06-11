import 'package:cloud_firestore/cloud_firestore.dart';

class ActivityLog {
  final String? id;
  final String actionType;
  final String description;
  final String userId;
  final String userName;
  final String userRole;
  final String? targetId;
  final String? targetType;
  final String performedBy;
  final String performedByRole;
  final Timestamp? timestamp;
  final Map<String, dynamic>? metadata;

  ActivityLog({
    this.id,
    required this.actionType,
    required this.description,
    required this.userId,
    required this.userName,
    required this.userRole,
    this.targetId,
    this.targetType,
    required this.performedBy,
    required this.performedByRole,
    this.timestamp,
    this.metadata,
  });

  Map<String, dynamic> toMap({bool serverTimestamp = true}) {
    final map = <String, dynamic>{
      'actionType': actionType,
      'description': description,
      'userId': userId,
      'userName': userName,
      'userRole': userRole,
      'targetId': targetId,
      'targetType': targetType,
      'performedBy': performedBy,
      'performedByRole': performedByRole,
      'metadata': metadata ?? {},
    };
    map['timestamp'] = serverTimestamp ? FieldValue.serverTimestamp() : timestamp;
    return map;
  }

  factory ActivityLog.fromMap(String id, Map<String, dynamic> map) {
    return ActivityLog(
      id: id,
      actionType: map['actionType'] ?? 'UNKNOWN',
      description: map['description'] ?? '',
      userId: map['userId'] ?? '',
      userName: map['userName'] ?? '',
      userRole: map['userRole'] ?? '',
      targetId: map['targetId'],
      targetType: map['targetType'],
      performedBy: map['performedBy'] ?? '',
      performedByRole: map['performedByRole'] ?? '',
      timestamp: map['timestamp'] is Timestamp ? map['timestamp'] as Timestamp : null,
      metadata: map['metadata'] is Map ? Map<String, dynamic>.from(map['metadata'] as Map) : null,
    );
  }
}
