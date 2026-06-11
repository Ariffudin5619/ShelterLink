import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../models/need_model.dart';
import '../services/role_service.dart';
import '../services/needs_service.dart';

class ShelterNeedsPage extends StatefulWidget {
  final String shelterId;
  final String shelterName;
  const ShelterNeedsPage({
    super.key,
    required this.shelterId,
    required this.shelterName,
  });

  @override
  State<ShelterNeedsPage> createState() => _ShelterNeedsPageState();
}

class _ShelterNeedsPageState extends State<ShelterNeedsPage> {
  final _db = FirebaseFirestore.instance;
  final NeedsService _ns = NeedsService();

  Stream<List<NeedModel>> _streamNeeds() =>
      _ns.streamNeedsForShelter(widget.shelterId);

  void _openEdit([NeedModel? n]) {
    final nameCtrl = TextEditingController(text: n?.itemName ?? '');
    final neededCtrl = TextEditingController(
      text: n?.quantityNeeded.toString() ?? '0',
    );
    final receivedCtrl = TextEditingController(
      text: n?.quantityReceived.toString() ?? '0',
    );
    final unitCtrl = TextEditingController(text: n?.unit ?? 'pcs');
    String category = n?.category ?? 'Food';
    String priority = n?.priorityLevel ?? 'Medium';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Item Name'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: neededCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Needed Quantity',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: receivedCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Received Quantity',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(
                  labelText: 'Unit (e.g. packs, kg, bottles)',
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField(
                value: category,
                items: const [
                  DropdownMenuItem(value: 'Food', child: Text('Food')),
                  DropdownMenuItem(value: 'Water', child: Text('Water')),
                  DropdownMenuItem(value: 'Medical', child: Text('Medical')),
                  DropdownMenuItem(value: 'Others', child: Text('Others')),
                ],
                onChanged: (v) => category = v as String,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField(
                value: priority,
                items: const [
                  DropdownMenuItem(value: 'High', child: Text('High')),
                  DropdownMenuItem(value: 'Medium', child: Text('Medium')),
                  DropdownMenuItem(value: 'Low', child: Text('Low')),
                ],
                onChanged: (v) => priority = v as String,
                decoration: const InputDecoration(labelText: 'Priority'),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  final itemName = nameCtrl.text.trim();
                  final needed = int.tryParse(neededCtrl.text) ?? 0;
                  final received = int.tryParse(receivedCtrl.text) ?? 0;
                  final unit = unitCtrl.text.trim();
                  if (itemName.isEmpty) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Item Name cannot be empty');
                    return;
                  }
                  if (needed <= 0) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Needed quantity must be greater than 0');
                    return;
                  }
                  if (category.isEmpty) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Category is required');
                    return;
                  }
                  try {
                    if (n == null) {
                      await _ns.addNeed(
                        widget.shelterId,
                        itemName: itemName,
                        category: category,
                        neededQuantity: needed,
                        receivedQuantity: received,
                        unit: unit,
                        priority: priority,
                      );
                    } else {
                      await _ns.updateNeed(widget.shelterId, n.id, {
                        'itemName': itemName,
                        'category': category,
                        'quantityNeeded': needed,
                        'quantityReceived': received,
                        'unit': unit,
                        'priorityLevel': priority,
                      });
                    }
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
                  }
                },
                child: Text(n == null ? 'Create Request' : 'Save'),
              ),
            ],
          ),
        );
      },
    );
  }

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
        final canManage = doc != null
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
          future: canManage,
          builder: (c2, canSnap) {
            final isManager = canSnap.data == true;
            return Scaffold(
              appBar: AppBar(title: Text('Needs — ${widget.shelterName}')),
              body: StreamBuilder<List<NeedModel>>(
                stream: _streamNeeds(),
                builder: (context, snap) {
                  if (snap.hasError)
                    return Center(child: Text('Error: ${snap.error}'));
                  if (!snap.hasData)
                    return const Center(child: CircularProgressIndicator());
                  final items = snap.data!;
                  if (items.isEmpty)
                    return const Center(
                      child: Text('No donation requests yet'),
                    );

                  // Consider a request active unless explicitly completed/fulfilled/archived
                  final active = items.where((e) {
                    final s = e.status.toLowerCase();
                    return !(s == 'fulfilled' ||
                        s == 'completed' ||
                        s == 'archived' ||
                        s == 'deleted');
                  }).toList();
                  final completed = items.where((e) {
                    final s = e.status.toLowerCase();
                    return (s == 'fulfilled' || s == 'completed');
                  }).toList();

                  return ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Text(
                        'Donation Requests (${active.length + completed.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (active.isEmpty)
                        const Center(
                          child: Text('No active donation requests available'),
                        ),
                      if (active.isNotEmpty) ...[
                        const Text(
                          'Active Requests',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...active
                            .map(
                              (it) => Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 2,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(12),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          it.itemName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _priorityBadge(it.priorityLevel),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${it.quantityReceived}/${it.quantityNeeded} ${it.unit}',
                                      ),
                                      const SizedBox(height: 8),
                                      LinearProgressIndicator(
                                        value: it.percentFulfilled(),
                                        color: _priorityColor(it.priorityLevel),
                                        backgroundColor: Colors.grey.shade200,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Category: ${it.category}',
                                        style: TextStyle(
                                          color: Colors.grey[700],
                                        ),
                                      ),
                                      if (it.description.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          it.description,
                                          style: const TextStyle(
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  trailing: isManager
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              icon: const Icon(Icons.edit),
                                              onPressed: () => _openEdit(it),
                                            ),
                                            IconButton(
                                              icon: const Icon(Icons.delete),
                                              onPressed: () async {
                                                final confirm = await showDialog<bool>(
                                                  context: context,
                                                  builder: (c) => AlertDialog(
                                                    title: const Text(
                                                      'Delete Request',
                                                    ),
                                                    content: const Text(
                                                      'Are you sure you want to delete this donation request?',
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
                                                        style:
                                                            ElevatedButton.styleFrom(
                                                              backgroundColor:
                                                                  Colors.red,
                                                            ),
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                              c,
                                                              true,
                                                            ),
                                                        child: const Text(
                                                          'Delete',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                                if (confirm == true)
                                                  await _ns.deleteNeed(
                                                    widget.shelterId,
                                                    it.id,
                                                  );
                                              },
                                            ),
                                          ],
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            )
                            .toList(),
                        const SizedBox(height: 16),
                      ],

                      if (completed.isNotEmpty) ...[
                        const Text(
                          'Completed Requests',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...completed
                            .map(
                              (it) => Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 1,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(12),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          it.itemName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Chip(
                                        backgroundColor: Colors.green,
                                        label: const Text(
                                          'Fulfilled',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    '${it.quantityReceived}/${it.quantityNeeded} ${it.unit} • Completed: ${it.lastUpdated.toDate().toLocal()}',
                                  ),
                                  trailing: isManager
                                      ? IconButton(
                                          icon: const Icon(Icons.delete),
                                          onPressed: () async {
                                            final confirm = await showDialog<bool>(
                                              context: context,
                                              builder: (c) => AlertDialog(
                                                title: const Text(
                                                  'Delete Request',
                                                ),
                                                content: const Text(
                                                  'Are you sure you want to delete this donation request?',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(c, false),
                                                    child: const Text('Cancel'),
                                                  ),
                                                  ElevatedButton(
                                                    style:
                                                        ElevatedButton.styleFrom(
                                                          backgroundColor:
                                                              Colors.red,
                                                        ),
                                                    onPressed: () =>
                                                        Navigator.pop(c, true),
                                                    child: const Text('Delete'),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (confirm == true)
                                              await _ns.deleteNeed(
                                                widget.shelterId,
                                                it.id,
                                              );
                                          },
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            )
                            .toList(),
                      ],
                    ],
                  );
                },
              ),
              floatingActionButton: isManager
                  ? FloatingActionButton(
                      onPressed: () => _openEdit(),
                      child: const Icon(Icons.add),
                    )
                  : null,
            );
          },
        );
      },
    );
  }

  Color _priorityColor(String p) {
    switch (p.toLowerCase()) {
      case 'high':
        return Colors.red;
      case 'medium':
        return Colors.orange;
      case 'low':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Widget _priorityBadge(String p) {
    final c = _priorityColor(p);
    return Chip(
      backgroundColor: c,
      label: Text(
        p,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
