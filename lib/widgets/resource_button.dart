import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class ResourceButton extends StatelessWidget {
  final String label;
  final String? svg; // inline svg string or null
  final VoidCallback? onPressed;

  const ResourceButton({super.key, required this.label, this.svg, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final leading = svg != null
        ? SvgPicture.string(
            svg!,
            width: 18,
            height: 18,
            color: Theme.of(context).colorScheme.onPrimary,
          )
        : null;

    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: leading ?? const SizedBox.shrink(),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }
}
