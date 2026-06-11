import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class OccupantPublicSearchPage extends StatefulWidget {
  final String shelterId;
  final String? shelterName;

  const OccupantPublicSearchPage({
    super.key,
    required this.shelterId,
    this.shelterName,
  });

  @override
  State<OccupantPublicSearchPage> createState() =>
      _OccupantPublicSearchPageState();
}

class _OccupantPublicSearchPageState extends State<OccupantPublicSearchPage> {
  String _query = '';

  Stream<List<Map<String, dynamic>>> _membersStream() {
    final controller = StreamController<List<Map<String, dynamic>>>();
    final db = FirebaseFirestore.instance;

    StreamSubscription? familiesSub;
    final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
    memberSubs = {};
    final Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>
    memberDocsByFamily = {};
    final Map<String, DocumentSnapshot<Map<String, dynamic>>> familyDocs = {};

    void pushCombined() {
      final all = <Map<String, dynamic>>[];
      for (final fid in familyDocs.keys) {
        final famDoc = familyDocs[fid];
        final members = memberDocsByFamily[fid] ?? [];
        final familyStatus = famDoc?.data()?['status'] ?? '';
        for (final m in members) {
          final md = m.data();
          all.add({
            'fullName': (md['fullName'] ?? md['name'] ?? '').toString(),
            'age': md['age']?.toString() ?? '',
            'gender': md['gender'] ?? '',
          });
        }
      }
      if (!controller.isClosed) controller.add(all);
    }

    familiesSub = db
        .collection('shelters')
        .doc(widget.shelterId)
        .collection('families')
        .snapshots()
        .listen(
          (familiesSnap) {
            final current = familiesSnap.docs.map((d) => d.id).toSet();

            // cancel removed
            final removed = memberSubs.keys
                .where((k) => !current.contains(k))
                .toList();
            for (final k in removed) {
              memberSubs[k]?.cancel();
              memberSubs.remove(k);
              memberDocsByFamily.remove(k);
              familyDocs.remove(k);
            }

            for (final familyDoc in familiesSnap.docs) {
              final fid = familyDoc.id;
              familyDocs[fid] = familyDoc;
              if (memberSubs.containsKey(fid)) continue;
              final membersColl = db
                  .collection('shelters')
                  .doc(widget.shelterId)
                  .collection('families')
                  .doc(fid)
                  .collection('members');
              final sub = membersColl.snapshots().listen((membersSnap) {
                memberDocsByFamily[fid] = membersSnap.docs;
                pushCombined();
              }, onError: (_) {});
              memberSubs[fid] = sub;
            }

            pushCombined();
          },
          onError: (e) {
            if (!controller.isClosed) controller.addError(e);
          },
        );

    controller.onCancel = () async {
      await familiesSub?.cancel();
      for (final s in memberSubs.values) await s.cancel();
      memberSubs.clear();
      memberDocsByFamily.clear();
      familyDocs.clear();
    };

    return controller.stream;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search Occupants')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search occupants by name',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 8),
            const Text(
              'Personal identification information is hidden for privacy and security purposes.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _membersStream(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting)
                    return const Center(child: CircularProgressIndicator());
                  if (snap.hasError)
                    return Center(child: Text('Error: ${snap.error}'));
                  final all = snap.data ?? [];
                  if (all.isEmpty)
                    return const Center(
                      child: Text('👥 No occupants currently registered'),
                    );
                  final filtered = _query.isEmpty
                      ? all
                      : all
                            .where(
                              (m) => (m['fullName'] ?? '')
                                  .toString()
                                  .toLowerCase()
                                  .contains(_query),
                            )
                            .toList();
                  if (filtered.isEmpty)
                    return const Center(
                      child: Text('🔍 No matching occupants found'),
                    );

                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final m = filtered[i];
                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          title: Text(
                            m['fullName'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Text(
                                'Age: ${m['age'] ?? '-'}',
                                style: const TextStyle(color: Colors.black87),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Gender: ${m['gender'] ?? '-'}',
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                          // No registration status displayed for privacy
                          trailing: null,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
