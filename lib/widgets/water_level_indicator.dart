import 'package:flutter/material.dart';

class WaterLevelIndicator extends StatelessWidget {
  final double distance;
  final double maxHeight;

  const WaterLevelIndicator({
    Key? key,
    required this.distance,
    required this.maxHeight,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Interpret `distance` such that larger distance == safer (100%).
    // percentage = distance / maxHeight, clamped between 0.0 and 1.0.
    double percentage = maxHeight <= 0 ? 0.0 : (distance / maxHeight);
    percentage = percentage.clamp(0.0, 1.0);
    final int pct = (percentage * 100).round();

    // Status logic
    final Color statusColor;
    final String label;
    final IconData statusIcon;

    if (percentage > 0.7) {
      statusColor = Colors.blue;
      label = 'Safe';
      statusIcon = Icons.water_drop;
    } else if (percentage >= 0.3) {
      statusColor = Colors.orange;
      label = 'Warning';
      statusIcon = Icons.warning;
    } else {
      statusColor = Colors.red;
      label = 'Danger';
      statusIcon = Icons.error;
    }

    return SizedBox(
      width: 92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 64,
                height: 64,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: percentage),
                  duration: const Duration(milliseconds: 600),
                  builder: (context, value, child) => CircularProgressIndicator(
                    value: value,
                    strokeWidth: 8,
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                    backgroundColor: Colors.grey.shade200,
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$pct%',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Icon(statusIcon, size: 14, color: statusColor),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: statusColor,
            ),
          ),
        ],
      ),
    );
  }
}
