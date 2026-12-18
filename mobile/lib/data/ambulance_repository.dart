import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ambulance.dart';

class AmbulanceRepository {
  AmbulanceRepository(this._db);

  final SupabaseClient _db;

  // ---- Patient side ----

  Future<List<NearbyAmbulance>> nearest(double lat, double lng, {double radiusKm = 30}) async {
    final rows = await _db.rpc('nearest_ambulances', params: {'p_lat': lat, 'p_lng': lng, 'p_radius_km': radiusKm});
    return (rows as List).map((r) => NearbyAmbulance.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<AmbulanceRequest> request({required String userId, required double lat, required double lng,
      String? address, String? notes}) async {
    final row = await _db
        .from('ambulance_requests')
        .insert({'requester_id': userId, 'lat': lat, 'lng': lng, 'pickup_address': address, 'notes': notes})
        .select()
        .single();
    return AmbulanceRequest.fromMap(row);
  }

  Future<AmbulanceRequest?> myActiveRequest(String userId) async {
    final row = await _db
        .from('ambulance_requests')
        .select()
        .eq('requester_id', userId)
        .not('status', 'in', '(completed,cancelled)')
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : AmbulanceRequest.fromMap(row);
  }

  /// Live updates of one request (status changes as the driver moves it along).
  Stream<AmbulanceRequest?> watchRequest(String id) => _db
      .from('ambulance_requests')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((rows) => rows.isEmpty ? null : AmbulanceRequest.fromMap(rows.first));

  /// Live position of the assigned ambulance.
  Stream<Ambulance?> watchAmbulance(String id) => _db
      .from('ambulances')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((rows) => rows.isEmpty ? null : Ambulance.fromMap(rows.first));

  Future<PersonContact?> driverContact(String requestId) async {
    final rows = await _db.rpc('assigned_driver_contact', params: {'p_request_id': requestId}) as List;
    if (rows.isEmpty) return null;
    final m = rows.first as Map<String, dynamic>;
    return PersonContact((m['full_name'] as String?) ?? 'Driver', m['phone'] as String?, m['vehicle_number'] as String?);
  }

  Future<void> cancel(String requestId) =>
      _db.from('ambulance_requests').update({'status': 'cancelled'}).eq('id', requestId);

  // ---- Driver side ----

  Future<Ambulance?> myAmbulance(String driverId) async {
    final row = await _db.from('ambulances').select().eq('driver_id', driverId).maybeSingle();
    return row == null ? null : Ambulance.fromMap(row);
  }

  Future<Ambulance> register(String driverId, String vehicleNumber, String type) async {
    final row = await _db
        .from('ambulances')
        .insert({'driver_id': driverId, 'vehicle_number': vehicleNumber.trim().toUpperCase(), 'ambulance_type': type})
        .select()
        .single();
    return Ambulance.fromMap(row);
  }

  Future<void> setStatus(String ambulanceId, String status) =>
      _db.from('ambulances').update({'status': status}).eq('id', ambulanceId);

  Future<void> updateLocation(String ambulanceId, double lat, double lng) => _db.from('ambulances').update(
      {'lat': lat, 'lng': lng, 'location_updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', ambulanceId);

  /// Open requests no driver has taken yet, live.
  Stream<List<AmbulanceRequest>> watchOpenRequests() => _db
      .from('ambulance_requests')
      .stream(primaryKey: ['id'])
      .eq('status', 'requested')
      .map((rows) => rows.where((r) => r['ambulance_id'] == null).map(AmbulanceRequest.fromMap).toList());

  Future<AmbulanceRequest?> myCurrentJob(String ambulanceId) async {
    final row = await _db
        .from('ambulance_requests')
        .select()
        .eq('ambulance_id', ambulanceId)
        .inFilter('status', ['accepted', 'en_route', 'arrived'])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : AmbulanceRequest.fromMap(row);
  }

  /// Takes an open request. Returns false if another driver got it first.
  Future<bool> accept(String requestId, String ambulanceId) async {
    final rows = await _db
        .from('ambulance_requests')
        .update({'ambulance_id': ambulanceId, 'status': 'accepted'})
        .eq('id', requestId)
        .eq('status', 'requested')
        .isFilter('ambulance_id', null)
        .select();
    if (rows.isEmpty) return false;
    await setStatus(ambulanceId, 'busy');
    return true;
  }

  Future<void> advance(String requestId, String status) =>
      _db.from('ambulance_requests').update({'status': status}).eq('id', requestId);

  Future<PersonContact?> patientContact(String requestId) async {
    final rows = await _db.rpc('assigned_requester_contact', params: {'p_request_id': requestId}) as List;
    if (rows.isEmpty) return null;
    final m = rows.first as Map<String, dynamic>;
    return PersonContact((m['full_name'] as String?) ?? 'Patient', m['phone'] as String?);
  }
}
