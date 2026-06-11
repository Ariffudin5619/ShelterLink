import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/shelter_model.dart';

class ShelterService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Stream of all shelters (active collection). Real-time updates from Firestore.
  Stream<List<ShelterModel>> streamShelters({
    bool onlyActive = false,
    String? shelterStatus,
  }) {
    Query<Map<String, dynamic>> coll = _db.collection('shelters');
    if (onlyActive) coll = coll.where('isActive', isEqualTo: true);
    if (shelterStatus != null)
      coll = coll.where('shelterStatus', isEqualTo: shelterStatus);
    return coll.snapshots().map(
      (snap) => snap.docs.map((d) {
        // schedule migration if legacy 'name' exists but 'shelterName' missing
        final data = d.data();
        if (data != null &&
            (data['shelterName'] == null ||
                (data['shelterName'] as String).isEmpty) &&
            (data['name'] != null)) {
          // fire-and-forget migration
          _db
              .collection('shelters')
              .doc(d.id)
              .update({
                'shelterName': data['name'],
                'name': FieldValue.delete(),
              })
              .catchError((_) {});
        }
        return ShelterModel.fromFirestore(d);
      }).toList(),
    );
  }

  /// Get a single shelter by id
  Future<ShelterModel?> getShelter(String id) async {
    final doc = await _db.collection('shelters').doc(id).get();
    if (!doc.exists) return null;
    final data = doc.data();
    if (data != null &&
        (data['shelterName'] == null ||
            (data['shelterName'] as String).isEmpty) &&
        (data['name'] != null)) {
      // migrate
      try {
        await _db.collection('shelters').doc(id).update({
          'shelterName': data['name'],
          'name': FieldValue.delete(),
        });
      } catch (_) {}
    }
    return ShelterModel.fromFirestore(doc);
  }
}
