import 'package:flutter/material.dart';

// Flexible NeedCard that supports legacy carousel usage and the new detailed card layout.
class NeedCard extends StatelessWidget {
  // Legacy fields (used by NeedsCarousel)
  final String? item;
  final String? shelterName;
  final String? shelterId;
  final String? quantity; // legacy single quantity string
  final bool? urgent;
  final DateTime? timestamp;

  // New canonical fields
  final String? id;
  final String? title;
  final String? category;
  final String? priority; // high, medium, low
  final int? quantityNeeded;
  final int? quantityReceived;
  final String? unit;
  final String? description;
  final VoidCallback? onTap;

  const NeedCard({
    Key? key,
    this.item,
    this.shelterName,
    this.shelterId,
    this.quantity,
    this.urgent,
    this.timestamp,
    this.id,
    this.title,
    this.category,
    this.priority,
    this.quantityNeeded,
    this.quantityReceived,
    this.unit,
    this.description,
    this.onTap,
  }) : super(key: key);

  Color _priorityColor(BuildContext context, String p) {
    switch (p.toLowerCase()) {
      case 'high':
        return Colors.red.shade600;
      case 'medium':
        return Colors.orange.shade700;
      case 'low':
      default:
        return Colors.green.shade600;
    }
  }

  IconData _categoryIcon(String c) {
    switch (c.toLowerCase()) {
      case 'food':
        return Icons.fastfood;
      case 'water':
        return Icons.water;
      case 'medical':
        return Icons.medical_services;
      default:
        return Icons.inventory_2;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Resolve field precedence: prefer canonical new fields, fallback to legacy
    final resolvedTitle = (title ?? item ?? 'Untitled Request')!;
    final resolvedCategory = (category ?? '').toString().isNotEmpty
        ? category!
        : 'Unspecified';
    final resolvedPriority =
        (priority ?? (urgent == true ? 'High' : 'Low') ?? 'Low')!;
    final resolvedNeeded =
        quantityNeeded ?? (int.tryParse(quantity ?? '') ?? 0);
    final resolvedReceived = quantityReceived ?? 0;
    final resolvedUnit = unit ?? 'pcs';
    final desc = description ?? '';

    final pColor = _priorityColor(context, resolvedPriority);
    final remaining = (resolvedNeeded - resolvedReceived).clamp(
      0,
      resolvedNeeded,
    );
    final percent = resolvedNeeded > 0
        ? (resolvedReceived / resolvedNeeded).clamp(0.0, 1.0)
        : 0.0;

    return Card(
      clipBehavior: Clip.hardEdge,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.0)),
      elevation: 2,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: InkWell(
          onTap:
              onTap ??
              () {
                if (shelterId != null && shelterId!.isNotEmpty) {
                  Navigator.pushNamed(
                    context,
                    '/shelter_detail',
                    arguments: {
                      'shelterId': shelterId,
                      'shelterName': shelterName,
                    },
                  );
                }
              },
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _categoryIcon(resolvedCategory),
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              resolvedTitle,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Chip(
                            backgroundColor: pColor,
                            label: Text(
                              resolvedPriority,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        resolvedCategory,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey[700],
                        ),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: percent,
                        color: pColor,
                        backgroundColor: Colors.grey.shade200,
                        minHeight: 8,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            'Received: $resolvedReceived $resolvedUnit',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Still Needed: $remaining $resolvedUnit',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          desc,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
