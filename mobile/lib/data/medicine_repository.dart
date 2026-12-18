import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/medicine.dart';

class MedicineRepository {
  MedicineRepository(this._db);

  final SupabaseClient _db;

  Future<List<Medicine>> list(String userId) async {
    final rows = await _db.from('medicines').select().eq('user_id', userId).order('created_at');
    return rows.map(Medicine.fromMap).toList();
  }

  Future<Medicine> save(Medicine m) async {
    final row = m.id == null
        ? await _db.from('medicines').insert(m.toMap()).select().single()
        : await _db.from('medicines').update(m.toMap()).eq('id', m.id!).select().single();
    return Medicine.fromMap(row);
  }

  Future<void> delete(String id) => _db.from('medicines').delete().eq('id', id);

  Future<List<DoseLog>> logsBetween(String userId, DateTime from, DateTime to) async {
    final rows = await _db
        .from('dose_logs')
        .select('medicine_id, scheduled_at, status')
        .eq('user_id', userId)
        .gte('scheduled_at', from.toUtc().toIso8601String())
        .lt('scheduled_at', to.toUtc().toIso8601String());
    return rows.map(DoseLog.fromMap).toList();
  }

  /// Records what happened to a dose. Marking a dose taken also lowers the stock count.
  Future<void> logDose(Medicine m, DateTime scheduledAt, String status) async {
    final previous = await _db
        .from('dose_logs')
        .select('status')
        .eq('medicine_id', m.id!)
        .eq('scheduled_at', scheduledAt.toUtc().toIso8601String())
        .maybeSingle();
    final wasTaken = previous?['status'] == 'taken';
    await _db.from('dose_logs').upsert({
      'medicine_id': m.id,
      'user_id': m.userId,
      'scheduled_at': scheduledAt.toUtc().toIso8601String(),
      'status': status,
      'logged_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'medicine_id,scheduled_at');
    final isTaken = status == 'taken';
    if (m.stockCount == null || isTaken == wasTaken) return;
    // Taken now: one less in stock. Was taken, now changed: put it back.
    final updated = isTaken ? m.stockCount! - 1 : m.stockCount! + 1;
    if (updated < 0) return;
    m.stockCount = updated;
    await _db.from('medicines').update({'stock_count': updated}).eq('id', m.id!);
  }
}
