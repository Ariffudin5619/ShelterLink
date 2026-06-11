import 'package:flutter/material.dart';
class ShimmerUserCard extends StatelessWidget {
  const ShimmerUserCard({super.key});
  @override
  Widget build(BuildContext context) {
    // Lightweight placeholder if `shimmer` package isn't available.
    return Container(
      height: 88,
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: [Colors.grey.shade300, Colors.grey.shade200, Colors.grey.shade300], begin: Alignment.centerLeft, end: Alignment.centerRight),
      ),
    );
  }
}
