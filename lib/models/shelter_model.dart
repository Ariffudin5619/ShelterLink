import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class ShelterModel {
  final String id;
  final String shelterName;
  final String address;
  final double latitude;
  final double longitude;
  final int capacity;
  final int occupied;
  final String status;
  final bool isActive;

  ShelterModel({
    required this.id,
    required this.shelterName,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.capacity,
    required this.occupied,
    required this.status,
    this.isActive = true,
  });

  int get available => (capacity - occupied).clamp(0, capacity);

  factory ShelterModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? {};
    // Read location map strictly from 'location' and do not read legacy top-level lat/lng fields.
    final location = (data['location'] is Map<String, dynamic>)
        ? Map<String, dynamic>.from(data['location'] as Map)
        : null;
    final lat = (location != null)
        ? (location['lat'] as num?)?.toDouble() ?? 0.0
        : 0.0;
    final lng = (location != null)
        ? (location['lng'] as num?)?.toDouble() ?? 0.0
        : 0.0;
    // Debug log: show the parsed location data for troubleshooting
    debugPrint(
      'ShelterModel.fromFirestore id=${doc.id} name=${(data['shelterName'] ?? data['name'] ?? '')} location=$location lat=$lat lng=$lng',
    );
    return ShelterModel(
      id: doc.id,
      shelterName: (data['shelterName'] ?? data['name'] ?? data['Name'] ?? '')
          .toString(),
      address: (data['address'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
      capacity: (data['capacity'] is num)
          ? (data['capacity'] as num).toInt()
          : int.tryParse((data['capacity'] ?? '0').toString()) ?? 0,
      occupied: (data['occupied'] is num)
          ? (data['occupied'] as num).toInt()
          : int.tryParse((data['occupied'] ?? '0').toString()) ?? 0,
      status: (data['shelterStatus'] ?? data['status'] ?? '').toString(),
      isActive: (data['isActive'] is bool)
          ? data['isActive'] as bool
          : (data['isActive'] == null
                ? true
                : (data['isActive'].toString().toLowerCase() == 'true')),
    );
  }

  // Backwards-compatible getter for existing code that references `name`.
  String get name => shelterName;
}
