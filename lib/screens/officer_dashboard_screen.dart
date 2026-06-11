import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/dashboard_stat_card.dart';
import '../widgets/iot_sensor_tile.dart';
import 'package:firebase_database/firebase_database.dart';
import '../widgets/water_level_indicator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/malaysia_regions.dart';

class OfficerDashboardScreen extends StatefulWidget {
  const OfficerDashboardScreen({super.key});

  @override
  State<OfficerDashboardScreen> createState() => _OfficerDashboardScreenState();
}

class _OfficerDashboardScreenState extends State<OfficerDashboardScreen> {
  // Real-time reports stream from Firestore
  late final Stream<QuerySnapshot<Map<String, dynamic>>> reportsStream =
      FirebaseFirestore.instance
          .collection('reports')
          .orderBy('createdAt', descending: true)
          .snapshots();

  // Removed alert list -- alerts are no longer shown as boxes
  int? _sensorValue;
  String? _deviceLocation;
  Map<String, Map<String, dynamic>> _devices = {};
  StreamSubscription<DatabaseEvent>? _devicesSub;
  // alerts are not used; keep listener lightweight
  Timer? _pollTimer;
  String _filterState = 'All States';
  String _filterDistrict = 'All Districts';
  // New filters
  String _statusFilter = 'All Statuses';
  String _dateFilter = 'All Dates';
  DateTime? _fromDate;
  DateTime? _toDate;

