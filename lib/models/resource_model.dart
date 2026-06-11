import 'package:cloud_firestore/cloud_firestore.dart';

class ResourceModel {
  final String id;
  final String shelterId;
  final String category;
  final String name;
  final int quantity;
  final String unit;
  final Timestamp createdAt;
  final Timestamp updatedAt;

  ResourceModel({
    required this.id,
    required this.shelterId,
    required this.category,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ResourceModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return ResourceModel(
      id: doc.id,
      shelterId: d['shelterId']?.toString() ?? '',
      category: d['category']?.toString() ?? 'Others',
      name: d['name']?.toString() ?? d['itemName']?.toString() ?? '',
      quantity: (d['quantity'] is int)
          ? d['quantity'] as int
          : int.tryParse(d['quantity']?.toString() ?? '0') ?? 0,
      unit: d['unit']?.toString() ?? '',
      createdAt:
          d['createdAt'] as Timestamp? ??
          d['created_at'] as Timestamp? ??
          Timestamp.now(),
      updatedAt:
          d['updatedAt'] as Timestamp? ??
          d['updated_at'] as Timestamp? ??
          Timestamp.now(),
    );
  }

  Map<String, dynamic> toMap() => {
    'shelterId': shelterId,
    'category': category,
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}
