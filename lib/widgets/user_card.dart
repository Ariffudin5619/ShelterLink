import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../services/activity_logger.dart';

class UserCard extends StatelessWidget {
  final String id;
  final Map<String, dynamic> data;
  final VoidCallback? onViewLogs;

  const UserCard({super.key, required this.id, required this.data, this.onViewLogs});

  String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<bool> _confirmDelete(BuildContext context, String email) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete user'),
        content: Text('Delete $email?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    return ok ?? false;
  }

  String _timeago(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 1) return '${diff.inDays}d ago';
    if (diff.inHours >= 1) return '${diff.inHours}h ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
    return 'just now';
  }

  @override
  Widget build(BuildContext context) {
    final name = (data['fullName'] ?? data['name'] ?? '').toString();
    final email = (data['email'] ?? '').toString();
    final role = (data['role'] ?? 'public').toString();
    final lastActive = data['lastActive'] is Timestamp ? (data['lastActive'] as Timestamp).toDate() : null;

    final card = Container(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withOpacity(0.04)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 12, offset: const Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // avatar
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(gradient: AppGradients.avatar, borderRadius: BorderRadius.circular(14)),
                  child: Center(child: Text(_initials(name), style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w800))),
                ),
                const SizedBox(width: 12),

                // main info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name.isNotEmpty ? name : email, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Icon(Icons.message, size: 14, color: Colors.grey),
                        const SizedBox(width: 6),
                        Expanded(child: Text(email, style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey.shade700), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), decoration: BoxDecoration(color: AppColors.accentBlue.withOpacity(0.08), borderRadius: BorderRadius.circular(12)), child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(role.toUpperCase(), style: GoogleFonts.poppins(color: AppColors.accentBlue, fontWeight: FontWeight.w700, fontSize: 12)))),
                        ),
                        if (lastActive != null) Text('Last active ${_timeago(lastActive)}', style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade600), maxLines: 1, overflow: TextOverflow.ellipsis),
                        if (data['isSuspended'] == true) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.shade200)), child: Text('SUSPENDED', style: GoogleFonts.poppins(color: Colors.red.shade700, fontWeight: FontWeight.w700, fontSize: 12))),
                      ]),
                    ],
                  ),
                ),

                // actions
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.end,
                    children: [
                      IconButton(
                        onPressed: () async {
                          final currentlySuspended = data['isSuspended'] ?? false;
                          if (!currentlySuspended) {
                            // Ask for suspension reason
                            final reason = await showDialog<String?>(context: context, builder: (c) => AlertDialog(title: const Text('Suspend user'), content: TextField(decoration: const InputDecoration(hintText: 'Reason for suspension'), autofocus: true, maxLines: 3, onSubmitted: (v) => Navigator.pop(c, v)), actions: [TextButton(onPressed: () => Navigator.pop(c, null), child: const Text('Cancel')), ElevatedButton(onPressed: () => Navigator.pop(c, 'Violation of policy'), child: const Text('Suspend'))]));
                            // If dialog cancelled, don't proceed
                            if (reason == null) return;
                            final adminUid = FirebaseAuth.instance.currentUser?.uid;
                            await FirebaseFirestore.instance.collection('users').doc(id).update({
                              'isSuspended': true,
                              'accountStatus': 'suspended',
                              'suspendedAt': FieldValue.serverTimestamp(),
                              'suspendedBy': adminUid,
                              'suspensionReason': reason,
                            });
                            await ActivityLoggerService.instance.logAction(actionType: 'USER_SUSPENDED', description: 'Suspended user $name: $reason', userId: id, userName: name, userRole: role, targetId: id, targetType: 'user', metadata: {'reason': reason, 'previousStatus': 'active', 'newStatus': 'suspended'});
                          } else {
                            // Unsuspend
                            await FirebaseFirestore.instance.collection('users').doc(id).update({
                              'isSuspended': false,
                              'accountStatus': 'active',
                              'suspendedAt': null,
                              'suspendedBy': null,
                              'suspensionReason': null,
                            });
                            await ActivityLoggerService.instance.logAction(actionType: 'USER_UNSUSPENDED', description: 'Unsuspended user $name', userId: id, userName: name, userRole: role, targetId: id, targetType: 'user', metadata: {'previousStatus': 'suspended', 'newStatus': 'active'});
                          }
                        },
                        icon: Icon((data['isSuspended'] ?? false) ? Icons.lock : Icons.lock_open, color: Colors.orange.shade700),
                      ),
                      IconButton(
                        onPressed: () async {
                          final ok = await _confirmDelete(context, email);
                          if (ok) {
                            await ActivityLoggerService.instance.logAction(actionType: 'ACCOUNT_DELETED', description: 'Deleted user', userId: id, userName: name, userRole: role, targetId: id, targetType: 'user');
                            await FirebaseFirestore.instance.collection('users').doc(id).delete();
                          }
                        },
                        icon: Icon(Icons.delete_outline, color: AppColors.danger),
                      ),
                      IconButton(onPressed: onViewLogs, icon: const Icon(Icons.timeline, color: Colors.black87)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // apply entrance animation
    return GestureDetector(
      onTap: onViewLogs,
      child: card.animate().fadeIn(duration: 400.ms).slideY(begin: 0.03, duration: 500.ms),
    );
  }
}
