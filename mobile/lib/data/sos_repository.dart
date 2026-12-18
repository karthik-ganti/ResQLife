import 'package:supabase_flutter/supabase_flutter.dart';

class SosEvent {
  SosEvent({required this.id, required this.createdAt, this.lat, this.lng, required this.status});

  final String id;
  final DateTime createdAt;
  final double? lat;
  final double? lng;
  final String status; // active | resolved

  factory SosEvent.fromMap(Map<String, dynamic> m) => SosEvent(
        id: m['id'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        status: m['status'] as String,
      );
}

class SosRepository {
  SosRepository(this._db);

  final SupabaseClient _db;

  Future<SosEvent> create({required String userId, double? lat, double? lng, String? message}) async {
    final row = await _db
        .from('sos_events')
        .insert({'user_id': userId, 'lat': lat, 'lng': lng, 'message': message})
        .select('id, created_at, lat, lng, status')
        .single();
    return SosEvent.fromMap(row);
  }

  Future<SosEvent?> active(String userId) async {
    final row = await _db
        .from('sos_events')
        .select('id, created_at, lat, lng, status')
        .eq('user_id', userId)
        .eq('status', 'active')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : SosEvent.fromMap(row);
  }

  Future<void> resolve(String id) => _db
      .from('sos_events')
      .update({'status': 'resolved', 'resolved_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
}
