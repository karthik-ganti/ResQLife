import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/call_log.dart';

class CallRepository {
  CallRepository(this._db);

  final SupabaseClient _db;

  /// Calls to me, or about my appointments (newest first). RLS limits rows to these.
  Future<List<CallLog>> history({int limit = 100}) async {
    final rows = await _db
        .from('call_logs')
        .select('*, appointment:appointments(title, scheduled_at)')
        .order('rang_at', ascending: false)
        .limit(limit);
    return rows.map(CallLog.fromMap).toList();
  }

  Future<void> log(CallLog call) => _db.from('call_logs').insert(call.toInsert());

  /// Answer a call the server placed (e.g. a caretaker call).
  Future<void> answer(String id, {required String outcome, String? response, String? speechText}) =>
      _db.from('call_logs').update({'outcome': outcome, 'response': response, 'speech_text': speechText}).eq('id', id);
}
