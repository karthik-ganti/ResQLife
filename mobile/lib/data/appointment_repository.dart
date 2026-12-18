import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/appointment.dart';

class AppointmentRepository {
  AppointmentRepository(this._db);

  final SupabaseClient _db;

  Future<List<Appointment>> list(String userId) async {
    final rows = await _db.from('appointments').select().eq('user_id', userId).order('scheduled_at');
    return rows.map(Appointment.fromMap).toList();
  }

  Future<Appointment> save(Appointment a) async {
    final row = a.id == null
        ? await _db.from('appointments').insert(a.toMap()).select().single()
        : await _db.from('appointments').update(a.toMap()).eq('id', a.id!).select().single();
    return Appointment.fromMap(row);
  }

  Future<Appointment?> get(String id) async {
    final row = await _db.from('appointments').select().eq('id', id).maybeSingle();
    return row == null ? null : Appointment.fromMap(row);
  }

  /// confirmed | callback_requested, after a reminder call.
  Future<void> setStatus(String id, String status) =>
      _db.from('appointments').update({'status': status}).eq('id', id);

  Future<void> delete(String id) => _db.from('appointments').delete().eq('id', id);

  /// Marks a visit done. For repeating checkups, books the next one and returns it.
  Future<Appointment?> complete(Appointment a) async {
    a.status = 'completed';
    await save(a);
    if (!a.repeats || a.nextOccurrence() == null) return null;
    return save(a.copyForNext());
  }
}
