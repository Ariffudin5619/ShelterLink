import 'package:flutter/material.dart';
import '../models/need.dart';

class NeedChip extends StatelessWidget {
  final Need need;
  final VoidCallback? onToggleFulfilled;
  final VoidCallback? onDelete;

  const NeedChip({super.key, required this.need, this.onToggleFulfilled, this.onDelete});

  Color _colorForNeed() {
    if (need.fulfilled) return Colors.green.shade600;
    if (need.urgent) return Colors.red.shade600;
    return Colors.orange.shade600;
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForNeed();
    return Chip(
      backgroundColor: color.withOpacity(0.12),
      avatar: CircleAvatar(
        backgroundColor: color,
        child: Icon(
          need.fulfilled ? Icons.check : (need.urgent ? Icons.warning_amber_rounded : Icons.volunteer_activism),
          size: 18,
          color: Colors.white,
        ),
      ),
      label: Text('${need.item} ×${need.quantity}', style: TextStyle(color: color.darken(0.2))),
      onDeleted: onDelete,
      deleteIcon: const Icon(Icons.close),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

extension _ColorDarken on Color {
  Color darken([double amount = .1]) {
    final hsl = HSLColor.fromColor(this);
    final hslDark = hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0));
    return hslDark.toColor();
  }
}
