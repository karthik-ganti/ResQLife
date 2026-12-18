import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationException implements Exception {
  LocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LatLngPoint {
  const LatLngPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  String get mapsLink => 'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
}

/// Current GPS position, asking for permission when needed.
Future<LatLngPoint> currentLocation({Duration timeout = const Duration(seconds: 15)}) async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationException('Location is turned off. Please turn on GPS.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied) {
    throw LocationException('Location permission was denied.');
  }
  if (permission == LocationPermission.deniedForever) {
    throw LocationException('Location permission is blocked. Allow it in the phone settings for ResQLife.');
  }
  try {
    final p = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: timeout),
    );
    return LatLngPoint(p.latitude, p.longitude);
  } catch (_) {
    // Indoors the GPS can time out; the last known fix is better than nothing in an emergency.
    if (!kIsWeb) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return LatLngPoint(last.latitude, last.longitude);
    }
    throw LocationException('Could not get your location. Move near a window and try again.');
  }
}

/// Straight-line distance in km.
double distanceKm(LatLngPoint a, LatLngPoint b) =>
    Geolocator.distanceBetween(a.lat, a.lng, b.lat, b.lng) / 1000;
