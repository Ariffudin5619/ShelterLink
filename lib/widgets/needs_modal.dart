import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/needs_service.dart';
import '../models/need_model.dart';
import 'need_chip.dart';

class NeedsModal extends StatefulWidget {
  final String shelterId;
  final String shelterName;

  const NeedsModal({
    super.key,
    required this.shelterId,
    required this.shelterName,
  });

  @override
  State<NeedsModal> createState() => _NeedsModalState();
}

class _NeedsModalState extends State<NeedsModal> {
  final NeedsService _svc = NeedsService();
  final _itemCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  bool _urgent = true;
  bool _adding = false;

  @override
  void dispose() {
    _itemCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _addNeed() async {
    final item = _itemCtrl.text.trim();
    final qty = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    if (item.isEmpty) return;
    setState(() => _adding = true);
    try {
      // use NeedsService signature: itemName, category, neededQuantity, receivedQuantity (default 0), unit, priority
      await _svc.addNeed(
        widget.shelterId,
        itemName: item,
        category: 'Others',
        neededQuantity: qty,
        receivedQuantity: 0,
        unit: 'pcs',
        priority: 'Medium',
      );
      _itemCtrl.clear();
      _qtyCtrl.text = '1';
      setState(() => _urgent = true);
    } catch (e) {
      AppSnackbar.showError(context, 'Add failed: $e');
    } finally {
      setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.74,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, controller) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 12),
          ],
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Shelter Needs — ${widget.shelterName}',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Add form
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _itemCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Item',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: _qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Qty',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  children: [
                    const Text('Urgent', style: TextStyle(fontSize: 12)),
                    Switch(
                      value: _urgent,
                      onChanged: (v) => setState(() => _urgent = v),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: _adding ? null : _addNeed,
                  icon: _adding
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.add),
                  label: const Text('Add Need'),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: () {
                    _itemCtrl.clear();
                    _qtyCtrl.text = '1';
                    setState(() => _urgent = true);
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            // Needs list
            Expanded(
              child: StreamBuilder<List<NeedModel>>(
                stream: _svc.streamNeedsForShelter(widget.shelterId),
                builder: (context, snap) {
                  if (snap.hasError)
                    return Center(child: Text('Error: ${snap.error}'));
                  if (!snap.hasData)
                    return const Center(child: CircularProgressIndicator());
                  final needs = snap.data!;
                  if (needs.isEmpty)
                    return const Center(child: Text('No needs posted'));
                  return ListView.separated(
                    controller: controller,
                    itemCount: needs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (c, i) {
                      final n = needs[i];
                      final isFulfilled =
                          (n.status.toLowerCase() == 'fulfilled');
                      final priority = n.priorityLevel.toLowerCase();
                      final avatarColor = isFulfilled
                          ? Colors.green
                          : (priority == 'high' ? Colors.red : Colors.orange);
                      final avatarIcon = isFulfilled
                          ? Icons.check
                          : (priority == 'high'
                                ? Icons.warning_amber_rounded
                                : Icons.volunteer_activism);
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        tileColor: isFulfilled
                            ? Colors.green.withOpacity(0.06)
                            : Colors.white,
                        leading: CircleAvatar(
                          backgroundColor: avatarColor,
                          child: Icon(avatarIcon, color: Colors.white),
                        ),
                        title: Text(
                          n.itemName,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Qty: ${n.quantityReceived}/${n.quantityNeeded} • ${n.lastUpdated.toDate().toLocal()}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                isFulfilled ? Icons.undo : Icons.check,
                                color: isFulfilled
                                    ? Colors.orange
                                    : Colors.green,
                              ),
                              onPressed: () async {
                                try {
                                  final newReceived = isFulfilled
                                      ? 0
                                      : n.quantityNeeded;
                                  await _svc.updateNeed(
                                    widget.shelterId,
                                    n.id,
                                    {'quantityReceived': newReceived},
                                  );
                                } catch (e) {
                                  AppSnackbar.showError(context, 'Update failed: $e');
                                }
                              },
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: Colors.redAccent,
                              ),
                              onPressed: () async {
                                try {
                                  await _svc.deleteNeed(widget.shelterId, n.id);
                                } catch (e) {
                                  AppSnackbar.showError(context, 'Delete failed: $e');
                                }
                              },
                            ),
                          ],
                        ),
                      ).animate().fadeIn(duration: 250.ms);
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
