import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/public_occupant.dart';
import '../services/role_service.dart';
import '../services/occupancy_pdf_service.dart';
import 'pdf_preview_screen.dart';
import 'dart:async';

class OccupantSearchPage extends StatefulWidget {
  final String shelterId;
  final String? shelterName;

  const OccupantSearchPage({
    super.key,
    required this.shelterId,
    this.shelterName,
  });

  @override
  State<OccupantSearchPage> createState() => _OccupantSearchPageState();
}

class _OccupantSearchPageState extends State<OccupantSearchPage> {
  String _search = '';

  // Stream that listens to families and their members and emits a list
  // of family maps: { 'familyId': id, 'familyDoc': DocumentSnapshot, 'members': List<QueryDocumentSnapshot> }
  Stream<List<Map<String, Object>>> _familiesWithMembersStream() {
    final controller = StreamController<List<Map<String, Object>>>();
    final db = FirebaseFirestore.instance;

    StreamSubscription? familiesSub;
    final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
    memberSubs = {};
    final Map<String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>
    memberDocsByFamily = {};
    final Map<String, DocumentSnapshot<Map<String, dynamic>>> familyDocs = {};

    void pushCombined() {
      final families = <Map<String, Object>>[];
      for (final fid in familyDocs.keys) {
        final famDoc = familyDocs[fid];
        final members = memberDocsByFamily[fid] ?? [];
        families.add({
          'familyId': fid,
          'familyDoc': famDoc!,
          'members': members,
        });
      }
      // sort families by family name (if present) for stable ordering
      families.sort((a, b) {
        final aDoc = a['familyDoc'] as DocumentSnapshot<Map<String, dynamic>>;
        final bDoc = b['familyDoc'] as DocumentSnapshot<Map<String, dynamic>>;
        final aName = (aDoc.data()?['familyName'] ?? aDoc.data()?['name'] ?? '')
            .toString();
        final bName = (bDoc.data()?['familyName'] ?? bDoc.data()?['name'] ?? '')
            .toString();
        return aName.compareTo(bName);
      });
      if (!controller.isClosed) controller.add(families);
    }

    familiesSub = db
        .collection('shelters')
        .doc(widget.shelterId)
        .collection('families')
        .snapshots()
        .listen(
          (familiesSnap) {
            final current = familiesSnap.docs.map((d) => d.id).toSet();

            // Cancel removed family member subscriptions
            final removed = memberSubs.keys
                .where((k) => !current.contains(k))
                .toList();
            for (final k in removed) {
              memberSubs[k]?.cancel();
              memberSubs.remove(k);
              memberDocsByFamily.remove(k);
              familyDocs.remove(k);
            }

            // ensure family docs map updated and subscribe to members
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
              final sub = membersColl.snapshots().listen(
                (membersSnap) {
                  memberDocsByFamily[fid] = membersSnap.docs;
                  pushCombined();
                },
                onError: (e) {
                  // ignore per-family errors
                },
              );
              memberSubs[fid] = sub;
            }

            // initial push
            pushCombined();
          },
          onError: (e) {
            if (!controller.isClosed) controller.addError(e);
          },
        );

    controller.onCancel = () async {
      await familiesSub?.cancel();
      for (final s in memberSubs.values) {
        await s.cancel();
      }
      memberSubs.clear();
      memberDocsByFamily.clear();
      familyDocs.clear();
    };

