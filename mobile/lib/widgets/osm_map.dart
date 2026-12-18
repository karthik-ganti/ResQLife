import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

class MapPin {
  const MapPin(this.lat, this.lng, this.icon, this.color, {this.label});

  final double lat;
  final double lng;
  final IconData icon;
  final Color color;
  final String? label;
}

/// A free OpenStreetMap view with pins. (OSM's tile policy asks for the attribution shown.)
class OsmMap extends StatelessWidget {
  const OsmMap({super.key, required this.center, this.pins = const [], this.zoom = 14, this.height = 260});

  final MapPin center;
  final List<MapPin> pins;
  final double zoom;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: FlutterMap(
            options: MapOptions(initialCenter: LatLng(center.lat, center.lng), initialZoom: zoom),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.resqlife.app',
              ),
              MarkerLayer(markers: [
                for (final p in [center, ...pins])
                  Marker(
                    point: LatLng(p.lat, p.lng),
                    width: 44,
                    height: 44,
                    child: Tooltip(
                      message: p.label ?? '',
                      child: Icon(p.icon, color: p.color, size: 36),
                    ),
                  ),
              ]),
              SimpleAttributionWidget(
                source: const Text('OpenStreetMap contributors'),
                onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
              ),
            ],
          ),
        ),
      );
}
