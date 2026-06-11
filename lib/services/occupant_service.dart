import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/occupant_model.dart';
import 'role_service.dart';

class OccupantService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<List<OccupantModel>> streamOccupants(String shelterId) {
    return _db.collection('shelters').doc(shelterId).collection('occupants').orderBy('registrationDate', descending: true).snapshots().map((snap) => snap.docs.map((d) => OccupantModel.fromDoc(d)).toList());
  }

  Future<void> addOccupant(String shelterId, Map<String, dynamic> data) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(FirebaseAuth.instance.currentUser, shelterDoc as DocumentSnapshot<Map<String, dynamic>>);
    if (!authorized) throw Exception('Permission denied');
    final col = _db.collection('shelters').doc(shelterId).collection('occupants');
    await col.add({...data, 'registrationDate': FieldValue.serverTimestamp()});
  }

  Future<void> removeOccupant(String shelterId, String occupantId) async {
    final shelterDoc = await _db.collection('shelters').doc(shelterId).get();
    final authorized = await RoleService.canManageShelter(FirebaseAuth.instance.currentUser, shelterDoc as DocumentSnapshot<Map<String, dynamic>>);
    if (!authorized) throw Exception('Permission denied');
    await _db.collection('shelters').doc(shelterId).collection('occupants').doc(occupantId).delete();
  }
}