    return controller.stream;
  }

  Future<void> _refresh() async {
    final db = FirebaseFirestore.instance;
    try {
      final families = await db
          .collection('shelters')
          .doc(widget.shelterId)
          .collection('families')
          .get();
      for (final f in families.docs) {
        await db
            .collection('shelters')
            .doc(widget.shelterId)
            .collection('families')
            .doc(f.id)
            .collection('members')
            .get();
      }
    } catch (_) {
      // ignore
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.shelterName == null
              ? 'Occupants'
              : 'Occupants — ${widget.shelterName}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          children: [
            // Search bar
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search by family, name, or IC',
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
            const SizedBox(height: 12),

            // Stream + list with role check
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  future: FirebaseFirestore.instance
                      .collection('shelters')
                      .doc(widget.shelterId)
                      .get(),
                  builder: (ctx, shelterSnap) {
                    final shelterDoc = shelterSnap.data;
                    final canManageFuture = (shelterDoc != null)
                        ? RoleService.canManageShelter(
                            FirebaseAuth.instance.currentUser,
                            shelterDoc,
                          )
                        : Future.value(false);
                    return FutureBuilder<bool>(
                      future: canManageFuture,
                      builder: (c2, roleSnap) {
                        final canManage = roleSnap.data == true;
                        return StreamBuilder<List<Map<String, Object>>>(
                          stream: _familiesWithMembersStream(),
                          builder: (context, snap) {
                            if (snap.connectionState == ConnectionState.waiting)
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            if (snap.hasError)
                              return Center(
                                child: Text('Error: ${snap.error}'),
                              );
                            final families = snap.data ?? [];
                            if (families.isEmpty)
                              return const Center(
                                child: Text(
                                  '👥 No occupants currently registered',
                                ),
                              );

                            // Build family view models and apply search filtering
                            final List<Map<String, Object>>
                            familyViews = families.map((f) {
                              final fid = f['familyId'] as String;
                              final famDoc =
                                  f['familyDoc']
                                      as DocumentSnapshot<Map<String, dynamic>>;
                              final members = (f['members'] as List)
                                  .cast<
                                    QueryDocumentSnapshot<Map<String, dynamic>>
                                  >();
                              return {
                                'familyId': fid,
                                'familyDoc': famDoc,
                                'members': members,
                              };
                            }).toList();

                            // filter by search across family name, occupant name, ic number
                            final q = _search.toLowerCase();
                            final filtered = q.isEmpty
                                ? familyViews
                                : familyViews.where((fv) {
                                    final famDoc =
                                        fv['familyDoc']
                                            as DocumentSnapshot<
                                              Map<String, dynamic>
                                            >;
                                    final famName =
                                        (famDoc.data()?['familyName'] ??
                                                famDoc.data()?['name'] ??
                                                '')
                                            .toString()
                                            .toLowerCase();
                                    if (famName.contains(q)) return true;
                                    final members =
                                        fv['members']
                                            as List<
                                              QueryDocumentSnapshot<
                                                Map<String, dynamic>
                                              >
                                            >;
                                    for (final m in members) {
                                      final data = m.data();
                                      final fullName =
                                          (data['fullName'] ??
                                                  data['name'] ??
                                                  '')
                                              .toString()
                                              .toLowerCase();
                                      if (fullName.contains(q)) return true;
                                      final ic =
                                          (data['idNumber'] ??
                                                  data['icNumber'] ??
                                                  data['ic'] ??
                                                  data['id_no'] ??
                                                  '')
                                              .toString()
                                              .toLowerCase();
                                      if (ic.contains(q)) return true;
                                    }
                                    return false;
                                  }).toList();

                            if (filtered.isEmpty)
                              return const Center(
                                child: Text('🔍 No matching occupants found'),
                              );

                            final totalFamilies = families.length;
                            final totalOccupants = families.fold<int>(
                              0,
                              (acc, f) => acc + (f['members'] as List).length,
                            );

                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8.0,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                'Families: $totalFamilies',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Flexible(
                                              child: Text(
                                                'Occupants: $totalOccupants',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (canManage) ...[
                                        const SizedBox(width: 12),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: ElevatedButton.icon(
                                            icon: const Icon(
                                              Icons.picture_as_pdf,
                                            ),
                                            label: const Text(
                                              'Generate PDF Report',
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 12,
                                                  ),
                                            ),
                                            onPressed: () async {
                                              final reportId = DateTime.now()
                                                  .millisecondsSinceEpoch
                                                  .toString();
                                              final managerName =
                                                  FirebaseAuth
                                                      .instance
                                                      .currentUser
                                                      ?.displayName ??
                                                  FirebaseAuth
                                                      .instance
                                                      .currentUser
                                                      ?.email ??
                                                  'Shelter Manager';
                                              final shelterInfo = <String, dynamic>{
                                                'id':
                                                    shelterDoc?.id ??
                                                    widget.shelterId,
                                                'name':
                                                    shelterDoc
                                                        ?.data()?['name'] ??
                                                    shelterDoc
                                                        ?.data()?['shelterName'] ??
                                                    widget.shelterName ??
                                                    '',
                                                'address':
                                                    shelterDoc
                                                        ?.data()?['address'] ??
                                                    '',
                                                'capacity':
                                                    shelterDoc
                                                        ?.data()?['capacity'] ??
                                                    shelterDoc
                                                        ?.data()?['cap'] ??
                                                    '',
                                              };

                                              Navigator.of(context).push(
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      PdfPreviewScreen(
                                                        shelterInfo:
                                                            shelterInfo,
                                                        families: families,
                                                        managerName:
                                                            managerName,
                                                        reportId: reportId,
                                                      ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: ListView.separated(
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (ctx, idx) {
                                      final fv = filtered[idx];
                                      final famDoc =
                                          fv['familyDoc']
                                              as DocumentSnapshot<
                                                Map<String, dynamic>
                                              >;
                                      final fid = fv['familyId'] as String;
                                      final members = (fv['members'] as List)
                                          .cast<
                                            QueryDocumentSnapshot<
                                              Map<String, dynamic>
                                            >
                                          >();

                                      final famData = famDoc.data() ?? {};
                                      final familyName =
                                          (famData['familyName'] ??
                                                  famData['name'] ??
                                                  'Family $fid')
                                              .toString();

                                      // Attempt to identify head of family
                                      String headName =
                                          (famData['headName'] ??
                                                  famData['headOfFamily'] ??
                                                  famData['head'] ??
                                                  '')
                                              .toString();
                                      if (headName.isEmpty) {
                                        // search members for relationship 'head' or isHead flag
                                        for (final m in members) {
                                          final md = m.data();
                                          final rel = (md['relationship'] ?? '')
                                              .toString()
                                              .toLowerCase();
                                          if (rel.contains('head') ||
                                              (md['isHead'] == true)) {
                                            headName =
                                                (md['fullName'] ??
                                                        md['name'] ??
                                                        '')
                                                    .toString();
                                            break;
                                          }
                                        }
                                      }
                                      if (headName.isEmpty &&
                                          members.isNotEmpty) {
                                        headName =
                                            (members.first.data()['fullName'] ??
                                                    members.first
                                                        .data()['name'] ??
                                                    '')
                                                .toString();
                                      }

                                      // Use contactName and phoneNumber from family doc; compact card layout
                                      final contactName =
                                          (famData['contactName'] ??
                                                  famData['contact'] ??
                                                  '')
                                              .toString();
                                      final phoneNumber =
                                          (famData['phoneNumber'] ??
                                                  famData['phone'] ??
                                                  '')
                                              .toString();
                                      final memberCount = members.length;

                                      return Card(
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        elevation: 2,
                                        child: ExpansionTile(
                                          tilePadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 8,
                                              ),
                                          childrenPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                          title: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                familyName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.person,
                                                          size: 16,
                                                          color: Colors.black54,
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Flexible(
                                                          child: Text(
                                                            'Contact Person: ${contactName.isNotEmpty ? contactName : '-'}',
                                                            style:
                                                                const TextStyle(
                                                                  color: Colors
                                                                      .black54,
                                                                ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.phone,
                                                        size: 16,
                                                        color: Colors.black54,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        phoneNumber.isNotEmpty
                                                            ? phoneNumber
                                                            : '-',
                                                        style: const TextStyle(
                                                          color: Colors.black54,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.group,
                                                        size: 16,
                                                        color: Colors.black54,
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        '$memberCount',
                                                        style: const TextStyle(
                                                          color: Colors.black54,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          children: members.map((m) {
                                            final md = m.data();
                                            final fullName =
                                                (md['fullName'] ??
                                                        md['name'] ??
                                                        '')
                                                    .toString();
                                            final ic =
                                                (md['idNumber'] ??
                                                        md['icNumber'] ??
                                                        md['ic'] ??
                                                        md['id_no'] ??
                                                        '')
                                                    .toString();
                                            final age = (md['age'] ?? '')
                                                .toString();
                                            final gender = (md['gender'] ?? '')
                                                .toString();

                                            return ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 4,
                                                  ),
                                              leading: CircleAvatar(
                                                backgroundColor:
                                                    Colors.grey.shade200,
                                                child: const Icon(
                                                  Icons.person,
                                                  color: Colors.black54,
                                                  size: 18,
                                                ),
                                                radius: 18,
                                              ),
                                              title: Text(
                                                fullName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              subtitle: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'IC: ${ic.isNotEmpty ? ic : '-'}',
                                                    style: const TextStyle(
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Age: ${age.isNotEmpty ? age : '-'}    Gender: ${gender.isNotEmpty ? gender : '-'}',
                                                    style: const TextStyle(
                                                      color: Colors.black54,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              // Read-only view for managers: remove edit actions
                                              trailing: null,
                                            );
                                          }).toList(),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
