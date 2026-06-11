import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:drc/utils/app_snackbar.dart';

class DeviceChartScreen extends StatefulWidget {
  final String? initialDeviceId;
  const DeviceChartScreen({Key? key, this.initialDeviceId}) : super(key: key);

  @override
  State<DeviceChartScreen> createState() => _DeviceChartScreenState();
}

class _DeviceChartScreenState extends State<DeviceChartScreen> {
  final TextEditingController _deviceCtrl = TextEditingController();
  bool _loading = false;
  List<FlSpot> _spots = [];
  List<DateTime> _timestamps = [];
  double _minX = 0, _maxX = 0, _minY = 0, _maxY = 0;
  String? _latestStatus;
  num? _latestDistance;

  @override
  void initState() {
    super.initState();
    _deviceCtrl.text = widget.initialDeviceId ?? 'kedah_01';
    if (_deviceCtrl.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
    }
  }

  @override
  void dispose() {
    _deviceCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final deviceId = _deviceCtrl.text.trim();
    if (deviceId.isEmpty) return;
    setState(() {
      _loading = true;
      _spots = [];
      _timestamps = [];
      _latestDistance = null;
      _latestStatus = null;
    });

    try {
      final snap = await FirebaseFirestore.instance
          .collection('devices')
          .doc(deviceId)
          .collection('distance_logs')
          .orderBy('timestamp')
          .get();

      final docs = snap.docs;
      if (docs.isEmpty) {
        setState(() {
          _loading = false;
        });
        return;
      }

      final spots = <FlSpot>[];
      final times = <DateTime>[];
      num? latestDist;
      String? latestStatus;

      for (var i = 0; i < docs.length; i++) {
        final d = docs[i].data();
        final dist = d['distance'];
        final ts = d['timestamp'];
        final status = (d['status'] as String?) ?? '';
        DateTime time;
        if (ts is Timestamp) {
          time = ts.toDate();
        } else if (ts is int) {
          time = DateTime.fromMillisecondsSinceEpoch(ts);
        } else {
          time = DateTime.now();
        }
        times.add(time);
        final x = i.toDouble();
        final y = (dist is num) ? dist.toDouble() : 0.0;
        spots.add(FlSpot(x, y));
        latestDist = y;
        latestStatus = status;
      }

      final ys = spots.map((s) => s.y).toList();
      setState(() {
        _spots = spots;
        _timestamps = times;
        _minX = spots.first.x;
        _maxX = spots.last.x;
        _minY = ys.reduce((a, b) => a < b ? a : b);
        _maxY = ys.reduce((a, b) => a > b ? a : b);
        _latestDistance = latestDist;
        _latestStatus = latestStatus;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
      AppSnackbar.showError(context, 'Failed to load data: $e');
    }
  }

  Color _statusColor(String? status) {
    switch (status?.toLowerCase()) {
      case 'safe':
        return Colors.green;
      case 'warning':
        return Colors.orange;
      case 'danger':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }

  String _formatTimestamp(int index) {
    if (index < 0 || index >= _timestamps.length) return '';
    final t = _timestamps[index];
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final lineColor = _statusColor(_latestStatus);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Device Distance Chart',
          style: GoogleFonts.poppins(color: Colors.black87),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _deviceCtrl,
                    decoration: InputDecoration(
                      labelText: 'Device ID',
                      hintText: 'devices/kedah_01 -> enter kedah_01',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: _loading ? null : _loadData,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text('Load', style: GoogleFonts.poppins()),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 12,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Latest',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_latestDistance != null)
                        Text(
                          '${_latestDistance} cm',
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: lineColor,
                          ),
                        )
                      else
                        Text('-', style: GoogleFonts.poppins(fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 320,
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _spots.isEmpty
                        ? const Center(child: Text('No data available'))
                        : Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8.0,
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              height: 320,
                              child: LayoutBuilder(
                                builder: (ctx, constraints) {
                                  final int count = _spots.length;
                                  final double pxPerLabel = 60.0;
                                  final int maxLabels =
                                      (constraints.maxWidth / pxPerLabel)
                                          .floor()
                                          .clamp(1, count);
                                  final int labelInterval = (count / maxLabels)
                                      .ceil()
                                      .clamp(1, count);

                                  final double _dx = _maxX - _minX;
                                  final double bottomInterval = (_dx == 0)
                                      ? 1.0
                                      : (_dx / 4.0);

                                  return LineChart(
                                    LineChartData(
                                      minX: _minX,
                                      maxX: _maxX,
                                      minY: _minY - 5,
                                      maxY: _maxY + 5,
                                      gridData: FlGridData(
                                        show: true,
                                        drawVerticalLine: false,
                                        getDrawingHorizontalLine: (v) => FlLine(
                                          color: Colors.grey.withOpacity(0.08),
                                          strokeWidth: 1,
                                        ),
                                      ),
                                      titlesData: FlTitlesData(
                                        bottomTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 30,
                                            interval: bottomInterval,
                                            getTitlesWidget: (value, meta) {
                                              final int idx = value.round();
                                              if (idx < 0 ||
                                                  idx >= _timestamps.length)
                                                return const SizedBox.shrink();
                                              if (idx % labelInterval != 0)
                                                return const SizedBox.shrink();
                                              final label = _formatTimestamp(
                                                idx,
                                              );
                                              return SideTitleWidget(
                                                axisSide: meta.axisSide,
                                                child: Text(
                                                  label,
                                                  style: GoogleFonts.poppins(
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                        leftTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: true,
                                            reservedSize: 40,
                                          ),
                                        ),
                                        rightTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                        topTitles: AxisTitles(
                                          sideTitles: SideTitles(
                                            showTitles: false,
                                          ),
                                        ),
                                      ),
                                      lineBarsData: [
                                        LineChartBarData(
                                          spots: _spots,
                                          isCurved: true,
                                          color: lineColor,
                                          barWidth: 3,
                                          dotData: FlDotData(show: false),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            gradient: LinearGradient(
                                              colors: [
                                                lineColor.withOpacity(0.14),
                                                lineColor.withOpacity(0.04),
                                              ],
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                            ),
                                          ),
                                        ),
                                      ],
                                      lineTouchData: LineTouchData(
                                        handleBuiltInTouches: true,
                                        touchTooltipData: LineTouchTooltipData(
                                          getTooltipItems: (touchedSpots) =>
                                              touchedSpots.map((ts) {
                                                final idx = ts.x.toInt();
                                                final timeLabel =
                                                    _formatTimestamp(idx);
                                                return LineTooltipItem(
                                                  '$timeLabel\n${ts.y.toStringAsFixed(1)} cm',
                                                  const TextStyle(
                                                    color: Colors.white,
                                                  ),
                                                );
                                              }).toList(),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
