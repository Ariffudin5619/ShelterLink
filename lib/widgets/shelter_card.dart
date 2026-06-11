import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/role_service.dart';
import 'package:flutter/material.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:flutter_animate/flutter_animate.dart';

class Shelter {
  final String id;
  final String name;
  final String address;
  final String? imageUrl;
  final Map<String, int> resources; // resource name -> available count
  final String? district;
  final String? state;

  Shelter({
    required this.id,
    required this.name,
    required this.address,
    this.district,
    this.state,
    this.imageUrl,
    Map<String, int>? resources,
  }) : resources = resources ?? const {};
}

class ShelterCard extends StatefulWidget {
  final Shelter shelter;
  final VoidCallback? onTap;
  const ShelterCard({super.key, required this.shelter, this.onTap});

  @override
  State<ShelterCard> createState() => _ShelterCardState();
}

class _ShelterCardState extends State<ShelterCard> {
  bool _hover = false;
  bool? _optimisticValue;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('shelters')
              .doc(widget.shelter.id)
              .snapshots(),
          builder: (context, snap) {
            final doc = snap.data;
            final docData = doc?.data() ?? {};
            final statusStr =
              (docData['shelterStatus'] ??
                  docData['status'] ??
                  (docData['isActive'] == false ? 'offline' : 'online'))
                .toString()
                .toLowerCase();
            final isOnline = statusStr == 'online';
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(_hover ? 0.12 : 0.06),
                    blurRadius: _hover ? 16 : 6,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 520;
                  // Remove visible status badge; keep only the Switch as the status UI
                  Widget statusBadge = const SizedBox.shrink();

                  // action buttons (visible to managers only)
                  Widget actions = FutureBuilder<bool>(
                    future: doc != null
                        ? RoleService.canManageShelter(
                            FirebaseAuth.instance.currentUser,
                            doc as DocumentSnapshot<Map<String, dynamic>>,
                          )
                        : Future.value(false),
                    builder: (c, snap) {
                      final canManage = snap.data == true;
                      if (!canManage) return const SizedBox.shrink();
                      return Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          IconButton(
                            onPressed: () {},
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit, size: 20),
                          ),
                          IconButton(
                            onPressed: () {},
                            tooltip: 'Delete',
                            icon: const Icon(Icons.delete, size: 20),
                          ),
                          IconButton(
                            onPressed: () {},
                            tooltip: 'Inventory',
                            icon: const Icon(Icons.inventory_2, size: 20),
                          ),
                        ],
                      );
                    },
                  );

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // image
                      Hero(
                        tag: 'shelter-${widget.shelter.id}',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child:
                                      widget.shelter.imageUrl != null &&
                                          widget.shelter.imageUrl!.isNotEmpty
                                      ? Image.network(
                                          widget.shelter.imageUrl!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(Icons.home),
                                        )
                                      : Container(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primaryContainer,
                                          child: const Icon(Icons.home),
                                        ),
                                ),
                                // bookmark
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                                    stream:
                                        FirebaseAuth.instance.currentUser !=
                                            null
                                        ? FirebaseFirestore.instance
                                              .collection('users')
                                              .doc(
                                                FirebaseAuth
                                                    .instance
                                                    .currentUser!
                                                    .uid,
                                              )
                                              .collection('saved_shelters')
                                              .doc(widget.shelter.id)
                                              .snapshots()
                                        : Stream<
                                            DocumentSnapshot<
                                              Map<String, dynamic>
                                            >
                                          >.empty(),
                                    builder: (context, snap) {
                                      final saved =
                                          snap.hasData && snap.data!.exists;
                                      return Material(
                                        color: Colors.white.withOpacity(0.06),
                                        elevation: 4,
                                        shape: const CircleBorder(),
                                        child:
                                            InkWell(
                                              customBorder:
                                                  const CircleBorder(),
                                              onTap: () async {
                                                final user = FirebaseAuth
                                                    .instance
                                                    .currentUser;
                                                if (user == null) {
                                                  AppSnackbar.showInfo(
                                                    context,
                                                    'Sign in to save shelters',
                                                  );
                                                  return;
                                                }
                                                final ref = FirebaseFirestore
                                                    .instance
                                                    .collection('users')
                                                    .doc(user.uid)
                                                    .collection(
                                                      'saved_shelters',
                                                    )
                                                    .doc(widget.shelter.id);
                                                try {
                                                  if (saved) {
                                                    await ref.delete();
                                                    if (context.mounted)
                                                      AppSnackbar.showInfo(
                                                        context,
                                                        'Shelter removed from favorites',
                                                      );
                                                  } else {
                                                    await ref.set({
                                                      'shelterId':
                                                          widget.shelter.id,
                                                      'shelterName':
                                                          widget.shelter.name,
                                                      'district':
                                                          widget
                                                              .shelter
                                                              .district ??
                                                          '',
                                                      'state':
                                                          widget
                                                              .shelter
                                                              .state ??
                                                          '',
                                                      'savedAt':
                                                          FieldValue.serverTimestamp(),
                                                    });
                                                    if (context.mounted)
                                                      AppSnackbar.showSuccess(
                                                        context,
                                                        'Shelter added to favorites',
                                                      );
                                                  }
                                                } catch (e) {
                                                  if (context.mounted)
                                                    AppSnackbar.showError(
                                                      context,
                                                      'Failed: $e',
                                                    );
                                                }
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                child: Icon(
                                                  saved
                                                      ? Icons.bookmark
                                                      : Icons.bookmark_outline,
                                                  size: 18,
                                                  color: saved
                                                      ? Theme.of(
                                                          context,
                                                        ).colorScheme.primary
                                                      : Colors.white,
                                                ),
                                              ),
                                            ).animate().scale(
                                              duration: 200.ms,
                                              curve: Curves.easeOut,
                                            ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 12),

                      // center content
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    widget.shelter.name,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (!isNarrow) statusBadge,
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.shelter.address,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: widget.shelter.resources.entries
                                  .take(3)
                                  .map(
                                    (e) => Chip(
                                      label: Text(
                                        '${e.key}: ${e.value}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            if (isNarrow) const SizedBox(height: 8),
                            if (isNarrow)
                              Align(
                                alignment: Alignment.centerRight,
                                child: actions,
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 12),

                      // right controls
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FutureBuilder<bool>(
                            future: doc != null
                                ? RoleService.canManageShelter(
                                    FirebaseAuth.instance.currentUser,
                                    doc
                                        as DocumentSnapshot<
                                          Map<String, dynamic>
                                        >,
                                  )
                                : Future.value(false),
                            builder: (c, snap) {
                              final canManage = snap.data == true;
                              final displayed = _optimisticValue ?? isOnline;
                              return Switch(
                                value: displayed,
                                activeColor: Colors.green,
                                inactiveThumbColor: Colors.grey,
                                onChanged: canManage
                                    ? (v) async {
                                        // confirmation when disabling
                                        if (!v) {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (c) => AlertDialog(
                                              title: const Text('Disable Shelter?'),
                                              content: const Text(
                                                'This shelter will no longer be visible to the public and will be removed from the Public Portal map. Continue?',
                                              ),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                                ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Disable')),
                                              ],
                                            ),
                                          );
                                          if (confirm != true) return;
                                        }

                                        // optimistic update
                                        final previous = displayed;
                                        setState(() => _optimisticValue = v);

                                        final docRef = FirebaseFirestore.instance.collection('shelters').doc(widget.shelter.id);
                                        try {
                                          final shelterDoc = await docRef.get();
                                          final authorized = await RoleService.canManageShelter(FirebaseAuth.instance.currentUser, shelterDoc as DocumentSnapshot<Map<String, dynamic>>);
                                          if (!authorized) {
                                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permission denied')));
                                            setState(() => _optimisticValue = previous);
                                            return;
                                          }

                                          await docRef.update({
                                            'shelterStatus': v ? 'online' : 'offline',
                                            'status': v ? 'online' : 'offline',
                                            'isActive': v ? true : false,
                                            'updatedAt': FieldValue.serverTimestamp(),
                                          });
                                          debugPrint('Shelter ${widget.shelter.id} update to ${v ? 'ONLINE' : 'OFFLINE'} completed');
                                        } catch (e) {
                                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update shelter status. Please try again.')));
                                          // revert
                                          setState(() => _optimisticValue = previous);
                                        } finally {
                                          // clear optimistic override if it matches actual snapshot next time
                                        }
                                      }
                                    : null,
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          if (!isNarrow) actions,
                        ],
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
