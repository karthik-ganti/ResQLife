import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens the dialer with [number] filled in (the user presses call). Free: uses the phone's own SIM.
Future<bool> dial(String number) => launchUrl(Uri(scheme: 'tel', path: number.replaceAll(' ', '')));

/// Opens the SMS app with recipients and message filled in. Sent from the user's own SIM.
Future<bool> composeSms(List<String> numbers, String body) {
  final cleaned = numbers.map((n) => n.replaceAll(' ', '')).where((n) => n.isNotEmpty).toList();
  // Android messaging apps separate recipients with ';', iOS with ','.
  final separator = defaultTargetPlatform == TargetPlatform.iOS ? ',' : ';';
  final uri = Uri.parse('sms:${cleaned.join(separator)}?body=${Uri.encodeComponent(body)}');
  return launchUrl(uri);
}

/// Opens Google Maps (or the browser) with directions to a point.
Future<bool> openDirections(double lat, double lng) => launchUrl(
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
      mode: LaunchMode.externalApplication,
    );

const emergencyNumber = '108';
