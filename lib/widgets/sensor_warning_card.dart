import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

// SensorWarningCard
// Reads latest document from /devices/kedah_01/distance_logs and displays a dynamic
// warning card with color, icon, message and timestamp based on distance.
class SensorWarningCard extends StatelessWidget {
  final String deviceId;
  const SensorWarningCard({super.key, this.deviceId = 'kedah_01'});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('devices')
          .doc(deviceId)
          .collection('distance_logs')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          // show fallback static card on error
          return _fallbackCard(context, Colors.grey.shade400, Icons.error_outline, 'Sensor data unavailable');
        }

        if (!snap.hasData || snap.data!.docs.isEmpty) {
          return _fallbackCard(context, Colors.orange.shade200, Icons.info_outline, 'No recent sensor readings');
        }

        final doc = snap.data!.docs.first.data();
        final rawDist = doc['distance'];
        final Timestamp? ts = doc['timestamp'] is Timestamp ? doc['timestamp'] as Timestamp : null;
        double? distance;
        if (rawDist is num) distance = rawDist.toDouble(); else if (rawDist is String) distance = double.tryParse(rawDist);

        if (distance == null) return _fallbackCard(context, Colors.grey.shade400, Icons.error_outline, 'Invalid sensor reading');

        // Determine state
        final isSafe = distance > 20.0;
        final isWarning = distance <= 20.0 && distance >= 10.0;
        final isDanger = distance < 10.0;

        Color bgColor;
        Color iconColor;
        IconData icon;
        String message;

        if (isDanger) {
          bgColor = Colors.red.shade600;
          iconColor = Colors.red.shade50;
          icon = Icons.dangerous;
          message = 'Flood danger detected. Evacuate immediately if necessary.';
        } else if (isWarning) {
          bgColor = Colors.orange.shade600;
          iconColor = Colors.orange.shade50;
          icon = Icons.warning_amber_rounded;
          message = 'Water levels are rising. Stay alert.';
        } else {
          bgColor = Colors.green.shade600;
          iconColor = Colors.green.shade50;
          icon = Icons.check_circle;
          message = 'Water levels are currently safe.';
        }

        final timeText = _formatTimeAgo(ts?.toDate());

        return Container(
          width: 300,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [bgColor.withOpacity(0.95), bgColor.withOpacity(0.85)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 6))],
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: iconColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Icon(icon, color: bgColor.withOpacity(0.98), size: 30),
                ),
              ).animate().fadeIn(duration: 260.ms),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(message, style: GoogleFonts.poppins(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600), maxLines: 3, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 8),
                    Row(children: [
                      Icon(Icons.speed, color: Colors.white70, size: 14),
                      const SizedBox(width: 6),
                      Text(distance.toStringAsFixed(1) + ' cm', style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12)),
                      const SizedBox(width: 12),
                      if (timeText.isNotEmpty) ...[
                        Icon(Icons.access_time, color: Colors.white70, size: 14),
                        const SizedBox(width: 6),
                        Text(timeText, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12)),
                      ]
                    ])
                  ],
                ),
              )
            ],
          ),
        );
      },
    );
  }

  Widget _fallbackCard(BuildContext context, Color color, IconData icon, String text) {
    return Container(
      width: 300,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w500), maxLines: 3, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  String _formatTimeAgo(DateTime? t) {
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return '${d.inSeconds}s ago';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
