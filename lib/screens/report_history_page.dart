import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'report_detail_screen.dart';

class ReportHistoryPage extends StatelessWidget {
  const ReportHistoryPage({super.key});

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'in_progress':
      case 'in progress':
        return Colors.blue;
      case 'resolved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _formatTimestamp(Timestamp? t) {
    if (t == null) return '';
    final d = t.toDate().toLocal();
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hh = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ampm = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year} ${hh.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $ampm';
  }

  Widget _buildTimeline(String status) {
    final lower = status.toLowerCase();
    final stages = ['Submitted', 'Verified', 'Completed'];
    int active = 0;
    if (lower == 'verified') active = 1;
    if (lower == 'completed') active = 2;
    if (lower == 'incomplete')
      active = 2; // show as final but styled differently
    if (lower == 'rejected') active = 2;

    return Row(
      children: List.generate(stages.length * 2 - 1, (i) {
        if (i.isEven) {
          final idx = i ~/ 2;
          final done = idx <= active;
          Color dotColor;
          if (!done)
            dotColor = Colors.grey.shade300;
          else if (stages[idx] == 'Submitted')
            dotColor = const Color(0xFFFFA726);
          else if (stages[idx] == 'Verified')
            dotColor = const Color(0xFF2196F3);
          else
            dotColor = const Color(0xFF2E7D32);
          return Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                stages[idx],
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: done ? Colors.black87 : Colors.black45,
                ),
              ),
            ],
          );
        } else {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Icon(
              Icons.arrow_forward_ios,
              size: 10,
              color: Colors.black26,
            ),
          );
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null)
      return Scaffold(body: Center(child: Text('Not signed in')));
    final uid = user.uid;

    final stream = FirebaseFirestore.instance
        .collection('reports')
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      appBar: AppBar(title: const Text('Report History')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (c, snap) {
          if (snap.hasError)
            return Center(child: Text('Failed to load reports: ${snap.error}'));
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty)
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 64,
                    color: Colors.grey[400],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No reports submitted yet',
                    style: GoogleFonts.poppins(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You have not submitted any distress reports.',
                    style: GoogleFonts.poppins(color: Colors.grey[700]),
                  ),
                ],
              ),
            );

          return RefreshIndicator(
            onRefresh: () async {},
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (context, i) {
                final d = docs[i].data();
                final id = docs[i].id;
                final type =
                    (d['type'] ??
                            d['category'] ??
                            d['title'] ??
                            'Distress Report')
                        .toString();
                final status = (d['status'] ?? 'pending').toString();
                final location = (d['address'] ?? d['locationName'] ?? '')
                    .toString();
                final desc = (d['details'] ?? d['description'] ?? '')
                    .toString();
                final created = d['createdAt'] is Timestamp
                    ? (d['createdAt'] as Timestamp)
                    : null;

                // map status to our colour set
                Color stripColor;
                switch (status.toLowerCase()) {
                  case 'pending':
                    stripColor = const Color(0xFFFFA726); // orange
                    break;
                  case 'verified':
                    stripColor = const Color(0xFF2196F3); // blue
                    break;
                  case 'completed':
                    stripColor = const Color(0xFF2E7D32); // green
                    break;
                  case 'incomplete':
                    stripColor = const Color(0xFFFFB300); // amber
                    break;
                  case 'rejected':
                    stripColor = const Color(0xFFD32F2F); // red
                    break;
                  default:
                    stripColor = Colors.grey;
                }

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () async {
                      // fetch full doc and navigate to detail (unchanged logic)
                      final docRef = await FirebaseFirestore.instance
                          .collection('reports')
                          .doc(id)
                          .get();
                      if (!docRef.exists) {
                        if (context.mounted) AppSnackbar.showError(context, 'Report not found');
                        return;
                      }
                      final map = docRef.data() ?? {};
                      map['id'] = docRef.id;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReportDetailScreen(),
                          settings: RouteSettings(arguments: map),
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Colored strip
                          Container(
                            width: 8,
                            height: 160,
                            decoration: BoxDecoration(
                              color: stripColor,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(20),
                                bottomLeft: Radius.circular(20),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Header row: title + status badge
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          type,
                                          style: GoogleFonts.poppins(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Container(
                                        width: 110,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 8,
                                          horizontal: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: stripColor,
                                          borderRadius: BorderRadius.circular(
                                            30,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          status.toUpperCase(),
                                          style: GoogleFonts.poppins(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Location
                                  if (location.isNotEmpty)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(
                                            top: 2.0,
                                            right: 8,
                                          ),
                                          child: Icon(
                                            Icons.location_on,
                                            size: 18,
                                            color: Colors.black54,
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            location,
                                            style: GoogleFonts.poppins(
                                              color: Colors.grey[800],
                                            ),
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  const SizedBox(height: 12),

                                  // Date
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.calendar_today,
                                        size: 16,
                                        color: Colors.black45,
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Submitted',
                                            style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              color: Colors.black87,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _formatTimestamp(created),
                                            style: GoogleFonts.poppins(
                                              fontSize: 12,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Description
                                  if (desc.isNotEmpty) ...[
                                    Text(
                                      'Description',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        desc,
                                        style: GoogleFonts.poppins(),
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],

                                  // Simple timeline (Submitted -> Verified -> Completed)
                                  _buildTimeline(status),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
