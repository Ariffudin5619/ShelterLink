import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// SensorDetailsCard: shows numeric sensor details and status badge
class SensorDetailsCard extends StatelessWidget {
  final String deviceId;
  const SensorDetailsCard({super.key, this.deviceId = 'kedah_01'});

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
          return _buildCard(context, null, null, connection: false);
        }
        if (!snap.hasData || snap.data!.docs.isEmpty) {
          return _buildCard(context, null, null, connection: false);
        }
        final data = snap.data!.docs.first.data();
        final rawDist = data['distance'];
        final Timestamp? ts = data['timestamp'] is Timestamp ? data['timestamp'] as Timestamp : null;
        double? distance;
        if (rawDist is num) distance = rawDist.toDouble(); else if (rawDist is String) distance = double.tryParse(rawDist);

        return _buildCard(context, distance, ts?.toDate(), connection: true);
      },
    );
  }

  Widget _buildCard(BuildContext context, double? distance, DateTime? updatedAt, {required bool connection}) {
    final status = _statusFromDistance(distance);
    final statusColor = (status == 'SAFE') ? Colors.green : (status == 'WARNING' ? Colors.orange : Colors.red);
    final updatedText = updatedAt == null ? 'No data' : _formatTimeAgo(updatedAt);
    final distanceText = distance == null ? '--' : '${distance.toStringAsFixed(1)} cm';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 4))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Label
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Distance', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600])),
          ),
          const SizedBox(height: 8),
          // Big metric
          Text(distanceText, style: GoogleFonts.poppins(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          // Updated timestamp
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Updated: $updatedText', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600])),
          ),
          const SizedBox(height: 12),
          // Status badge centered
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(status, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w800, color: statusColor)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _statusFromDistance(double? d) {
    if (d == null) return 'UNKNOWN';
    if (d > 20.0) return 'SAFE';
    if (d >= 10.0) return 'WARNING';
    return 'DANGER';
  }

  String _formatTimeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return '${d.inSeconds}s ago';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
