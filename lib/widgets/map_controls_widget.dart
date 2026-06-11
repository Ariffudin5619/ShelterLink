import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';

class MapControlsWidget extends StatefulWidget {
  final MapController mapController;
  final LatLng defaultCenter;
  final LatLng? userLocation;
  final LatLng currentCenter;

  const MapControlsWidget({
    required this.mapController,
    required this.currentCenter,
    required this.defaultCenter,
    this.userLocation,
    super.key,
  });

  @override
  State<MapControlsWidget> createState() => _MapControlsWidgetState();
}

class _MapControlsWidgetState extends State<MapControlsWidget> {
  bool _hoverZoomIn = false;
  bool _hoverZoomOut = false;
  bool _hoverRecenter = false;

  double get _currentZoom => (widget.mapController.camera?.zoom ?? 12.0);

  void _zoomIn() {
    final newZoom = (_currentZoom + 1).clamp(0.0, 22.0);
    widget.mapController.move(widget.currentCenter, newZoom);
  }

  void _zoomOut() {
    final newZoom = (_currentZoom - 1).clamp(0.0, 22.0);
    widget.mapController.move(widget.currentCenter, newZoom);
  }

  void _recenter() {
    final target = widget.userLocation ?? widget.defaultCenter;
    final currentZoom = _currentZoom;
    widget.mapController.move(target, currentZoom);
  }

  Widget _button(
    IconData icon,
    VoidCallback onTap, {
    required bool hover,
    required void Function(bool) onHover,
  }) {
    return MouseRegion(
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(vertical: 6),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(hover ? 0.14 : 0.06),
                blurRadius: hover ? 10 : 6,
              ),
            ],
          ),
          child: Icon(icon, color: const Color(0xFF1E3A8A)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.95),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _button(
              Icons.add,
              _zoomIn,
              hover: _hoverZoomIn,
              onHover: (v) => setState(() => _hoverZoomIn = v),
            ),
            _button(
              Icons.remove,
              _zoomOut,
              hover: _hoverZoomOut,
              onHover: (v) => setState(() => _hoverZoomOut = v),
            ),
            _button(
              Icons.my_location,
              _recenter,
              hover: _hoverRecenter,
              onHover: (v) => setState(() => _hoverRecenter = v),
            ),
          ],
        ),
      ),
    );
  }
}
