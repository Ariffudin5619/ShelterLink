import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;

  const SectionCard({
    super.key,
    this.title,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    final card = Card(
      color: color,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(title!, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
            ],
            child,
          ],
        ),
      ),
    );

    return card.animate().fadeIn(duration: 300.ms).slideY(begin: 0.03, end: 0);
  }
}
