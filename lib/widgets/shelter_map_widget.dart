import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';

import '../models/shelter_model.dart';
import '../services/shelter_service.dart';
import 'map_controls_widget.dart';

class ShelterMapWidget extends StatefulWidget {
  const ShelterMapWidget({super.key});

  @override
  State<ShelterMapWidget> createState() => _ShelterMapWidgetState();
}

class _ShelterMapWidgetState extends State<ShelterMapWidget>
  with TickerProviderStateMixin {
  final ShelterService _service = ShelterService();
  final MapController _mapController = MapController();
  LatLng _currentCenter = _defaultCenter;
  double _currentZoom = _initialZoom;
  StreamSubscription? _posSub;
  StreamSubscription<List<ShelterModel>>? _shelterSub;
  LatLng? _userLoc;
  String? _highlightShelterId;
  List<ShelterModel> _cachedShelters = [];
  bool _loadingShelters = true;
  AnimationController? _mapAnimController;

  static const _defaultCenter = LatLng(3.1390, 101.6869); // Kuala Lumpur
  static const double _initialZoom = 12.0;

  @override
  void dispose() {
    _posSub?.cancel();
    _shelterSub?.cancel();
    _mapAnimController?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // start listening to active, online shelters and cache them in state.
    _shelterSub = _service
        .streamShelters(onlyActive: true, shelterStatus: 'online')
        .listen(
          (list) {
            try {
              // Debug: log each shelter loaded
              for (final s in list) {
                debugPrint(
                  'Shelter loaded: id=${s.id} name=${s.shelterName} '
                  'lat=${s.latitude} lon=${s.longitude}',
                );
              }

              // Filter out invalid coordinates (NaN or null or both zero)
              final valid = list.where((s) {
                final lat = s.latitude;
                final lon = s.longitude;
                final ok =
                    lat.isFinite && lon.isFinite && !(lat == 0 && lon == 0);
                if (!ok)
                  debugPrint(
                    'Shelter ${s.id} skipped: invalid coords ($lat,$lon)',
                  );
                return ok;
              }).toList();

              if (mounted) {
                setState(() {
                  _cachedShelters = valid;
                  _loadingShelters = false;
                });
              }
            } catch (e, st) {
              debugPrint('Error processing shelter list: $e\n$st');
              if (mounted) setState(() => _loadingShelters = false);
            }
          },
          onError: (err, st) {
            debugPrint('Shelter stream error: $err\n$st');
            if (mounted) setState(() => _loadingShelters = false);
          },
        );

    // Safety: if Firestore doesn't respond, stop loading spinner after 8s
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted && _loadingShelters) {
        debugPrint('Shelter load timeout - clearing loading flag');
        setState(() => _loadingShelters = false);
      }
    });

    // Also perform a one-time raw fetch to log document fields (image Url etc.)
    () async {
      try {
        final q = FirebaseFirestore.instance
            .collection('shelters')
            .where('isActive', isEqualTo: true)
            .where('shelterStatus', isEqualTo: 'online');
        final snap = await q.get();
        for (final d in snap.docs) {
          final data = d.data();
          final img =
              data['image_url'] ?? data['imageUrl'] ?? data['image'] ?? '';
          final location = (data['location'] is Map<String, dynamic>)
              ? Map<String, dynamic>.from(data['location'] as Map)
              : null;
          final lat = (location != null)
              ? (location['lat'] as num?)?.toDouble()
              : null;
          final lon = (location != null)
              ? (location['lng'] as num?)?.toDouble()
              : null;
          debugPrint(
            'Raw shelter doc: id=${d.id} name=${data['shelterName'] ?? data['name'] ?? ''} location=$location lat=$lat lng=$lon image=$img',
          );
          if (lat == null || lon == null) {
            debugPrint(' -> Missing coords for shelter ${d.id}');
          }
        }
      } catch (e, st) {
        debugPrint('Failed raw shelter fetch: $e\n$st');
      }
    }();

    // Track map controller events to keep current center/zoom cached
    // Note: avoid listening to MapEvent.center/zoom fields (API differs by flutter_map versions).
    // We update `_currentCenter`/`_currentZoom` whenever we move the map programmatically below.
  }

  Future<void> _locateMe() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        if (mounted) AppSnackbar.showError(context, 'Location services disabled');
        return;
      }
      LocationPermission p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied)
        p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied ||
          p == LocationPermission.deniedForever) {
        if (mounted) AppSnackbar.showError(context, 'Location permission required.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      );
      setState(() => _userLoc = LatLng(pos.latitude, pos.longitude));
      _mapController.move(_userLoc!, _initialZoom);
      _currentCenter = _userLoc!;
      _currentZoom = _initialZoom;
    } catch (e) {
      if (mounted) AppSnackbar.showError(context, 'Unable to determine your location.');
    }
  }

  void _openShelterSheet(ShelterModel s) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (c) => _ShelterInfoSheet(shelter: s),
    );
  }

  Future<void> _animateMapMove(LatLng dest, double destZoom) async {
    try {
      _mapAnimController?.dispose();
      _mapAnimController = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
      final latTween = Tween<double>(begin: _currentCenter.latitude, end: dest.latitude);
      final lngTween = Tween<double>(begin: _currentCenter.longitude, end: dest.longitude);
      final zoomTween = Tween<double>(begin: _currentZoom, end: destZoom);
      final anim = CurvedAnimation(parent: _mapAnimController!, curve: Curves.easeInOut);
      _mapAnimController!.addListener(() {
        final lat = latTween.evaluate(anim);
        final lng = lngTween.evaluate(anim);
        final z = zoomTween.evaluate(anim);
        _mapController.move(LatLng(lat, lng), z);
      });
      await _mapAnimController!.forward();
    } catch (e) {
      // fallback to instant move
      _mapController.move(dest, destZoom);
      _currentCenter = dest;
      _currentZoom = destZoom;
    }
  }

  void _findNearest(List<ShelterModel> shelters) async {
    if (_cachedShelters.isEmpty) {
      if (mounted) AppSnackbar.showInfo(context, 'No shelters available.');
      return;
    }

    // Ensure we have user location
    if (_userLoc == null) {
      await _locateMe();
      if (_userLoc == null) {
        if (mounted) AppSnackbar.showError(context, 'Unable to determine your location.');
        return;
      }
    }

    // Compute nearest using Geolocator.distanceBetween for accuracy (meters)
    ShelterModel? nearest;
    double bestDist = double.infinity;
    for (final s in shelters) {
      // require valid coordinates
      if (!(s.latitude.isFinite && s.longitude.isFinite)) continue;
      final dMeters = Geolocator.distanceBetween(_userLoc!.latitude, _userLoc!.longitude, s.latitude, s.longitude);
      if (dMeters < bestDist) {
        bestDist = dMeters;
        nearest = s;
      }
    }

    if (nearest == null) {
      if (mounted) AppSnackbar.showInfo(context, 'No available shelters found');
      return;
    }

    final target = LatLng(nearest.latitude, nearest.longitude);
    final targetZoom = 16.0; // focus zoom between 15-17
    await _animateMapMove(target, targetZoom);

    setState(() => _highlightShelterId = nearest!.id);

    // open info sheet
    Future.delayed(const Duration(milliseconds: 250), () => _openShelterSheet(nearest!));

    final distText = (bestDist >= 1000) ? '${(bestDist / 1000).toStringAsFixed(2)} km' : '${bestDist.toStringAsFixed(0)} m';
    if (mounted) AppSnackbar.showInfo(context, 'Nearest shelter found: ${nearest.shelterName} ($distText)');
  }

  Color _markerColorFor(ShelterModel s) {
    if (s.status.toLowerCase() == 'closed' || s.available <= 0)
      return Colors.red;
    final pct = s.occupied / (s.capacity > 0 ? s.capacity : 1);
    if (pct >= 0.8) return Colors.orange;
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    final shelters = _cachedShelters;
    final center = _userLoc ?? _defaultCenter;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Title
        Text(
          'Nearby Shelters',
          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'View available shelters and their current capacity in real time.',
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey),
        ),
        const SizedBox(height: 12),

        // Glass container with map
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [
                Colors.white.withOpacity(0.6),
                Colors.white.withOpacity(0.3),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 12),
            ],
            border: Border.all(color: Colors.white.withOpacity(0.6)),
          ),
          height: 260,
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: _initialZoom,
                    onTap: (tap, p) =>
                        setState(() => _highlightShelterId = null),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName:
                          'com.WDRC.drc; contact: ariffudin5619@gmail.com',
                    ),
                    MarkerLayer(
                      markers: [
                        // user marker
                        if (_userLoc != null)
                          Marker(
                            point: _userLoc!,
                            width: 36,
                            height: 36,
                            child: const Icon(
                              Icons.person_pin_circle,
                              color: Colors.blue,
                              size: 36,
                            ),
                          ),
                        for (final s in shelters)
                          // Wrap marker creation in try/catch so one bad marker doesn't break all
                          (() {
                            try {
                              // TEMP: simple icon marker to detect custom widget issues
                              return Marker(
                                point: LatLng(s.latitude, s.longitude),
                                width: 40,
                                height: 40,
                                child: GestureDetector(
                                  onTap: () => _openShelterSheet(s),
                                  child: Icon(
                                    Icons.location_on,
                                    color: Colors.green,
                                    size: 40,
                                  ),
                                ),
                              );
                            } catch (e, st) {
                              debugPrint(
                                'Marker creation failed for shelter ${s.id}: $e\n$st',
                              );
                              // fallback marker so rendering continues
                              return Marker(
                                point: LatLng(s.latitude, s.longitude),
                                width: 40,
                                height: 40,
                                child: const Icon(
                                  Icons.location_on,
                                  color: Colors.grey,
                                  size: 32,
                                ),
                              );
                            }
                          })(),
                      ],
                    ),
                  ],
                ),
              ),

              // loading overlay while shelters load
              if (_loadingShelters)
                const Positioned.fill(
                  child: Center(child: CircularProgressIndicator()),
                ),

              // Map controls (top-left)
              Positioned(
                top: 12,
                left: 12,
                child: MapControlsWidget(
                  mapController: _mapController,
                  currentCenter: center,
                  defaultCenter: _defaultCenter,
                  userLocation: _userLoc,
                ),
              ),

              // locate me and find nearest buttons (bottom-right)
              Positioned(
                right: 12,
                bottom: 12,
                child: Column(
                  children: [
                    FloatingActionButton(
                      heroTag: 'locate_me',
                      mini: true,
                      backgroundColor: const Color(0xFF1E3A8A),
                      onPressed: _locateMe,
                      child: const Icon(Icons.my_location),
                    ),
                    const SizedBox(height: 8),
                    FloatingActionButton(
                      heroTag: 'find_nearest',
                      mini: true,
                      backgroundColor: const Color(0xFF2563EB),
                      onPressed: () => _findNearest(shelters),
                      child: const Icon(Icons.near_me),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ShelterInfoSheet extends StatelessWidget {
  final ShelterModel shelter;
  const _ShelterInfoSheet({required this.shelter, super.key});

  @override
  Widget build(BuildContext context) {
    final available = shelter.available;
    final pct = shelter.capacity > 0
        ? (shelter.occupied / shelter.capacity)
        : 0.0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 12),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              height: 4,
              width: 48,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            shelter.name,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            shelter.address,
            style: GoogleFonts.poppins(color: Colors.grey[700]),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _infoTile('Status', shelter.status),
              const SizedBox(width: 8),
              _infoTile('Capacity', shelter.capacity.toString()),
              const SizedBox(width: 8),
              _infoTile('Occupied', shelter.occupied.toString()),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Available: $available',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            'Occupancy: ${(pct * 100).toStringAsFixed(0)}% (${shelter.occupied}/${shelter.capacity})',
            style: GoogleFonts.poppins(color: Colors.grey[700]),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pushNamed(
                      context,
                      '/shelter_detail',
                      arguments: {
                        'shelterId': shelter.id,
                        'shelterName': shelter.shelterName,
                      },
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E3A8A),
                  ),
                  child: Text(
                    'View Shelter',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _infoTile(String title, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[700]),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
