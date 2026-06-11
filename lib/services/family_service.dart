import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FamilyService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Register a family with its members transactionally.
  Future<void> registerFamily({
    required String shelterId,
    required String familyName,
    required String contactName,
    required String phoneNumber,
    required int memberCount,
    required List<Map<String, dynamic>> members,
  }) async {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null) throw Exception('Not signed in');

    // Ensure user has no other active registration across any shelter
    final existing = await _db
        .collectionGroup('families')
        .where('registeredBy', isEqualTo: currentUid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty)
      throw Exception(
        'You are already registered in a shelter. Leave it before registering another.',
      );

    final shelterRef = _db.collection('shelters').doc(shelterId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(shelterRef);
      if (!snap.exists) throw Exception('Shelter not found');
      final s = snap.data()!;
      final cap = (s['capacity'] is int)
          ? s['capacity'] as int
          : (s['Capacity'] is int ? s['Capacity'] as int : 0);
      final occ = (s['occupancy'] is int)
          ? s['occupancy'] as int
          : (s['occupied'] is int ? s['occupied'] as int : 0);
      final available = cap - occ;
      if (memberCount > available)
        throw Exception('Not enough space available in this shelter.');

      final familyRef = shelterRef.collection('families').doc();
      tx.set(familyRef, {
        'familyName': familyName,
        'contactName': contactName,
        'phoneNumber': phoneNumber,
        'memberCount': memberCount,
        'registeredBy': currentUid,
        'status': 'active',
        'registeredAt': FieldValue.serverTimestamp(),
      });

      for (final m in members) {
        final memRef = familyRef.collection('members').doc();
        tx.set(memRef, {
          'fullName': m['fullName'] ?? '',
          'icNumber': m['icNumber'] ?? '',
          'age': m['age'] ?? 0,
          'gender': m['gender'] ?? '',
        });
      }

      tx.update(shelterRef, {'occupancy': (occ ?? 0) + memberCount});
    });
  }

  /// Returns true if the current user has an active registration anywhere.
  Future<bool> hasActiveRegistrationAnywhere() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    final q = await _db
        .collectionGroup('families')
        .where('registeredBy', isEqualTo: uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();
    return q.docs.isNotEmpty;
  }

  /// Find the active family registration for current user, if any.
  /// Returns a map with keys: 'shelterId' and 'familyId' when found, otherwise null.
  Future<Map<String, String>?> findActiveRegistrationForCurrentUser() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final q = await _db
        .collectionGroup('families')
        .where('registeredBy', isEqualTo: uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();
    if (q.docs.isEmpty) return null;
    final doc = q.docs.first;
    final familyRef = doc.reference;
    final shelterRef = familyRef.parent.parent; // shelters/{shelterId}
    if (shelterRef == null) return null;
    return {'shelterId': shelterRef.id, 'familyId': familyRef.id};
  }

  /// Exit (check out) the family registration created by current user in the given shelter.
  Future<void> exitFamilyInShelter(String shelterId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('Not signed in');

    final shelterRef = _db.collection('shelters').doc(shelterId);
    final familiesQ = await shelterRef
        .collection('families')
        .where('registeredBy', isEqualTo: uid)
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get();
    if (familiesQ.docs.isEmpty)
      throw Exception('No active registration found in this shelter');
    final famDoc = familiesQ.docs.first;
    final famRef = famDoc.reference;
    final memberCount = (famDoc.data()['memberCount'] is int)
        ? famDoc.data()['memberCount'] as int
        : int.tryParse(famDoc.data()['memberCount']?.toString() ?? '0') ?? 0;

    await _db.runTransaction((tx) async {
      final sSnap = await tx.get(shelterRef);
      if (!sSnap.exists) throw Exception('Shelter not found');
      final s = sSnap.data()!;
      final occ = (s['occupancy'] is int)
          ? s['occupancy'] as int
          : (s['occupied'] is int ? s['occupied'] as int : 0);

      // Mark as exited and record timestamp
      tx.update(famRef, {
        'status': 'exited',
        'exitedAt': FieldValue.serverTimestamp(),
      });
      tx.update(shelterRef, {'occupancy': (occ ?? 0) - memberCount});
    });
  }

  Future<void> deleteFamily(String shelterId, String familyId) async {
    final shelterRef = _db.collection('shelters').doc(shelterId);
    final familyRef = shelterRef.collection('families').doc(familyId);

    // Read memberCount then batch delete members + family and update occupancy.
    final familySnap = await familyRef.get();
    if (!familySnap.exists) throw Exception('Family not found');
    final f = familySnap.data()!;
    final memberCount = (f['memberCount'] is int)
        ? f['memberCount'] as int
        : int.tryParse(f['memberCount']?.toString() ?? '0') ?? 0;

    final batch = _db.batch();
    final membersSnap = await familyRef.collection('members').get();
    for (final d in membersSnap.docs) batch.delete(d.reference);
    batch.delete(familyRef);
    batch.update(shelterRef, {'occupancy': FieldValue.increment(-memberCount)});
    await batch.commit();
  }
}
