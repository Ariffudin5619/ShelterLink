import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/role_service.dart';
import '../services/family_service.dart';
import 'package:drc/utils/app_snackbar.dart';

class ShelterOccupantsPage extends StatefulWidget {
  final String shelterId;
  final String shelterName;
  const ShelterOccupantsPage({
    super.key,
    required this.shelterId,
    required this.shelterName,
  });

  @override
  State<ShelterOccupantsPage> createState() => _ShelterOccupantsPageState();
}

class _ShelterOccupantsPageState extends State<ShelterOccupantsPage> {
  String _filter = '';
  final FamilyService _svc = FamilyService();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('shelters')
          .doc(widget.shelterId)
          .get(),
      builder: (ctx, docSnap) {
        if (docSnap.connectionState == ConnectionState.waiting)
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        final doc = docSnap.data;
        final user = FirebaseAuth.instance.currentUser;
        final canManageFuture = doc != null
            ? (RoleService.fetchRole(user)
                  .then((r) => r.toLowerCase() == 'shelter_manager')
                  .then(
                    (isMgr) =>
                        isMgr ||
                        ((doc.data()?['managerId']?.toString() ?? '') ==
                            (user?.uid ?? '')),
                  ))
            : Future.value(false);
        return FutureBuilder<bool>(
          future: canManageFuture,
          builder: (c2, canSnap) {
            final isManager = canSnap.data == true;
            return Scaffold(
              appBar: AppBar(title: Text('Occupants — ${widget.shelterName}')),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search family or member',
                      ),
                      onChanged: (v) => setState(() => _filter = v),
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('shelters')
                          .doc(widget.shelterId)
                          .collection('families')
                          .orderBy('registeredAt', descending: true)
                          .snapshots(),
                      builder: (context, snap) {
                        if (snap.hasError)
                          return Center(child: Text('Error: ${snap.error}'));
                        if (!snap.hasData)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        final families = snap.data!.docs;
                        if (families.isEmpty)
                          return const Center(
                            child: Text('No families registered'),
                          );
                        return ListView.separated(
                          itemCount: families.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final f = families[idx];
                            final data = f.data();
                            final familyName = (data['familyName'] ?? 'Family')
                                .toString();
                            final contact = (data['contactName'] ?? '')
                                .toString();
                            final memberCount = (data['memberCount'] is int)
                                ? data['memberCount'] as int
                                : int.tryParse(
                                        data['memberCount']?.toString() ?? '0',
                                      ) ??
                                      0;

                            return StreamBuilder<
                              QuerySnapshot<Map<String, dynamic>>
                            >(
                              stream: f.reference
                                  .collection('members')
                                  .orderBy('fullName')
                                  .snapshots(),
                              builder: (ctx2, memSnap) {
                                final memDocs = memSnap.data?.docs ?? [];
                                final matchesFilter =
                                    _filter.isEmpty ||
                                    familyName.toLowerCase().contains(
                                      _filter.toLowerCase(),
                                    ) ||
                                    contact.toLowerCase().contains(
                                      _filter.toLowerCase(),
                                    ) ||
                                    memDocs.any(
                                      (m) => (m.data()['fullName'] ?? '')
                                          .toString()
                                          .toLowerCase()
                                          .contains(_filter.toLowerCase()),
                                    );
                                if (!matchesFilter)
                                  return const SizedBox.shrink();

                                return ExpansionTile(
                                  title: Text(
                                    '$familyName ($memberCount Members)',
                                  ),
                                  subtitle: Text(contact),
                                  children: [
                                    for (final m in memDocs)
                                      ListTile(
                                        leading: const Icon(Icons.person),
                                        title: Text(
                                          (m.data()['fullName'] ?? '')
                                              .toString(),
                                        ),
                                        subtitle: Text(
                                          '${m.data()['icNumber'] ?? ''} • ${m.data()['age'] ?? ''} • ${m.data()['gender'] ?? ''}',
                                        ),
                                      ),
                                    if (isManager)
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton.icon(
                                            onPressed: () async {
                                              final confirm =
                                                  await showDialog<bool>(
                                                    context: context,
                                                    builder: (c) => AlertDialog(
                                                      title: const Text(
                                                        'Remove Family',
                                                      ),
                                                      content: Text(
                                                        'Remove $familyName and all members?',
                                                      ),
                                                      actions: [
                                                        TextButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                false,
                                                              ),
                                                          child: const Text(
                                                            'Cancel',
                                                          ),
                                                        ),
                                                        ElevatedButton(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                c,
                                                                true,
                                                              ),
                                                          child: const Text(
                                                            'Remove',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                              if (confirm == true) {
                                                try {
                                                  await _svc.deleteFamily(
                                                    widget.shelterId,
                                                    f.id,
                                                  );
                                                  if (mounted) AppSnackbar.showSuccess(context, 'Family removed');
                                                } catch (e) {
                                                  if (mounted) AppSnackbar.showError(context, 'Failed to remove: $e');
                                                }
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.delete,
                                              color: Colors.red,
                                            ),
                                            label: const Text(
                                              'Remove',
                                              style: TextStyle(
                                                color: Colors.red,
                                              ),
                                            ),
                                          ),
                                        ],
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
                ],
              ),
            );
          },
        );
      },
    );
  }
}
