import 'package:cloud_firestore/cloud_firestore.dart';

class Need {
  final String id;
  final String item;
  final int quantity;
  final bool urgent;
  final bool fulfilled;
  final Timestamp timestamp;

  Need({
    required this.id,
    required this.item,
    required this.quantity,
    required this.urgent,
    required this.fulfilled,
    required this.timestamp,
  });

  factory Need.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Need(
      id: doc.id,
      item: (d['item'] ?? '').toString(),
      quantity: d['quantity'] is int ? d['quantity'] as int : int.tryParse((d['quantity'] ?? '').toString()) ?? 0,
      urgent: d['urgent'] == true,
      fulfilled: d['fulfilled'] == true,
      timestamp: d['timestamp'] ?? Timestamp.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'item': item,
        'quantity': quantity,
        'urgent': urgent,
        'fulfilled': fulfilled,
        'timestamp': timestamp,
      };
}
