import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/activity_log.dart';

class ActivityTile extends StatelessWidget {
  final ActivityLog log;
  const ActivityTile({super.key, required this.log});

  Color _colorForType(String t) {
    final s = t.toLowerCase();
    if (s.contains('report')) return Colors.redAccent;
    if (s.contains('shelter')) return Colors.blueAccent;
    if (s.contains('login') || s.contains('logout')) return Colors.green;
    if (s.contains('role') || s.contains('moderation')) return Colors.orange;
    return Colors.grey;
  }

  IconData _iconForType(String t) {
    final s = t.toLowerCase();
    if (s.contains('submitted')) return Icons.send;
    if (s.contains('approved')) return Icons.check_circle;
    if (s.contains('rejected')) return Icons.cancel;
    if (s.contains('shelter')) return Icons.home_work;
    if (s.contains('login')) return Icons.login;
    if (s.contains('logout')) return Icons.logout;
    if (s.contains('role')) return Icons.admin_panel_settings;
    return Icons.info;
  }

  @override
  Widget build(BuildContext context) {
    final color = _colorForType(log.actionType);
    final icon = _iconForType(log.actionType);
    final time = log.timestamp != null ? (log.timestamp!.toDate()) : null;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: color.withOpacity(0.12), child: Icon(icon, color: color)),
        title: Text(log.description, style: GoogleFonts.poppins(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 4),
          Text('${log.actionType} • ${log.targetType ?? '-'} ${log.targetId ?? ''}', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[700]), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (time != null) Text('${time.toLocal().toString()}', style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey[600]), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
        isThreeLine: true,
      ),
    );
  }
}
