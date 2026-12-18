import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/blood.dart';
import '../models/medicine.dart' show dateToDb;

class BloodRepository {
  BloodRepository(this._db);

  final SupabaseClient _db;

  // ---- Donor side ----

  Future<Donor?> donor(String userId) async {
    final row = await _db.from('donors').select().eq('user_id', userId).maybeSingle();
    return row == null ? null : Donor.fromMap(row);
  }

  Future<void> saveDonor(Donor d) => _db.from('donors').upsert({
        'user_id': d.userId,
        'available': d.available,
        'last_donation_date': d.lastDonationDate == null ? null : dateToDb(d.lastDonationDate!),
        'lat': d.lat,
        'lng': d.lng,
        'location_updated_at': d.lat == null ? null : DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');

  Future<void> leaveDonorList(String userId) => _db.from('donors').delete().eq('user_id', userId);

  /// Requests this donor was asked to help with (newest first).
  Future<List<DonorResponse>> incoming(String userId) async {
    final rows = await _db
        .from('donor_responses')
        .select('*, blood_requests(*)')
        .eq('donor_id', userId)
        .order('created_at', ascending: false);
    return rows.map(DonorResponse.fromMap).toList();
  }

  Future<void> respond(String responseId, String status) => _db
      .from('donor_responses')
      .update({'status': status, 'responded_at': DateTime.now().toUtc().toIso8601String()}).eq('id', responseId);

  // ---- Requester side ----

  Future<BloodRequest> createRequest(BloodRequest r) async {
    final row = await _db.from('blood_requests').insert(r.toMap()).select().single();
    return BloodRequest.fromMap(row);
  }

  Future<List<BloodRequest>> myRequests(String userId) async {
    final rows =
        await _db.from('blood_requests').select().eq('requester_id', userId).order('created_at', ascending: false);
    return rows.map(BloodRequest.fromMap).toList();
  }

  Future<void> setStatus(String requestId, String status) =>
      _db.from('blood_requests').update({'status': status}).eq('id', requestId);

  /// Eligible compatible donors near the request, nearest first (database function).
  Future<List<DonorMatch>> matches(String requestId, {double radiusKm = 25}) async {
    final rows = await _db.rpc('match_donors', params: {'p_request_id': requestId, 'p_radius_km': radiusKm});
    return (rows as List).map((r) => DonorMatch.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// Asks the matched donors; they see the request in their "Donate" tab.
  Future<void> notify(String requestId, List<String> donorIds) async {
    if (donorIds.isEmpty) return;
    await _db.from('donor_responses').upsert(
      [for (final id in donorIds) {'request_id': requestId, 'donor_id': id}],
      onConflict: 'request_id,donor_id',
      ignoreDuplicates: true,
    );
  }

  Future<List<DonorResponse>> responses(String requestId) async {
    final rows = await _db.from('donor_responses').select().eq('request_id', requestId);
    return rows.map(DonorResponse.fromMap).toList();
  }

  /// Name and phone of donors who accepted (shared only after they accept).
  Future<List<DonorContact>> acceptedContacts(String requestId) async {
    final rows = await _db.rpc('accepted_donor_contacts', params: {'p_request_id': requestId});
    return (rows as List).map((r) => DonorContact.fromMap(r as Map<String, dynamic>)).toList();
  }
}
