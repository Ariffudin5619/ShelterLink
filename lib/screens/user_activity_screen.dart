import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/activity_logger.dart';
import '../widgets/activity_tile.dart';
import '../models/activity_log.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';

class UserActivityScreen extends StatefulWidget {
  final String userId;
  final String? userName;
  const UserActivityScreen({super.key, required this.userId, this.userName});

  @override
  State<UserActivityScreen> createState() => _UserActivityScreenState();
}

class _UserActivityScreenState extends State<UserActivityScreen> {
  String _search = '';
  String _actionFilter = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.surface, elevation: 1, title: Text('${widget.userName ?? 'User'} Activity', style: GoogleFonts.poppins(fontWeight: FontWeight.w700))),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(children: [
          LayoutBuilder(builder: (context, constraints) {
            final isSmall = constraints.maxWidth < 520;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              SizedBox(width: isSmall ? constraints.maxWidth : constraints.maxWidth - 180, child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search logs', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), onChanged: (v) => setState(() => _search = v.trim().toLowerCase()))),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: DropdownButtonFormField<String>(value: _actionFilter, items: const [DropdownMenuItem(value: 'all', child: Text('All')), DropdownMenuItem(value: 'REPORT_SUBMITTED', child: Text('Reports')), DropdownMenuItem(value: 'REPORT_APPROVED', child: Text('Approved')), DropdownMenuItem(value: 'REPORT_REJECTED', child: Text('Rejected')), DropdownMenuItem(value: 'SHELTER_EDIT', child: Text('Shelters'))], onChanged: (v) => setState(() => _actionFilter = v ?? 'all'))),
            ]);
          }),
          const SizedBox(height: 12),
          Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: ActivityLoggerService.instance.streamForUser(widget.userId),
            builder: (context, snap) {
              if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
              if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              final docs = snap.data?.docs ?? [];
              final logs = docs.map((d) => ActivityLog.fromMap(d.id, d.data())).where((l) {
                if (_actionFilter != 'all' && l.actionType != _actionFilter) return false;
                if (_search.isEmpty) return true;
                final q = _search;
                return l.description.toLowerCase().contains(q) || (l.targetId ?? '').toLowerCase().contains(q) || (l.actionType).toLowerCase().contains(q);
              }).toList();
              if (logs.isEmpty) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: 24), Text('No activity yet', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)), const SizedBox(height: 8), Text('No recent actions for this user.', style: GoogleFonts.poppins(color: Colors.grey))]));

              // group by day using DateTime keys to avoid parse issues
              final Map<DateTime, List<ActivityLog>> groups = {};
              for (final l in logs) {
                final d = l.timestamp?.toDate() ?? DateTime.now();
                final key = DateTime(d.year, d.month, d.day);
                groups.putIfAbsent(key, () => []).add(l);
              }

              final entries = groups.entries.toList()..sort((a, b) => b.key.compareTo(a.key));

              return ListView.builder(
                itemCount: entries.length,
                itemBuilder: (c, i) {
                  final day = entries[i].key;
                  final items = entries[i].value;
                  final dayLabel = _friendlyDateLabel(day);
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(dayLabel, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700))),
                    ...items.map((l) => Padding(padding: const EdgeInsets.only(bottom: 8), child: ActivityTile(log: l).animate().fadeIn(duration: 350.ms).slideX(begin: 0.03))).toList(),
                  ]);
                }
              );
            },
          ))
        ]),
      ),
    );
  }

  String _friendlyDateLabel(DateTime d) {
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${d.day}/${d.month}/${d.year}';
  }
}
