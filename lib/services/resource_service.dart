import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/resource_model.dart';
import 'role_service.dart';

class ResourceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<ResourceModel>> streamResources(String shelterId) {
    return _db
        .collection('shelters')
        .doc(shelterId)
        .collection('resources')
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map((d) => ResourceModel.fromDoc(d)).toList());
  }

  Future<void> addResource(String shelterId, Map<String, dynamic> data) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(
      FirebaseAuth.instance.currentUser,
      shelterDoc as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (!authorized) throw Exception('Permission denied');
    final col = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('resources');
    final now = FieldValue.serverTimestamp();
    final payload = {
      'shelterId': shelterId,
      'name': data['name'] ?? data['itemName'] ?? '',
      'quantity': data['quantity'] ?? 0,
      'unit': data['unit'] ?? '',
      'category': data['category'] ?? 'Food',
      'createdAt': now,
      'updatedAt': now,
    };
    await col.add(payload);
  }

  Future<void> updateResource(
    String shelterId,
    String resourceId,
    Map<String, dynamic> data,
  ) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(
      FirebaseAuth.instance.currentUser,
      shelterDoc as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (!authorized) throw Exception('Permission denied');
    final doc = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('resources')
        .doc(resourceId);
    final payload = {...data, 'updatedAt': FieldValue.serverTimestamp()};
    // normalize name field
    if (payload.containsKey('itemName') && !payload.containsKey('name'))
      payload['name'] = payload['itemName'];
    await doc.update(payload);
  }

  Future<void> deleteResource(String shelterId, String resourceId) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(
      FirebaseAuth.instance.currentUser,
      shelterDoc as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (!authorized) throw Exception('Permission denied');
    final doc = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('resources')
        .doc(resourceId);
    await doc.delete();
  }
}
