import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/need_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'role_service.dart';

class NeedsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Stream needs for a specific shelter
  Stream<List<NeedModel>> streamNeedsForShelter(String shelterId) async* {
    // Prefer canonical 'donation_requests' if present (created by some manager flows).
    final donationColl = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('donation_requests');
    try {
      final sample = await donationColl.limit(1).get();
      if (sample.docs.isNotEmpty) {
        yield* donationColl
            .orderBy('lastUpdated', descending: true)
            .snapshots()
            .map((snap) => snap.docs.map((d) => NeedModel.fromDoc(d)).toList());
        return;
      }
    } catch (_) {
      // ignore and fallback
    }

    // Fallback to legacy 'needs' collection under shelter
    final coll = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('needs')
        .orderBy('lastUpdated', descending: true);
    yield* coll.snapshots().map(
      (snap) => snap.docs.map((d) => NeedModel.fromDoc(d)).toList(),
    );
  }

  /// Add a need
  Future<void> addNeed(
    String shelterId, {
    required String itemName,
    required String category,
    required int neededQuantity,
    int receivedQuantity = 0,
    required String unit,
    required String priority,
  }) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(
      FirebaseAuth.instance.currentUser,
      shelterDoc as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (!authorized) throw Exception('Permission denied');
    final coll = _db.collection('shelters').doc(shelterId).collection('needs');
    final now = FieldValue.serverTimestamp();
    final status = (receivedQuantity >= neededQuantity)
        ? 'Fulfilled'
        : 'Needed';
    await coll.add({
      'itemName': itemName,
      'category': category,
      'quantityNeeded': neededQuantity,
      'quantityReceived': receivedQuantity,
      'unit': unit,
      'priorityLevel': priority,
      'status': status,
      'createdAt': now,
      'lastUpdated': now,
      'shelterId': shelterId,
    });
  }

  /// Update a need's fields
  Future<void> updateNeed(
    String shelterId,
    String needId,
    Map<String, dynamic> updates,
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
        .collection('needs')
        .doc(needId);
    // If quantities updated, recompute status
    final existing = await doc.get();
    final data = existing.data() ?? {};
    final existingNeeded = (data['quantityNeeded'] is int)
        ? data['quantityNeeded'] as int
        : int.tryParse((data['quantityNeeded'] ?? '').toString()) ?? 0;
    final existingReceived = (data['quantityReceived'] is int)
        ? data['quantityReceived'] as int
        : int.tryParse((data['quantityReceived'] ?? '').toString()) ?? 0;
    final newNeeded = updates.containsKey('quantityNeeded')
        ? (updates['quantityNeeded'] as int)
        : existingNeeded;
    final newReceived = updates.containsKey('quantityReceived')
        ? (updates['quantityReceived'] as int)
        : existingReceived;
    updates['lastUpdated'] = FieldValue.serverTimestamp();
    updates['status'] = (newReceived >= newNeeded) ? 'Fulfilled' : 'Needed';
    await doc.update(updates);
  }

  /// Delete a need
  Future<void> deleteNeed(String shelterId, String needId) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(
      FirebaseAuth.instance.currentUser,
      shelterDoc as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (!authorized) throw Exception('Permission denied');
    final doc = _db
        .collection('shelters')
        .doc(shelterId)
        .collection('needs')
        .doc(needId);
    await doc.delete();
  }
}
