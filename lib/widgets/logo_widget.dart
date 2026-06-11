import 'package:flutter/material.dart';

class LogoWidget extends StatelessWidget {
  final double height;
  final bool square;
  const LogoWidget({super.key, this.height = 36, this.square = false});

  @override
  Widget build(BuildContext context) {
    final asset = square ? 'assets/images/logot.png' : 'assets/images/logot.png';
    return Image.asset(
      asset,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (c, e, s) => SizedBox(height: height, width: height, child: Center(child: Icon(Icons.shield, color: Colors.grey.shade300))),
    );
  }
}
