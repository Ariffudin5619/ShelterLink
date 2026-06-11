import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart' show Firebase;

typedef AlertCallback = void Function(String message);

class IotSensorTile extends StatefulWidget {
  final String dbPath; // e.g. 'sensor/distance'
  final int threshold;
  final bool alertWhenLess;
  final String title;
  final AlertCallback? onAlert;
  final ValueChanged<int?>? onValue;
  final ValueChanged<String?>? onLocation;
  final bool showCard;

  const IotSensorTile({
    super.key,
    required this.dbPath,
    this.threshold = 4000,
    this.alertWhenLess = false,
    this.title = 'IoT Sensor',
    this.onAlert,
    this.onValue,
    this.onLocation,
    this.showCard = true,
  });

  @override
  State<IotSensorTile> createState() => _IotSensorTileState();
}

class _IotSensorTileState extends State<IotSensorTile> {
  StreamSubscription<DatabaseEvent>? _sub;
  int? _value;
  String? _error;
  bool _alertSent = false;

  @override
  void initState() {
    super.initState();
    // Debug: print app name and DB URL
    try {
      final appName = Firebase.app().name;
      final dbUrl = Firebase.app().options.databaseURL;
      // ignore: avoid_print
      print('IotSensorTile: Firebase app=$appName databaseURL=$dbUrl');
    } catch (e) {
      // ignore: avoid_print
      print('IotSensorTile: failed to read Firebase app/options: $e');
    }

    // Do a one-time fetch to populate initial value and verify connectivity,
    // then attach the realtime listener.
    _fetchOnce();
    _listen();
  }

  Future<void> _fetchOnce() async {
    try {
      final ref = FirebaseDatabase.instance.ref(widget.dbPath);
      final snap = await ref.get();
      final val = snap.value;
      // Debug: print raw snap info
      // ignore: avoid_print
      print('IotSensorTile: fetchOnce snapshot value raw=$val from ref=$ref');
      int? v;
      // Support both primitive value (int/double/string) and map payloads
      if (val is Map) {
        // common keys: 'distance', 'distance_cm', 'value'
        final cand = val['distance'] ?? val['distance_cm'] ?? val['value'];
        if (cand is int)
          v = cand;
        else if (cand is double)
          v = cand.toInt();
        else if (cand is String)
          v = int.tryParse(cand);
      } else if (val is int)
        v = val;
      else if (val is double)
        v = val.toInt();
      else if (val is String)
        v = int.tryParse(val);
      if (!mounted) return;
      setState(() {
        _value = v;
        _error = v == null ? 'Malformed sensor data' : null;
      });
      widget.onValue?.call(v);
      // If initial fetched value already exceeds threshold, fire alert.
      // If initial fetched value already exceeds/under threshold, fire alert.
      final bool isExceeded =
          v != null &&
          ((widget.alertWhenLess && v < widget.threshold) ||
              (!widget.alertWhenLess && v > widget.threshold));
      if (isExceeded) {
        if (!_alertSent) {
          _alertSent = true;
          final msg = widget.alertWhenLess
              ? 'Value $v below threshold ${widget.threshold}'
              : 'Value $v exceeded threshold ${widget.threshold}';
          widget.onAlert?.call(msg);
        }
      } else {
        _alertSent = false;
      }
      // debug log
      // ignore: avoid_print
      print('IotSensorTile: initial fetch for ${widget.dbPath} => $v');
    } catch (e) {
      // ignore: avoid_print
      print('IotSensorTile: initial fetch failed (${e.runtimeType}): $e');
      if (!mounted) return;
      setState(() {
        _error = 'Failed initial fetch';
      });
      widget.onValue?.call(null);
    }
  }

  void _listen() {
    final ref = FirebaseDatabase.instance.ref(widget.dbPath);
    _sub = ref.onValue.listen(
      (event) {
        final val = event.snapshot.value;
        int? v;
        // Support map payloads under `devices/{id}` (e.g., { distance: 15, location: ... })
        if (val is Map) {
          final cand = val['distance'] ?? val['distance_cm'] ?? val['value'];
          // also surface a location field if present
          final loc = val['location'] ?? val['location_name'] ?? val['place'];
          String? locStr;
          if (loc is String)
            locStr = loc;
          else if (loc != null)
            locStr = loc.toString();
          if (locStr != null) widget.onLocation?.call(locStr);
          if (cand is int)
            v = cand;
          else if (cand is double)
            v = cand.toInt();
          else if (cand is String)
            v = int.tryParse(cand);
        } else if (val is int)
          v = val;
        else if (val is double)
          v = val.toInt();
        else if (val is String)
          v = int.tryParse(val);

        // debug log
        // ignore: avoid_print
        print('IotSensorTile: onValue event for ${widget.dbPath} => $val');
        if (!mounted) return;
        setState(() {
          _value = v;
          _error = v == null ? 'Malformed sensor data' : null;
        });
        widget.onValue?.call(v);

        final bool isExceeded =
            v != null &&
            ((widget.alertWhenLess && v < widget.threshold) ||
                (!widget.alertWhenLess && v > widget.threshold));
        if (isExceeded) {
          if (!_alertSent) {
            _alertSent = true;
            final msg = widget.alertWhenLess
                ? 'Value $v below threshold ${widget.threshold}'
                : 'Value $v exceeded threshold ${widget.threshold}';
            widget.onAlert?.call(msg);
          }
        } else {
          _alertSent = false;
        }
      },
      onError: (e) {
        // ignore: avoid_print
        print('IotSensorTile: listener error (${e.runtimeType}): $e');
        if (!mounted) return;
        setState(() {
          _error = 'Failed to read sensor';
        });
        widget.onValue?.call(null);
      },
    );
  }

  Future<void> _showLocalNotification(String msg) async {
    // local notifications removed; rely on dashboard SnackBar and FCM
    return;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showCard) return const SizedBox.shrink();

    final exceeded =
        (_value != null &&
        ((widget.alertWhenLess && _value! < widget.threshold) ||
            (!widget.alertWhenLess && _value! > widget.threshold)));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            const Icon(Icons.sensors, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  if (_error != null)
                    Text(_error!, style: const TextStyle(color: Colors.red))
                  else if (_value != null)
                    Text(
                      'Value: $_value',
                      style: Theme.of(context).textTheme.bodyLarge,
                    )
                  else
                    const Text(
                      'Waiting for data...',
                      style: TextStyle(color: Colors.grey),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Threshold: ${widget.threshold}'),
                const SizedBox(height: 6),
                Icon(
                  exceeded ? Icons.warning : Icons.check_circle,
                  color: exceeded ? Colors.red : Colors.green,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
