import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/resource_service.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../models/resource_model.dart';
import '../services/role_service.dart';

class ShelterResourcesPage extends StatefulWidget {
  final String shelterId;
  final String shelterName;
  const ShelterResourcesPage({
    super.key,
    required this.shelterId,
    required this.shelterName,
  });

  @override
  State<ShelterResourcesPage> createState() => _ShelterResourcesPageState();
}

class _ShelterResourcesPageState extends State<ShelterResourcesPage> {
  final ResourceService _svc = ResourceService();

  void _showAddEdit([ResourceModel? r]) {
    final categoryCtrl = ValueNotifier<String>(r?.category ?? 'Food');
    final nameCtrl = TextEditingController(text: r?.name ?? '');
    final qtyCtrl = TextEditingController(text: r?.quantity.toString() ?? '0');
    final unitCtrl = TextEditingController(text: r?.unit ?? '');
    showModalBottomSheet<void>(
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
                decoration: const InputDecoration(labelText: 'Resource Name'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: qtyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Quantity'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: unitCtrl,
                      decoration: const InputDecoration(labelText: 'Unit'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<String>(
                valueListenable: categoryCtrl,
                builder: (context, val, child) {
                  return DropdownButtonFormField<String>(
                    value: val,
                    items: const [
                      DropdownMenuItem(value: 'Food', child: Text('Food')),
                      DropdownMenuItem(value: 'Water', child: Text('Water')),
                      DropdownMenuItem(
                        value: 'Medical',
                        child: Text('Medical'),
                      ),
                      DropdownMenuItem(value: 'Others', child: Text('Others')),
                    ],
                    onChanged: (v) {
                      if (v != null) categoryCtrl.value = v;
                    },
                    decoration: const InputDecoration(labelText: 'Category'),
                  );
                },
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final qty = int.tryParse(qtyCtrl.text) ?? 0;
                  final category = categoryCtrl.value.trim();
                  if (name.isEmpty) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Resource Name cannot be empty');
                    return;
                  }
                  if (qty <= 0) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Quantity must be greater than 0');
                    return;
                  }
                  if (category.isEmpty) {
                    if (context.mounted) AppSnackbar.showWarning(context, 'Category is required');
                    return;
                  }
                  final data = {
                    'category': category,
                    'name': name,
                    'quantity': qty,
                    'unit': unitCtrl.text,
                  };
                  try {
                    if (r == null)
                      await _svc.addResource(widget.shelterId, data);
                    else
                      await _svc.updateResource(widget.shelterId, r.id, data);
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
                  }
                },
                child: Text(r == null ? 'Add' : 'Save'),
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
              appBar: AppBar(title: Text('Resources — ${widget.shelterName}')),
              body: StreamBuilder<List<ResourceModel>>(
                stream: _svc.streamResources(widget.shelterId),
                builder: (context, snap) {
                  if (snap.hasError)
                    return Center(child: Text('Error: ${snap.error}'));
                  if (!snap.hasData)
                    return const Center(child: CircularProgressIndicator());
                  final items = snap.data!;
                  if (items.isEmpty)
                    return const Center(child: Text('No resources yet'));
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final it = items[idx];
                      Color badgeColor = Colors.grey;
                      switch (it.category.toLowerCase()) {
                        case 'food':
                          badgeColor = Colors.orange;
                          break;
                        case 'water':
                          badgeColor = Colors.blue;
                          break;
                        case 'medical':
                          badgeColor = Colors.red;
                          break;
                        default:
                          badgeColor = Colors.grey;
                          break;
                      }
                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          title: Row(
                            children: [
                              Text(
                                it.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Chip(
                                backgroundColor: badgeColor,
                                label: Text(
                                  it.category,
                                  style: const TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${it.quantity} ${it.unit}\nUpdated ${it.updatedAt.toDate().toLocal()}',
                          ),
                          isThreeLine: true,
                          trailing: isManager
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit),
                                      onPressed: () => _showAddEdit(it),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete),
                                      onPressed: () async {
                                        final confirm = await showDialog<bool>(
                                          context: context,
                                          builder: (c) => AlertDialog(
                                            title: const Text(
                                              'Delete Resource',
                                            ),
                                            content: const Text(
                                              'Are you sure you want to delete this resource?',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(c, false),
                                                child: const Text('Cancel'),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: Colors.red,
                                                ),
                                                onPressed: () =>
                                                    Navigator.pop(c, true),
                                                child: const Text('Delete'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirm == true)
                                          await _svc.deleteResource(
                                            widget.shelterId,
                                            it.id,
                                          );
                                      },
                                    ),
                                  ],
                                )
                              : null,
                        ),
                      );
                    },
                  );
                },
              ),
              floatingActionButton: isManager
                  ? FloatingActionButton(
                      onPressed: () => _showAddEdit(),
                      child: const Icon(Icons.add),
                    )
                  : null,
            );
          },
        );
      },
    );
  }
}