  @override
  void initState() {
    super.initState();
    _validateRole();
    // Start a periodic job to persist the latest sensor value to Firestore every 30s.
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      final v = _sensorValue;
      if (v != null) {
        try {
          await FirebaseFirestore.instance.collection('distance_readings').add({
            'distance_cm': v,
            'createdAt': FieldValue.serverTimestamp(),
          });
          // ignore: avoid_print
          print('OfficerDashboard: persisted distance_cm=$v');
        } catch (e) {
          // ignore: avoid_print
          print('OfficerDashboard: failed to persist distance: $e');
        }
      }
    });

    // Listen for all devices under 'devices' in RTDB to render horizontally
    try {
      _devicesSub = FirebaseDatabase.instance
          .ref('devices')
          .onValue
          .listen(
            (event) {
              final val = event.snapshot.value;
              if (val is Map) {
                final Map<String, Map<String, dynamic>> found = {};
                val.forEach((key, raw) {
                  if (raw is Map) {
                    found[key.toString()] = Map<String, dynamic>.from(
                      raw.cast(),
                    );
                  } else {
                    found[key.toString()] = {'value': raw};
                  }
                });
                if (!mounted) return;
                setState(() {
                  _devices = found;
                });

                // No per-device alert boxes or snackbars; UI updates only reflect live values.
              }
            },
            onError: (e) {
              // ignore: avoid_print
              print('OfficerDashboard: devices listener error: $e');
            },
          );
    } catch (e) {
      // ignore: avoid_print
      print('OfficerDashboard: failed to attach devices listener: $e');
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _devicesSub?.cancel();
    super.dispose();
  }

  bool _checkingRole = true;

  Future<void> _validateRole() async {
    setState(() => _checkingRole = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Access Denied'),
              content: const Text('You must sign in to access this dashboard.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(c).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          Navigator.of(context).pushReplacementNamed('/');
        }
        return;
      }
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final role = (doc.exists && doc.data()?['role'] is String)
          ? (doc.data()!['role'] as String)
          : 'public';
      if (role.toLowerCase() != 'officer') {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Access Denied'),
              content: const Text(
                'Access denied. Your account does not have officer privileges.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(c).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          Navigator.of(context).pushReplacementNamed('/');
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _checkingRole = false);
    }
  }

  Widget _buildPercentIndicator(double distanceCm) {
    // Simple percent mapping: clamp 0-100, invert so smaller distance => higher percent
    final d = distanceCm.clamp(0, 100);
    final percent = (100 - d) / 100.0;
    final pct = percent.clamp(0.0, 1.0);
    final display = (pct * 100).round();
    final color = pct > 0.66
        ? Colors.green
        : (pct > 0.33 ? Colors.orange : Colors.redAccent);
    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: pct,
            strokeWidth: 6,
            color: color,
            backgroundColor: Colors.grey.shade200,
          ),
          Text(
            '$display%',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text(
          'Officer Dashboard',
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        elevation: 2,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // (Removed single-line live sensor summary per request)

            // Water level indicator (replaces old distance/state box)
            if (_sensorValue != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEFF7FB), Color(0xFFDFF0FA)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Water level indicator (visual) + percent indicator
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WaterLevelIndicator(
                          distance: _sensorValue!.toDouble(),
                          maxHeight: 110.0,
                        ),
                        const SizedBox(height: 10),
                        _buildPercentIndicator(_sensorValue!.toDouble()),
                      ],
                    ),
                    const SizedBox(width: 16),
                    // Location + raw distance details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Location',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _deviceLocation ?? 'Unknown device',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Distance: ${_sensorValue} cm',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Horizontal list of device boxes (one per RTDB child under 'devices')
            if (_devices.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Text(
                  'Sensors: ${_devices.length}',
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
              ),
              SizedBox(
                height: 120,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _devices.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final id = _devices.keys.elementAt(i);
                    final data = _devices[id]!;
                    double? dist;
                    final cand =
                        data['distance'] ??
                        data['distance_cm'] ??
                        data['value'];
                    if (cand is int)
                      dist = cand.toDouble();
                    else if (cand is double)
                      dist = cand;
                    else if (cand is String)
                      dist = double.tryParse(cand);
                    final loc =
                        data['location'] ??
                        data['location_name'] ??
                        data['place'];
                    final locStr = loc is String
                        ? loc
                        : (loc != null ? loc.toString() : null);

                    return Container(
                      key: ValueKey(id),
                      width: 280,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          WaterLevelIndicator(
                            distance: (dist ?? 0.0),
                            maxHeight: 100.0,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Device: $id',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: Colors.black54),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  locStr ?? 'Unknown location',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Distance: ${dist != null ? dist.toStringAsFixed(1) : '-'} cm',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: Colors.black54),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],

            // Per-device alert boxes removed by user request.

            // Stream reports from Firestore and update UI accordingly
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: reportsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Expanded(
                    child: Center(child: Text('Error: ${snapshot.error}')),
                  );
                }
                if (!snapshot.hasData) {
                  return const Expanded(
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final docs = snapshot.data!.docs;

                // Helper: check if a report matches current state/district filters
                bool matchesArea(Map<String, dynamic> r) {
                  final docState =
                      (r['state'] ??
                              r['stateName'] ??
                              r['State'] ??
                              r['state_name'])
                          ?.toString() ??
                      '';
                  final docDistrict =
                      (r['district'] ??
                              r['districtName'] ??
                              r['District'] ??
                              r['district_name'])
                          ?.toString() ??
                      '';
                  if (_filterState != 'All States' && _filterState.isNotEmpty) {
                    if (docState.isEmpty || !docState.contains(_filterState))
                      return false;
                  }
                  if (_filterDistrict != 'All Districts' &&
                      _filterDistrict.isNotEmpty) {
                    if (docDistrict.isEmpty ||
                        !docDistrict.contains(_filterDistrict))
                      return false;
                  }
                  return true;
                }

                // Apply area filters to the full docs for stats and listing
                final filteredByArea = docs
                    .where((d) => matchesArea(d.data()))
                    .toList();

                // Helper for date filtering (used for dashboard counts)
                bool matchesDateForStats(Map<String, dynamic> r) {
                  if (_dateFilter == 'All Dates') return true;
                  if (r['createdAt'] is! Timestamp) return false;
                  final created = (r['createdAt'] as Timestamp).toDate();
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  if (_dateFilter == 'Today')
                    return created.isAfter(today) ||
                        created.isAtSameMomentAs(today);
                  if (_dateFilter == 'Yesterday') {
                    final yesterday = today.subtract(const Duration(days: 1));
                    return (created.isAfter(yesterday) ||
                            created.isAtSameMomentAs(yesterday)) &&
                        created.isBefore(today);
                  }
                  if (_dateFilter == 'Last 7 Days') {
                    final from = now.subtract(const Duration(days: 7));
                    return created.isAfter(from) ||
                        created.isAtSameMomentAs(from);
                  }
                  if (_dateFilter == 'Last 30 Days') {
                    final from = now.subtract(const Duration(days: 30));
                    return created.isAfter(from) ||
                        created.isAtSameMomentAs(from);
                  }
                  if (_dateFilter == 'Custom Range') {
                    if (_fromDate == null || _toDate == null) return true;
                    final start = DateTime(
                      _fromDate!.year,
                      _fromDate!.month,
                      _fromDate!.day,
                    );
                    final end = DateTime(
                      _toDate!.year,
                      _toDate!.month,
                      _toDate!.day,
                    ).add(const Duration(days: 1));
                    return (created.isAtSameMomentAs(start) ||
                            created.isAfter(start)) &&
                        created.isBefore(end);
                  }
                  return true;
                }

                // Apply date filter to area-filtered list for stats
                final filteredByAreaAndDate = filteredByArea
                    .where((d) => matchesDateForStats(d.data()))
                    .toList();

                // Active = pending OR verified (within selected area and date)
                final activeCount = filteredByAreaAndDate.where((d) {
                  final s =
                      (d.data()['status'] as String?)?.toLowerCase() ?? '';
                  return s == 'pending' || s == 'verified';
                }).length;

                // To Verify = pending only (within selected area and date)
                final toVerify = filteredByAreaAndDate
                    .where(
                      (d) =>
                          (d.data()['status'] as String?)?.toLowerCase() ==
                          'pending',
                    )
                    .length;

                return Expanded(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Card(
                              elevation: 6,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 120,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // colored top accent
                                    Container(
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF1976D2),
                                        borderRadius: BorderRadius.only(
                                          topLeft: Radius.circular(16),
                                          topRight: Radius.circular(16),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.report,
                                            color: Color(0xFF1976D2),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Active Reports',
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  activeCount.toString(),
                                                  style: const TextStyle(
                                                    fontSize: 28,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Card(
                              elevation: 5,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 120,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF6C00),
                                        borderRadius: BorderRadius.only(
                                          topLeft: Radius.circular(16),
                                          topRight: Radius.circular(16),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.verified_user,
                                            color: Color(0xFFEF6C00),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'To Verify',
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  toVerify.toString(),
                                                  style: const TextStyle(
                                                    fontSize: 28,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // State/District filters
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _filterState,
                                  isExpanded: true,
                                  items:
                                      [
                                            'All States',
                                            ...malaysiaRegions.keys.toList(),
                                          ]
                                          .map(
                                            (s) => DropdownMenuItem(
                                              value: s,
                                              child: Text(s),
                                            ),
                                          )
                                          .toList(),
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setState(() {
                                      _filterState = v;
                                      _filterDistrict = 'All Districts';
                                    });
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _filterDistrict,
                                  isExpanded: true,
                                  items:
                                      (_filterState == 'All States'
                                              ? <String>[]
                                              : [
                                                  'All Districts',
                                                  ...?malaysiaRegions[_filterState],
                                                ])
                                          .map(
                                            (s) => DropdownMenuItem(
                                              value: s,
                                              child: Text(s),
                                            ),
                                          )
                                          .toList(),
                                  onChanged: (_filterState == 'All States')
                                      ? null
                                      : (v) => setState(
                                          () => _filterDistrict =
                                              v ?? 'All Districts',
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Compact filter row: horizontal status chips and compact date fields
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth > 520;
                          final monthAbbr = [
                            '',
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

                          Color chipColor(String key) {
                            final s = key.toLowerCase();
                            if (s == 'pending') return const Color(0xFFEF6C00);
                            if (s == 'verified') return const Color(0xFF2E7D32);
                            if (s == 'completed')
                              return const Color(0xFF1B5E20);
                            if (s == 'incomplete')
                              return const Color(0xFFB26A00);
                            if (s == 'rejected') return const Color(0xFFD32F2F);
                            return Colors.blueGrey;
                          }

                          // Horizontal scrollable single-row chips (compact)
                          Widget statusChipsRow() {
                            final statuses = [
                              'All',
                              'Pending',
                              'Verified',
                              'Completed',
                              'Incomplete',
                              'Rejected',
                            ];
                            return SizedBox(
                              height: 44,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: statuses.map((label) {
                                    final value = label == 'All'
                                        ? 'All Statuses'
                                        : label;
                                    final selected = _statusFilter == value;
                                    final baseColor = chipColor(label);
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        right: 8.0,
                                      ),
                                      child: FilterChip(
                                        label: Text(label),
                                        selected: selected,
                                        onSelected: (v) => setState(
                                          () => _statusFilter = v
                                              ? value
                                              : 'All Statuses',
                                        ),
                                        selectedColor: baseColor,
                                        backgroundColor: Colors.white,
                                        checkmarkColor: Colors.white,
                                        labelStyle: TextStyle(
                                          color: selected
                                              ? Colors.white
                                              : Colors.black87,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                        side: BorderSide(
                                          color: selected
                                              ? baseColor
                                              : Colors.transparent,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 6,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            );
                          }

                          // Compact outlined date field (single date) or two fields for range
                          Widget dateFields() {
                            final displaySingle = () {
                              if (_dateFilter == 'Custom Range' &&
                                  _fromDate != null &&
                                  _toDate != null &&
                                  _fromDate!.year == _toDate!.year &&
                                  _fromDate!.month == _toDate!.month &&
                                  _fromDate!.day == _toDate!.day) {
                                final d = _fromDate!;
                                return '${d.day.toString().padLeft(2, "0")} ${monthAbbr[d.month]} ${d.year}';
                              }
                              return _dateFilter;
                            }();

                            Widget field({
                              required String text,
                              required VoidCallback onTap,
                            }) {
                              return GestureDetector(
                                onTap: onTap,
                                child: Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.grey.shade300,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          text,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black87,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.calendar_today,
                                        size: 18,
                                        color: Colors.black54,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            if (_dateFilter == 'Custom Range') {
                              return Row(
                                children: [
                                  Expanded(
                                    child: field(
                                      text: _fromDate == null
                                          ? 'From Date'
                                          : 'From: ${_fromDate!.day.toString().padLeft(2, "0")} ${monthAbbr[_fromDate!.month]} ${_fromDate!.year}',
                                      onTap: () async {
                                        final now = DateTime.now();
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: _fromDate ?? now,
                                          firstDate: DateTime(2000),
                                          lastDate: DateTime(2100),
                                        );
                                        if (picked != null)
                                          setState(() => _fromDate = picked);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: field(
                                      text: _toDate == null
                                          ? 'To Date'
                                          : 'To: ${_toDate!.day.toString().padLeft(2, "0")} ${monthAbbr[_toDate!.month]} ${_toDate!.year}',
                                      onTap: () async {
                                        final now = DateTime.now();
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: _toDate ?? now,
                                          firstDate: DateTime(2000),
                                          lastDate: DateTime(2100),
                                        );
                                        if (picked != null)
                                          setState(() => _toDate = picked);
                                      },
                                    ),
                                  ),
                                ],
                              );
                            }

                            return field(
                              text: displaySingle,
                              onTap: () async {
                                final now = DateTime.now();
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _fromDate ?? now,
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2100),
                                );
                                if (picked != null)
                                  setState(() {
                                    _dateFilter = 'Custom Range';
                                    _fromDate = picked;
                                    _toDate = picked;
                                  });
                              },
                            );
                          }

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Status chips row (single-line, scrollable)
                              statusChipsRow(),
                              const SizedBox(height: 8),

                              // Date fields row (separate, ensures enough width for dates)
                              Row(
                                children: [
                                  Expanded(
                                    child: _dateFilter == 'Custom Range'
                                        ? Row(
                                            children: [
                                              Expanded(child: dateFields()),
                                            ],
                                          )
                                        : dateFields(),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 48,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(72, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _fromDate = null;
                                          _toDate = null;
                                          _dateFilter = 'All Dates';
                                        });
                                      },
                                      child: const Text(
                                        'Clear Dates',
                                        style: TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),

                      const SizedBox(height: 8),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            // Apply date filter and status filter to the area-filtered list for display
                            bool matchesDate(Map<String, dynamic> r) {
                              if (_dateFilter == 'All Dates') return true;
                              if (r['createdAt'] is! Timestamp) return false;
                              final created = (r['createdAt'] as Timestamp)
                                  .toDate();
                              final now = DateTime.now();
                              final today = DateTime(
                                now.year,
                                now.month,
                                now.day,
                              );
                              if (_dateFilter == 'Today') {
                                return created.isAfter(today) ||
                                    created.isAtSameMomentAs(today);
                              }
                              if (_dateFilter == 'Yesterday') {
                                final yesterday = today.subtract(
                                  const Duration(days: 1),
                                );
                                return (created.isAfter(yesterday) ||
                                        created.isAtSameMomentAs(yesterday)) &&
                                    created.isBefore(today);
                              }
                              if (_dateFilter == 'Last 7 Days') {
                                final from = now.subtract(
                                  const Duration(days: 7),
                                );
                                return created.isAfter(from) ||
                                    created.isAtSameMomentAs(from);
                              }
                              if (_dateFilter == 'Last 30 Days') {
                                final from = now.subtract(
                                  const Duration(days: 30),
                                );
                                return created.isAfter(from) ||
                                    created.isAtSameMomentAs(from);
                              }
                              if (_dateFilter == 'Custom Range') {
                                if (_fromDate == null || _toDate == null)
                                  return true;
                                final start = DateTime(
                                  _fromDate!.year,
                                  _fromDate!.month,
                                  _fromDate!.day,
                                );
                                final end = DateTime(
                                  _toDate!.year,
                                  _toDate!.month,
                                  _toDate!.day,
                                ).add(const Duration(days: 1));
                                return (created.isAtSameMomentAs(start) ||
                                        created.isAfter(start)) &&
                                    created.isBefore(end);
                              }
                              return true;
                            }

                            bool matchesStatus(Map<String, dynamic> r) {
                              if (_statusFilter == 'All Statuses') return true;
                              final s =
                                  (r['status'] as String?)?.toLowerCase() ?? '';
                              return s == _statusFilter.toLowerCase();
                            }

                            final filteredDocs = filteredByArea
                                .where(
                                  (d) =>
                                      matchesDate(d.data()) &&
                                      matchesStatus(d.data()),
                                )
                                .toList();

                            // Prioritize by status (pending, verified, completed, incomplete, rejected)
                            filteredDocs.sort((a, b) {
                              final sa = ((a.data()['status'] as String?) ?? '')
                                  .toLowerCase();
                              final sb = ((b.data()['status'] as String?) ?? '')
                                  .toLowerCase();
                              int prio(String s) {
                                if (s == 'pending') return 0;
                                if (s == 'verified') return 1;
                                if (s == 'completed') return 2;
                                if (s == 'incomplete') return 3;
                                if (s == 'rejected') return 4;
                                return 5;
                              }

                              final pa = prio(sa);
                              final pb = prio(sb);
                              if (pa != pb) return pa - pb;
                              // Within same priority, oldest first (ascending createdAt)
                              final ta = a.data()['createdAt'] is Timestamp
                                  ? (a.data()['createdAt'] as Timestamp)
                                        .toDate()
                                        .millisecondsSinceEpoch
                                  : 0;
                              final tb = b.data()['createdAt'] is Timestamp
                                  ? (b.data()['createdAt'] as Timestamp)
                                        .toDate()
                                        .millisecondsSinceEpoch
                                  : 0;
                              return ta - tb;
                            });

                            return ListView.separated(
                              itemCount: filteredDocs.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 16),
                              itemBuilder: (context, i) {
                                final d = filteredDocs[i];
                                final r = d.data();
                                final status =
                                    (r['status'] as String?) ?? 'unknown';
                                final s = status.toLowerCase();
                                final color = s == 'pending'
                                    ? const Color(0xFFEF6C00)
                                    : s == 'verified'
                                    ? const Color(0xFF2E7D32)
                                    : s == 'completed'
                                    ? const Color(0xFF1B5E20)
                                    : s == 'incomplete'
                                    ? const Color(0xFFB26A00)
                                    : s == 'rejected'
                                    ? const Color(0xFFD32F2F)
                                    : Colors.grey;

                                final idLabel = r['id']?.toString() ?? d.id;
                                final createdAt = r['createdAt'] is Timestamp
                                    ? (r['createdAt'] as Timestamp)
                                          .toDate()
                                          .toString()
                                    : '';

                                // Use only the address field exactly as stored for card display
                                final address =
                                    (r['address'] ?? '')?.toString() ?? '';
                                final displayAddress = address.isNotEmpty
                                    ? address
                                    : 'Address unavailable';

                                // Card surface with left accent
                                return Container(
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFCFCFD),
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black26.withOpacity(0.06),
                                        blurRadius: 12,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      // accent strip
                                      Container(
                                        width: 8,
                                        height: 96,
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius: const BorderRadius.only(
                                            topLeft: Radius.circular(20),
                                            bottomLeft: Radius.circular(20),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () => Navigator.pushNamed(
                                            context,
                                            '/report_detail',
                                            arguments: {
                                              'id': idLabel,
                                              'docId': d.id,
                                              ...r,
                                            },
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 14,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Report $idLabel',
                                                  style: const TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 8),
                                                Text(
                                                  displayAddress,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    color: Colors.black87,
                                                  ),
                                                  maxLines: 3,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 8),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Text(
                                                      createdAt,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        color: Colors.black54,
                                                      ),
                                                    ),
                                                    AnimatedContainer(
                                                      duration: const Duration(
                                                        milliseconds: 300,
                                                      ),
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 14,
                                                            vertical: 8,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: color,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              50,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        status.toUpperCase(),
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
