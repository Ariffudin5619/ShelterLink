import 'package:cloud_firestore/cloud_firestore.dart';

class Report {
  final int? id;
  final String? docId;
  final String? userId;
  final String? reporterName;
  final String? reporterEmail;
  final String? reporterPhone;
  final String? details;
  final String? type;
  final double? latitude;
  final double? longitude;
  final String? address;
  final Map<String, dynamic>? addressComponents;
  final String status;
  final List<String> images;
  final Timestamp? createdAt;
  final String state;
  final String district;

  Report({
    this.id,
    this.docId,
    this.userId,
    this.reporterName,
    this.reporterEmail,
    this.reporterPhone,
    this.details,
    this.type,
    this.latitude,
    this.longitude,
    this.address,
    this.addressComponents,
    required this.status,
    this.images = const [],
    this.createdAt,
    this.state = '',
    this.district = '',
  });

  factory Report.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    double? lat;
    double? lon;
    final rawLat = data['latitude'];
    final rawLon = data['longitude'];
    if (rawLat is num) lat = rawLat.toDouble();
    if (rawLon is num) lon = rawLon.toDouble();
    if (rawLat is String) lat = double.tryParse(rawLat);
    if (rawLon is String) lon = double.tryParse(rawLon);

    return Report(
      id: data['id'] is int
          ? data['id'] as int
          : (data['id'] is String ? int.tryParse(data['id']) : null),
      docId: doc.id,
      userId: data['userId']?.toString(),
      reporterName: data['reporterName']?.toString(),
      reporterEmail: data['reporterEmail']?.toString(),
      reporterPhone: data['reporterPhone']?.toString(),
      details: data['details']?.toString(),
      type: data['type']?.toString(),
      latitude: lat,
      longitude: lon,
      address: data['address']?.toString(),
      addressComponents: data['addressComponents'] as Map<String, dynamic>?,
      status: (data['status']?.toString() ?? 'pending'),
      images: (data['imageUrls'] is List)
          ? List<String>.from(data['imageUrls'] as List)
          : (data['images'] is List
                ? List<String>.from(data['images'] as List)
                : <String>[]),
      createdAt: data['createdAt'] as Timestamp?,
      state: (data['state']?.toString() ?? ''),
      district: (data['district']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'reporterName': reporterName,
    'reporterEmail': reporterEmail,
    'reporterPhone': reporterPhone,
    'details': details,
    'type': type,
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
    'addressComponents': addressComponents,
    'status': status,
    'images': images,
    'createdAt': createdAt,
    'state': state,
    'district': district,
  };

  Map<String, dynamic> toFirestore() => toJson();
}
