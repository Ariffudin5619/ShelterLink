import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class NeedModel {
  final String id;
  final String shelterId;
  final String itemName;
  final String category; // Food, Water, Medical, Others
  final int quantityNeeded;
  final int quantityReceived;
  final String unit;
  final String priorityLevel; // High, Medium, Low
  final String status; // Needed or Fulfilled
  final String description;
  final Timestamp createdAt;
  final Timestamp lastUpdated;

  NeedModel({
    required this.id,
    required this.shelterId,
    required this.itemName,
    required this.category,
    required this.quantityNeeded,
    required this.quantityReceived,
    required this.unit,
    required this.priorityLevel,
    required this.status,
    required this.description,
    required this.createdAt,
    required this.lastUpdated,
  });

  factory NeedModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    // Debug: print raw firestore document to inspect field names
    debugPrint('Donation Request Data: ${d}');
    final needed = (d['quantityNeeded'] is int)
        ? d['quantityNeeded'] as int
        : int.tryParse(d['quantityNeeded']?.toString() ?? '0') ?? 0;
    final received = (d['quantityReceived'] is int)
        ? d['quantityReceived'] as int
        : int.tryParse(d['quantityReceived']?.toString() ?? '0') ?? 0;
    // Support alternate field names used by donation_requests: targetQuantity/currentQuantity, priority, title/name, description
    final altNeeded = (d['targetQuantity'] is int)
        ? d['targetQuantity'] as int
        : int.tryParse(d['targetQuantity']?.toString() ?? '') ?? null;
    final altReceived = (d['currentQuantity'] is int)
        ? d['currentQuantity'] as int
        : int.tryParse(d['currentQuantity']?.toString() ?? '') ?? null;
    final finalNeeded = altNeeded ?? needed;
    final finalReceived = altReceived ?? received;
    final status =
        (d['status']?.toString()) ??
        (finalReceived >= finalNeeded ? 'Fulfilled' : 'Needed');
    return NeedModel(
      id: doc.id,
      shelterId: d['shelterId']?.toString() ?? '',
      itemName:
          d['itemName']?.toString() ??
          d['title']?.toString() ??
          d['name']?.toString() ??
          d['item']?.toString() ??
          'Untitled Request',
      category: d['category']?.toString() ?? 'Others',
      quantityNeeded: finalNeeded,
      quantityReceived: finalReceived,
      unit: d['unit']?.toString() ?? d['unitType']?.toString() ?? '',
      priorityLevel: (d['priorityLevel'] ?? d['priority'])?.toString() ?? 'Low',
      description: (d['description'] ?? d['desc'] ?? '')?.toString() ?? '',
      status: status,
      createdAt:
          d['createdAt'] as Timestamp? ??
          d['timestamp'] as Timestamp? ??
          Timestamp.now(),
      lastUpdated:
          d['lastUpdated'] as Timestamp? ??
          d['updatedAt'] as Timestamp? ??
          Timestamp.now(),
    );
  }

  double percentFulfilled() {
    if (quantityNeeded <= 0) return 0.0;
    return (quantityReceived / quantityNeeded).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toMap() => {
    'shelterId': shelterId,
    'itemName': itemName,
    'category': category,
    'quantityNeeded': quantityNeeded,
    'quantityReceived': quantityReceived,
    'unit': unit,
    'priorityLevel': priorityLevel,
    'description': description,
    'status': status,
    'createdAt': createdAt,
    'lastUpdated': lastUpdated,
  };
}
