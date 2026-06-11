import 'package:geocoding/geocoding.dart';
import 'package:flutter/foundation.dart';

class LocationService {
  /// Reverse geocode coordinates to a human-readable address string.
  /// Returns 'Address unavailable' on failure.
  static Future<String> getAddressFromLatLng(double lat, double lng) async {
    final comps = await getPlacemarkComponents(lat, lng);
    if (comps == null) return 'Address unavailable';
    final parts = <String>[];
    if (comps['name']?.isNotEmpty ?? false) parts.add(comps['name']!);
    if (comps['street']?.isNotEmpty ?? false) parts.add(comps['street']!);
    if (comps['subLocality']?.isNotEmpty ?? false)
      parts.add(comps['subLocality']!);
    if (comps['locality']?.isNotEmpty ?? false) parts.add(comps['locality']!);
    if (comps['administrativeArea']?.isNotEmpty ?? false)
      parts.add(comps['administrativeArea']!);
    if (comps['country']?.isNotEmpty ?? false) parts.add(comps['country']!);
    final joined = parts.join(', ');
    return joined.isNotEmpty ? joined : 'Address unavailable';
  }

  /// Return address components as a map, or null if not available.
  static Future<Map<String, String>?> getPlacemarkComponents(
    double lat,
    double lng,
  ) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lng);
      if (placemarks.isEmpty) return null;
      final p = placemarks.first;
      return {
        'name': p.name ?? '',
        'street': p.street ?? '',
        'subLocality': p.subLocality ?? '',
        'locality': p.locality ?? '',
        'administrativeArea': p.administrativeArea ?? '',
        'postalCode': p.postalCode ?? '',
        'country': p.country ?? '',
      };
    } catch (e) {
      debugPrint('LocationService: getPlacemarkComponents failed: $e');
      return null;
    }
  }
}
