import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../services/activity_logger.dart';

/// Modern Report Detail Screen
/// - Fully redesigned UI while preserving all backend/update logic.
/// - No status dropdown present; only action buttons update Firestore.
class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({super.key});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  String _status = 'Pending';
  bool _loadingApprove = false;
  bool _loadingReject = false;
  bool _loadingComplete = false;
  bool _loadingIncomplete = false;
  bool _isAdmin = false;
  bool _didLoadArgs = false;
  Map<String, dynamic>? _initialReportArgs;
  String _userRole = 'public';
  bool _canViewEmergencyContact = false;
  List<Map<String, dynamic>> _emergencyContacts = [];
  bool _emergencyContactFetched = false;
  bool _emergencyContactInfoUnavailable = false;

  @override
  Widget build(BuildContext context) {
    final rawArgs = ModalRoute.of(context)?.settings.arguments;
    Map<String, dynamic> report = {};
    if (rawArgs is Map<String, dynamic>)
      report = Map<String, dynamic>.from(rawArgs);

    // Normalize and provide safe defaults for UI
    // Prefer 'imageUrls' (new schema). Fall back to 'images' (legacy).
    final List<String> imgsFromDoc = (report['imageUrls'] is List)
        ? List<String>.from(report['imageUrls'] as List)
        : ((report['images'] is List)
              ? List<String>.from(report['images'] as List)
              : <String>[]);

    report = {
      'id': report['id'] ?? 'N/A',
      'title': report['title'] ?? 'Incident Report',
      'category': report['category'] ?? report['type'] ?? 'General',
      'details': report['details'] ?? '',
      'time':
          report['time'] ??
          (report['createdAt'] is Timestamp
              ? (report['createdAt'] as Timestamp).toDate().toString()
              : 'Unknown'),
      'latitude': report['latitude'],
      'longitude': report['longitude'],
      'address': report['address'] ?? '',
      'reporter': report['reporter'] ?? report['email'] ?? '',
      'images': imgsFromDoc,
      'severity': report['severity'] ?? report['priority'] ?? 'Normal',
      'status': (report['status'] is String) ? report['status'] : 'Pending',
      ...report,
    };

    // Note: `_status` is initialized once in `didChangeDependencies` so
    // that local updates (via setState after DB writes) are not overwritten
    // on each build. Do not reassign `_status` here.

    final title = report['title'] as String;
    final category = report['category'] as String;
    final severity = (report['severity'] ?? 'Normal').toString();
    final time = report['time'] as String;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      appBar: AppBar(
        title: Text(
          'Report Detail',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        elevation: 1,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top header card
              _buildTopHeader(context, title, severity, time),
              const SizedBox(height: 12),

              // Report details card
              _buildReportDetailsCard(context, report),
              const SizedBox(height: 12),
              // Emergency contact card (only visible to authorized roles)
              _buildEmergencyContactCard(context),
              const SizedBox(height: 12),

              // Images card
              _buildImagesCard(context, report),
              const SizedBox(height: 12),

              // Map card
              _buildMapCard(context, report),

              const SizedBox(height: 12),
              // Officer activity timeline
              _buildOfficerActivityCard(context, report),

              const SizedBox(height: 88), // give space for bottom actions area
            ],
          ),
        ),
      ),

      // Bottom action area — only visible to non-admin users
      bottomNavigationBar: _isAdmin
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [_buildOfficerActions()],
                ),
              ),
            ),
    );
  }

  @override
  void initState() {
    super.initState();
    _checkAdminRole();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Initialize local status once from route args so it isn't overwritten on rebuild
    if (!_didLoadArgs) {
      final rawArgs = ModalRoute.of(context)?.settings.arguments;
      if (rawArgs is Map<String, dynamic>) {
        _initialReportArgs = Map<String, dynamic>.from(rawArgs);
        final statusFromArgs =
            (_initialReportArgs?['status'] ?? _initialReportArgs?['status'])
                ?.toString() ??
            '';
        if (statusFromArgs.isNotEmpty) {
          _status = _normalize(statusFromArgs);
        }
      }
      _didLoadArgs = true;
    }

    // Also fetch emergency contact info after the first frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final rawArgs = ModalRoute.of(context)?.settings.arguments;
      Map<String, dynamic> report = {};
      if (rawArgs is Map<String, dynamic>)
        report = Map<String, dynamic>.from(rawArgs);
      _fetchReporterEmergencyContact(report);
    });
  }

  Future<void> _checkAdminRole() async {
    try {
      final u = FirebaseAuth.instance.currentUser;
      if (u == null) return;
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(u.uid)
          .get();
      final role = (doc.exists && doc.data()?['role'] is String)
          ? (doc.data()!['role'] as String)
          : 'public';
      final roleLower = role.toLowerCase();
      final canView = [
        'admin',
        'jkm',
        'ngo',
        'emergency management',
        'emergency_management',
      ].contains(roleLower);
      if (mounted)
        setState(() {
          _isAdmin = roleLower == 'admin';
          _userRole = roleLower;
          _canViewEmergencyContact = canView;
        });
    } catch (_) {}
  }

  Future<void> _fetchReporterEmergencyContact(
    Map<String, dynamic> report,
  ) async {
    if (_emergencyContactFetched) return;
    try {
      // Try many common field names that may contain the reporter UID
      final reporterIdCandidates = [
        'reporterId',
        'reporterUid',
        'reporter_id',
        'userId',
        'user_id',
        'uid',
        'userUid',
        'submittedBy',
        'submitted_by',
        'ownerId',
      ];
      String reporterId = '';
      for (final k in reporterIdCandidates) {
        if (report.containsKey(k) && report[k] != null) {
          reporterId = report[k].toString();
          if (reporterId.isNotEmpty) break;
        }
      }

      // Try many common fields for reporter email
      final reporterEmailCandidates = [
        'reporterEmail',
        'reporter_email',
        'email',
        'reporter',
        'userEmail',
        'user_email',
      ];
      String reporterEmail = '';
      for (final k in reporterEmailCandidates) {
        if (report.containsKey(k) && report[k] != null) {
          reporterEmail = report[k].toString();
          if (reporterEmail.isNotEmpty) break;
        }
      }

      // If report was anonymous or no identifier, mark as unavailable
      if ((reporterId.isEmpty) && (reporterEmail.isEmpty)) {
        setState(() {
          _emergencyContactFetched = true;
          _emergencyContacts = [];
          _emergencyContactInfoUnavailable = true; // anonymous report
        });
        return;
      }

      // Only fetch emergency contact if current user has permission
      if (!_canViewEmergencyContact) {
        setState(() {
          _emergencyContactFetched = true;
          _emergencyContacts = []; // information unavailable to this user
        });
        return;
      }

      // Determine reporter UID (preferred) and fetch emergency_contacts subcollection
      String? reporterUid = (reporterId.isNotEmpty) ? reporterId : null;
      if (reporterUid == null && reporterEmail.isNotEmpty) {
        // Find user doc by email
        final q = await FirebaseFirestore.instance
            .collection('users')
            .where('email', isEqualTo: reporterEmail)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) reporterUid = q.docs.first.id;
      }

      debugPrint('Reporter UID: $reporterUid');

      if (reporterUid == null || reporterUid.isEmpty) {
        setState(() {
          _emergencyContactFetched = true;
          _emergencyContacts = [];
          _emergencyContactInfoUnavailable = true;
        });
        return;
      }

      // Fetch all emergency_contacts for the reporter
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(reporterUid)
          .collection('emergency_contacts')
          .orderBy('createdAt', descending: false)
          .get();

      debugPrint('Emergency contacts found: ${snap.docs.length}');
      if (snap.docs.isEmpty) {
        setState(() {
          _emergencyContactFetched = true;
          _emergencyContacts = [];
          _emergencyContactInfoUnavailable = false; // no contacts
        });
        return;
      }

      final list = snap.docs
          .map((d) => Map<String, dynamic>.from(d.data()))
          .toList();
      setState(() {
        _emergencyContactFetched = true;
        _emergencyContacts = list;
        _emergencyContactInfoUnavailable = false;
      });
    } catch (e, st) {
      debugPrint('Failed to fetch reporter emergency contact: $e\n$st');
      if (mounted)
        setState(() {
          _emergencyContactFetched = true;
          _emergencyContacts = [];
        });
    }
  }

  // ----------------------- UI BUILDERS -----------------------

  Widget _buildTopHeader(
    BuildContext context,
    String title,
    String severity,
    String time,
  ) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
        child: Row(
          children: [
            // Left: colored severity indicator
            Container(
              width: 8,
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: _severityColor(severity),
              ),
            ),
            const SizedBox(width: 12),

            // Middle: Title & meta
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.category, size: 14, color: Colors.grey[600]),
                      const SizedBox(width: 6),
                      Text(
                        severity,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.grey[700],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.access_time,
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          time,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.grey[700],
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Right: status chip
            Chip(
              label: Text(
                _status,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              backgroundColor: _reportStatusColor(_status),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportDetailsCard(
    BuildContext context,
    Map<String, dynamic> report,
  ) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report Information',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            // Rows: description, coordinates, time, reporter info, severity, status
            _infoRow(Icons.description, 'Description', report['details'] ?? ''),
            const Divider(height: 20),
            // Address (preferred) then coordinates
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.location_on, size: 18, color: Colors.grey[700]),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Prefer stored district/state when available (no reverse geocoding)
                        Builder(
                          builder: (c) {
                            final district =
                                (report['district'] ??
                                        report['districtName'] ??
                                        report['subdistrict'])
                                    ?.toString();
                            final state =
                                (report['state'] ?? report['stateName'])
                                    ?.toString();
                            final country =
                                (report['country'] ?? report['countryName'])
                                    ?.toString();
                            if ((district != null && district.isNotEmpty) ||
                                (state != null && state.isNotEmpty)) {
                              final line1 = [district, state]
                                  .where((s) => s != null && s.isNotEmpty)
                                  .join(', ');
                              final lines = [line1, country]
                                  .where((s) => s != null && s.isNotEmpty)
                                  .toList();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    lines.join('\n'),
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Coordinates: ${_formatCoords(report)}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: Colors.grey[700],
                                    ),
                                  ),
                                ],
                              );
                            }
                            // Fallback to address + coords
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (report['address'] ?? '')
                                          .toString()
                                          .isNotEmpty
                                      ? report['address'].toString()
                                      : 'Address unavailable',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _formatCoords(report),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey[700],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 20),
            _infoRow(Icons.access_time, 'Date submitted', report['time'] ?? ''),
            const Divider(height: 20),
            _infoRow(
              Icons.person,
              'Reporter name',
              (report['reporterName'] ??
                      report['reporter'] ??
                      report['reporter_name'] ??
                      '')
                  .toString(),
            ),
            const Divider(height: 20),
            _infoRow(
              Icons.email,
              'Reporter email',
              (report['reporterEmail'] ??
                      report['reporter_email'] ??
                      report['email'] ??
                      '')
                  .toString(),
            ),
            const Divider(height: 20),
            _infoRow(
              Icons.phone,
              'Reporter phone',
              (report['reporterPhone'] ??
                      report['reporter_phone'] ??
                      report['phone'] ??
                      '')
                  .toString(),
            ),
            const Divider(height: 20),
            _infoRow(
              Icons.warning_amber_rounded,
              'Severity',
              (report['severity'] ?? 'Normal').toString(),
            ),
            const Divider(height: 20),
            _infoRow(Icons.info, 'Current status', _status),
          ],
        ),
      ),
    );
  }

  Widget _buildOfficerActivityCard(
    BuildContext context,
    Map<String, dynamic> report,
  ) {
    final approvedBy =
        report['approvedByName'] ??
        report['approvedBy'] ??
        report['approved_by_name'] ??
        '';
    final approvedAt = report['approvedAt'] is Timestamp
        ? (report['approvedAt'] as Timestamp).toDate().toString()
        : (report['approvedAt']?.toString() ?? '');
    final rejectedBy =
        report['rejectedByName'] ??
        report['rejectedBy'] ??
        report['rejected_by_name'] ??
        '';
    final rejectedAt = report['rejectedAt'] is Timestamp
        ? (report['rejectedAt'] as Timestamp).toDate().toString()
        : (report['rejectedAt']?.toString() ?? '');
    final dispatchedBy =
        report['dispatchedByName'] ??
        report['dispatchedBy'] ??
        report['dispatched_by_name'] ??
        '';
    final dispatchedAt = report['dispatchedAt'] is Timestamp
        ? (report['dispatchedAt'] as Timestamp).toDate().toString()
        : (report['dispatchedAt']?.toString() ?? '');
    final lastUpdated = report['updatedAt'] is Timestamp
        ? (report['updatedAt'] as Timestamp).toDate().toString()
        : (report['lastUpdated']?.toString() ??
              report['time']?.toString() ??
              '');

    // status colors handled by _reportStatusColor

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Officer Activity',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            // Timeline style entries
            if (approvedBy.toString().isNotEmpty)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.green.withOpacity(0.12),
                  child: Icon(Icons.check, color: Colors.green),
                ),
                title: Text(
                  'Approved by',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('$approvedBy • $approvedAt'),
              ),
            if (rejectedBy.toString().isNotEmpty)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.red.withOpacity(0.12),
                  child: Icon(Icons.close, color: Colors.red),
                ),
                title: Text(
                  'Rejected by',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('$rejectedBy • $rejectedAt'),
              ),
            if (dispatchedBy.toString().isNotEmpty)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue.withOpacity(0.12),
                  child: Icon(Icons.local_police, color: Colors.blue),
                ),
                title: Text(
                  'Dispatched by',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('$dispatchedBy • $dispatchedAt'),
              ),
            const Divider(),
            Row(
              children: [
                Text(
                  'Last updated: ',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    lastUpdated,
                    style: GoogleFonts.poppins(color: Colors.grey[700]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Real-time status timeline (reports/{id}/timeline)
            if ((report['id'] ?? '').toString().isNotEmpty)
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('reports')
                    .doc(report['id'].toString())
                    .collection('timeline')
                    .orderBy('timestamp', descending: false)
                    .snapshots(),
                builder: (c, snap) {
                  if (snap.hasError) return const SizedBox.shrink();
                  if (!snap.hasData)
                    return const SizedBox(
                      height: 48,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  final ups = snap.data!.docs;
                  if (ups.isEmpty) {
                    // Fallback to legacy 'updates' collection if timeline is empty
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('reports')
                          .doc(report['id'].toString())
                          .collection('updates')
                          .orderBy('timestamp', descending: false)
                          .snapshots(),
                      builder: (c2, snap2) {
                        if (snap2.hasError) return const SizedBox.shrink();
                        if (!snap2.hasData) return const SizedBox.shrink();
                        final legacy = snap2.data!.docs;
                        if (legacy.isEmpty)
                          return Center(
                            child: Text(
                              'No timeline updates',
                              style: GoogleFonts.poppins(
                                color: Colors.grey[700],
                              ),
                            ),
                          );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Status Timeline',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...legacy.map((u) {
                              final data = u.data();
                              final ts = data['timestamp'] is Timestamp
                                  ? (data['timestamp'] as Timestamp)
                                        .toDate()
                                        .toLocal()
                                        .toString()
                                  : (data['timestamp']?.toString() ?? '');
                              final status =
                                  (data['status'] ?? data['type'] ?? '')
                                      .toString();
                              final note =
                                  (data['note'] ?? data['message'] ?? '')
                                      .toString();
                              final by =
                                  (data['officerName'] ??
                                          data['officerName'] ??
                                          data['officer'] ??
                                          '')
                                      .toString();
                              Icon leadingIcon = Icon(
                                Icons.info,
                                color: Colors.grey[700],
                              );
                              if (status.toLowerCase().contains('verified') ||
                                  status.toLowerCase().contains('approved'))
                                leadingIcon = Icon(
                                  Icons.check,
                                  color: Colors.green,
                                );
                              else if (status.toLowerCase().contains(
                                'rejected',
                              ))
                                leadingIcon = Icon(
                                  Icons.close,
                                  color: Colors.red,
                                );
                              else if (status.toLowerCase().contains(
                                    'dispatch',
                                  ) ||
                                  status.toLowerCase().contains('dispatched'))
                                leadingIcon = Icon(
                                  Icons.local_police,
                                  color: Colors.blue,
                                );
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: Colors.grey[100],
                                  child: leadingIcon,
                                ),
                                title: Text(
                                  status.isNotEmpty
                                      ? status
                                      : (note.isNotEmpty ? note : 'Update'),
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${by.isNotEmpty ? by + ' • ' : ''}$ts${note.isNotEmpty ? '\n$note' : ''}',
                                ),
                              );
                            }).toList(),
                          ],
                        );
                      },
                    );
                  }
                  // Render new timeline entries
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status Timeline',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      ...ups.map((u) {
                        final data = u.data();
                        final ts = data['timestamp'] is Timestamp
                            ? (data['timestamp'] as Timestamp)
                                  .toDate()
                                  .toLocal()
                                  .toString()
                            : (data['timestamp']?.toString() ?? '');
                        final status = (data['status'] ?? '').toString();
                        final note = (data['remarks'] ?? data['note'] ?? '')
                            .toString();
                        final by =
                            (data['officerName'] ?? data['officer'] ?? '')
                                .toString();
                        Icon leadingIcon = Icon(
                          Icons.info,
                          color: Colors.grey[700],
                        );
                        if (status.toLowerCase().contains('verified') ||
                            status.toLowerCase().contains('approved'))
                          leadingIcon = Icon(Icons.check, color: Colors.green);
                        else if (status.toLowerCase().contains('rejected'))
                          leadingIcon = Icon(Icons.close, color: Colors.red);
                        else if (status.toLowerCase().contains('dispatch') ||
                            status.toLowerCase().contains('dispatched'))
                          leadingIcon = Icon(
                            Icons.local_police,
                            color: Colors.blue,
                          );
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.grey[100],
                            child: leadingIcon,
                          ),
                          title: Text(
                            status.isNotEmpty
                                ? status
                                : (note.isNotEmpty ? note : 'Update'),
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${by.isNotEmpty ? by + ' • ' : ''}$ts${note.isNotEmpty ? '\n$note' : ''}',
                          ),
                        );
                      }).toList(),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmergencyContactCard(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emergency Contact',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (_) {
                // If current user is not authorized to view emergency contact
                if (!_canViewEmergencyContact) {
                  return Text(
                    'Information unavailable.',
                    style: GoogleFonts.poppins(),
                  );
                }
                // If we haven't fetched yet, show loading
                if (!_emergencyContactFetched) {
                  return const SizedBox(
                    height: 36,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                // If fetched but flagged unavailable (anonymous/missing account), show unavailable
                if (_emergencyContactInfoUnavailable) {
                  return Text(
                    'Information unavailable.',
                    style: GoogleFonts.poppins(),
                  );
                }
                // If fetched but empty, there are no emergency contacts
                if (_emergencyContacts.isEmpty) {
                  return Text(
                    'No emergency contacts registered.',
                    style: GoogleFonts.poppins(),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _emergencyContacts.map((c) {
                    final name = (c['name'] ?? '').toString();
                    final relationship = (c['relationship'] ?? '').toString();
                    final phone =
                        (c['phoneNumber'] ??
                                c['phone'] ??
                                c['phone_number'] ??
                                '')
                            .toString();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.person,
                                size: 18,
                                color: Colors.black87,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  name.isNotEmpty ? name : '—',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Relationship: ${relationship.isNotEmpty ? relationship : '—'}',
                            style: GoogleFonts.poppins(),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(
                                Icons.phone,
                                size: 18,
                                color: Colors.black54,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  phone.isNotEmpty ? phone : '—',
                                  style: GoogleFonts.poppins(),
                                ),
                              ),
                              if (phone.isNotEmpty)
                                TextButton.icon(
                                  onPressed: () async {
                                    final uri = Uri(scheme: 'tel', path: phone);
                                    try {
                                      if (await canLaunchUrl(uri)) {
                                        await launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      } else {
                                        if (mounted) AppSnackbar.showError(context, 'Could not open dialer');
                                      }
                                    } catch (e) {
                                      if (mounted) AppSnackbar.showError(context, 'Error: $e');
                                    }
                                  },
                                  icon: const Icon(Icons.call, size: 18),
                                  label: const Text('Call Contact'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImagesCard(BuildContext context, Map<String, dynamic> report) {
    final imgs = (report['images'] is List)
        ? List<String>.from(report['images'] as List)
        : <String>[];
    // Normalize entries: some older records may store gs:// paths or storage-relative paths.
    debugPrint('ReportDetail: raw image entries: $imgs');
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Images',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (imgs.isEmpty)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.image_not_supported,
                      size: 48,
                      color: Colors.grey[500],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No images attached',
                      style: GoogleFonts.poppins(color: Colors.grey[600]),
                    ),
                  ],
                ),
              )
            else
              FutureBuilder<List<String>>(
                future: _resolveImageUrls(imgs),
                builder: (c, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snap.hasError) {
                    return Center(
                      child: Text('Failed to load images: ${snap.error}'),
                    );
                  }
                  final resolved = snap.data ?? <String>[];
                  debugPrint('Resolved image URLs: $resolved');
                  if (resolved.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.image_not_supported,
                            size: 48,
                            color: Colors.grey[500],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No images available',
                            style: GoogleFonts.poppins(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    );
                  }
                  return LayoutBuilder(
                    builder: (c2, constraints) {
                      final cross = constraints.maxWidth > 600
                          ? 4
                          : (constraints.maxWidth > 420 ? 3 : 2);
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cross,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: resolved.length,
                        itemBuilder: (c3, i) => _imageTile(resolved[i]),
                      );
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Resolve a list of raw image identifiers into downloadable HTTP URLs.
  /// Handles:
  /// - HTTP/HTTPS URLs: returned as-is
  /// - gs:// storage URLs: converted via refFromURL().getDownloadURL()
  /// - storage-relative paths like 'reports_temp/..' or 'images/..': converted via ref().child(path).getDownloadURL()
  /// - local file paths: ignored (cannot be resolved)
  Future<List<String>> _resolveImageUrls(List<String> raw) async {
    final List<String> out = [];
    for (final r in raw) {
      try {
        if (r == null) continue;
        final s = r.toString();
        if (s.startsWith('http://') || s.startsWith('https://')) {
          out.add(s);
          continue;
        }
        if (s.startsWith('gs://')) {
          try {
            final url = await FirebaseStorage.instance
                .refFromURL(s)
                .getDownloadURL();
            debugPrint('Resolved gs:// -> $url');
            out.add(url);
            continue;
          } catch (e) {
            debugPrint('Failed to resolve gs:// path $s: $e');
            continue;
          }
        }
        // If looks like a storage-relative path (contains '/'), try to get download URL
        if (s.contains('/') &&
            !s.startsWith('/storage') &&
            !s.contains(':\\')) {
          try {
            final url = await FirebaseStorage.instance
                .ref()
                .child(s)
                .getDownloadURL();
            debugPrint('Resolved storage path $s -> $url');
            out.add(url);
            continue;
          } catch (e) {
            debugPrint('Failed to resolve storage path $s: $e');
          }
        }
        // Local file paths or unknown format — log and skip
        debugPrint('Skipping unsupported image entry: $s');
      } catch (e) {
        debugPrint('Error resolving image entry $r: $e');
      }
    }
    return out;
  }

  Widget _buildMapCard(BuildContext context, Map<String, dynamic> report) {
    final rawLat = report['latitude'];
    final rawLon = report['longitude'];
    double? lat;
    double? lon;
    if (rawLat is num) lat = rawLat.toDouble();
    if (rawLon is num) lon = rawLon.toDouble();
    if (rawLat is String) lat = double.tryParse(rawLat);
    if (rawLon is String) lon = double.tryParse(rawLon);

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Location',
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (lat == null || lon == null)
              Center(
                child: Text(
                  'Location not available',
                  style: GoogleFonts.poppins(color: Colors.grey[700]),
                ),
              )
            else
              // Stack to overlay a "Get Directions" pill on the map
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: double.infinity,
                  height: 260,
                  child: Stack(
                    children: [
                      FlutterMap(
                        options: MapOptions(
                          initialCenter: LatLng(lat, lon),
                          initialZoom: 14,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                            subdomains: const ['a', 'b', 'c'],
                            userAgentPackageName:
                                'com.WDRC.drc; contact: ariffudin5619@gmail.com',
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: LatLng(lat, lon),
                                width: 40,
                                height: 40,
                                child: Icon(
                                  Icons.location_on,
                                  size: 36,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),

                      // Get Directions pill (bottom-right)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: ElevatedButton.icon(
                          onPressed: () => _openMapsDirections(lat!, lon!),
                          icon: const Icon(Icons.navigation, size: 18),
                          label: Text(
                            'Get Directions',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E88E5),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            elevation: 6,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ).animate().fadeIn(duration: 250.ms),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ----------------------- Widgets -----------------------

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey[700]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value.isNotEmpty ? value : '—',
                  style: GoogleFonts.poppins(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imageTile(String url) {
    return GestureDetector(
      onTap: () => _showImagePreview(url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          url,
          fit: BoxFit.cover,
          loadingBuilder: (c, child, progress) {
            if (progress == null) return child;
            return Container(
              color: Colors.grey[200],
              child: const Center(child: CircularProgressIndicator()),
            );
          },
          errorBuilder: (_, __, ___) => Container(
            color: Colors.grey[300],
            child: const Icon(Icons.broken_image),
          ),
        ),
      ),
    );
  }

  Widget _approveButton() {
    // Legacy approve button - replaced by new action builder
    return const SizedBox.shrink();
  }

  Widget _rejectButton() {
    return const SizedBox.shrink();
  }

  Widget _dispatchButton() {
    return const SizedBox.shrink();
  }

  // ----------------------- Actions / Firestore -----------------------

  String _normalize(String s) =>
      s.isEmpty ? s : (s[0].toUpperCase() + s.substring(1).toLowerCase());

  Future<void> _approveAction() async {
    // kept for compatibility
    setState(() => _loadingApprove = true);
    try {
      final remarks = await _showOfficerRemarksDialog(
        context,
        title: 'Verify Report',
      );
      if (remarks == null) return;
      await _performStatusChange('verified', remarks: remarks);
    } finally {
      if (mounted) setState(() => _loadingApprove = false);
    }
  }

  Future<void> _rejectAction() async {
    setState(() => _loadingReject = true);
    try {
      final remarks = await _showOfficerRemarksDialog(
        context,
        title: 'Reject Report',
      );
      if (remarks == null) return;
      await _performStatusChange('rejected', remarks: remarks);
    } finally {
      if (mounted) setState(() => _loadingReject = false);
    }
  }

  Future<void> _dispatchAction() async {
    // Dispatch action removed from officer workflow in new design.
    return;
  }

  Future<void> _markCompletedAction() async {
    setState(() => _loadingComplete = true);
    try {
      final remarks = await _showOfficerRemarksDialog(
        context,
        title: 'Mark Completed',
      );
      if (remarks == null) return;
      await _performStatusChange('completed', remarks: remarks);
    } finally {
      if (mounted) setState(() => _loadingComplete = false);
    }
  }

  Future<void> _markIncompleteAction() async {
    setState(() => _loadingIncomplete = true);
    try {
      final remarks = await _showOfficerRemarksDialog(
        context,
        title: 'Mark Incomplete',
      );
      if (remarks == null) return;
      await _performStatusChange('incomplete', remarks: remarks);
    } finally {
      if (mounted) setState(() => _loadingIncomplete = false);
    }
  }

  Future<void> _updateStatus(String newStatus) async {
    // Deprecated: Use _performStatusChange for new audit trail and DB synchronization.
    await _performStatusChange(newStatus);
  }

  Future<void> _performStatusChange(String newStatus, {String? remarks}) async {
    final rawArgs = ModalRoute.of(context)?.settings.arguments;
    String? docId;
    if (rawArgs is Map<String, dynamic>) {
      if (rawArgs['docId'] is String)
        docId = rawArgs['docId'] as String;
      else if (rawArgs['id'] is String)
        docId = rawArgs['id'] as String;
    } else if (rawArgs is String) {
      docId = rawArgs;
    }

    if (docId == null || docId.isEmpty) {
      if (mounted) AppSnackbar.showError(context, 'Report identifier missing');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    final officerId = user?.uid ?? 'unknown';
    final officerName = user?.displayName ?? user?.email ?? 'Officer';

    final docRef = FirebaseFirestore.instance.collection('reports').doc(docId);

    try {
      // Read current status to record previousStatus
      final snapshot = await docRef.get();
      final current = (snapshot.data()?['status'] ?? '')?.toString() ?? '';

      // Prepare updates to main document (preserve existing fields)
      final updates = <String, dynamic>{
        'status': newStatus,
        'previousStatus': current,
        'officerId': officerId,
        'officerName': officerName,
        'lastUpdatedAt': FieldValue.serverTimestamp(),
        'lastUpdatedBy': officerName,
      };
      if (remarks != null && remarks.isNotEmpty) {
        updates['latestRemarks'] = remarks;
      }

      // Perform atomic update to main report doc
      await docRef.update(updates);

      // Append to timeline subcollection (new canonical location)
      await docRef.collection('timeline').add({
        'status': newStatus,
        'remarks': remarks ?? '',
        'officerId': officerId,
        'officerName': officerName,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // Also append to legacy 'updates' subcollection for backward compatibility
      await docRef.collection('updates').add({
        'status': newStatus,
        'previousStatus': current,
        'officerId': officerId,
        'officerName': officerName,
        'timestamp': FieldValue.serverTimestamp(),
        'note': remarks ?? '',
      });

      if (mounted) {
        setState(() => _status = _normalize(newStatus));
        AppSnackbar.showSuccess(context, 'Status updated to ${_normalize(newStatus)}');
      }
    } catch (e) {
      if (mounted) AppSnackbar.showError(context, 'Failed to update report status. Please try again.');
    }
  }

  // Open Google Maps directions using url_launcher
  Future<void> _openMapsDirections(double lat, double lon) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lon',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) AppSnackbar.showError(context, 'Could not open maps');
      }
    } catch (e) {
        if (mounted) AppSnackbar.showError(context, 'Error opening maps: $e');
    }
  }

  // ----------------------- Helpers -----------------------

  Future<String?> _showOfficerRemarksDialog(
    BuildContext context, {
    required String title,
  }) async {
    final _formKey = GlobalKey<FormState>();
    String remarks = '';
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: Text(title),
          content: Form(
            key: _formKey,
            child: TextFormField(
              autofocus: true,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Remarks *',
                hintText: 'Enter remarks for this action',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty)
                  return 'Please enter remarks before continuing.';
                return null;
              },
              onChanged: (v) => remarks = v,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (_formKey.currentState?.validate() ?? false) {
                  Navigator.of(ctx).pop(remarks.trim());
                }
              },
              child: const Text('Confirm'),
            ),
          ],
        );
      },
    );
  }

  String _formatCoords(Map<String, dynamic> r) {
    final lat = r['latitude'];
    final lon = r['longitude'];
    if (lat == null || lon == null) return 'Unknown';
    return '${lat.toString()}, ${lon.toString()}';
  }

  Color _severityColor(String sev) {
    final s = sev.toLowerCase();
    if (s.contains('high') || s.contains('critical') || s.contains('severe'))
      return Colors.redAccent;
    if (s.contains('medium') || s.contains('moderate'))
      return Colors.orangeAccent;
    return Colors.green;
  }

  Color _reportStatusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('completed')) return Colors.green;
    if (s.contains('verified')) return Colors.blue;
    if (s.contains('rejected')) return Colors.red;
    if (s.contains('incomplete')) return Colors.orange.shade700;
    if (s.contains('pending')) return Colors.orange;
    return Colors.grey;
  }

  Widget _buildOfficerActions() {
    final s = _status.toLowerCase();
    // PENDING: Verify / Reject
    if (s == 'pending') {
      final canVerify = !_loadingApprove && !_loadingReject;
      final canReject = !_loadingReject && !_loadingApprove;
      const blue = Color(0xFF1976D2);
      const red = Color(0xFFD32F2F);
      const disabledGrey = Color(0xFFBDBDBD);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: canVerify ? () => _approveAction() : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canVerify ? blue : disabledGrey,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _loadingApprove
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Verify Report',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: canReject ? () => _rejectAction() : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canReject ? red : disabledGrey,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _loadingReject
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Reject Report',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // VERIFIED: Mark Completed / Mark Incomplete
    if (s == 'verified') {
      final canComplete = !_loadingComplete && !_loadingIncomplete;
      final canIncomplete = !_loadingIncomplete && !_loadingComplete;
      const green = Color(0xFF2E7D32);
      const orange = Color(0xFFEF6C00);
      const disabledGrey = Color(0xFFBDBDBD);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: canComplete ? () => _markCompletedAction() : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canComplete ? green : disabledGrey,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _loadingComplete
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Mark Completed',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: canIncomplete
                      ? () => _markIncompleteAction()
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: canIncomplete ? orange : disabledGrey,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: _loadingIncomplete
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Mark Incomplete',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Closed states: completed, rejected, incomplete
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: double.infinity,
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
            color: Colors.grey[100],
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Text(
                'This report is closed.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.w700,
                  color: Colors.grey[700],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showImagePreview(String url) {
    showDialog(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: Colors.transparent,
        child: GestureDetector(
          onTap: () => Navigator.of(c).pop(),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Container(
                color: Colors.grey[300],
                child: const Icon(Icons.broken_image),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
