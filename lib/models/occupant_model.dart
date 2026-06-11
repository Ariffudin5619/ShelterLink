import 'package:cloud_firestore/cloud_firestore.dart';

class OccupantModel {
  final String id;
  final String fullName;
  final String idNumber;
  final String phoneNumber;
  final String gender;
  final int age;
  final Timestamp registrationDate;
  final String specialNeeds;
  final Map<String, dynamic>? emergencyContact;
  final String userId;

  OccupantModel({required this.id, required this.fullName, required this.idNumber, required this.phoneNumber, required this.gender, required this.age, required this.registrationDate, required this.specialNeeds, required this.emergencyContact, required this.userId});

  factory OccupantModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return OccupantModel(
      id: doc.id,
      fullName: d['fullName']?.toString() ?? '',
      idNumber: d['idNumber']?.toString() ?? d['ic']?.toString() ?? '',
      phoneNumber: d['phoneNumber']?.toString() ?? '',
      gender: d['gender']?.toString() ?? '',
      age: (d['age'] is int) ? d['age'] as int : int.tryParse(d['age']?.toString() ?? '0') ?? 0,
      registrationDate: d['registrationDate'] as Timestamp? ?? Timestamp.now(),
      specialNeeds: d['specialNeeds']?.toString() ?? '',
      emergencyContact: d['emergencyContact'] as Map<String, dynamic>?,
      userId: d['userId']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'fullName': fullName,
        'idNumber': idNumber,
        'phoneNumber': phoneNumber,
        'gender': gender,
        'age': age,
        'registrationDate': registrationDate,
        'specialNeeds': specialNeeds,
        'emergencyContact': emergencyContact,
        'userId': userId,
      };
}
