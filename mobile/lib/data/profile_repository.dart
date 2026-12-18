import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/profile.dart';

class ProfileRepository {
  ProfileRepository(this._db);

  final SupabaseClient _db;

  Future<Profile?> fetch(String userId) async {
    final row = await _db.from('profiles').select().eq('id', userId).maybeSingle();
    return row == null ? null : Profile.fromMap(row);
  }

  Future<void> save(Profile profile) async {
    await _db.from('profiles').update(profile.toUpdateMap()).eq('id', profile.id);
  }

  Future<List<EmergencyContact>> contacts(String userId) async {
    final rows = await _db.from('emergency_contacts').select().eq('user_id', userId).order('created_at');
    return rows.map(EmergencyContact.fromMap).toList();
  }

  /// Replaces the user's whole contact list (the form edits them together).
  Future<void> replaceContacts(String userId, List<EmergencyContact> contacts) async {
    await _db.from('emergency_contacts').delete().eq('user_id', userId);
    if (contacts.isNotEmpty) {
      await _db.from('emergency_contacts').insert(contacts.map((c) => c.toInsertMap(userId)).toList());
    }
  }
}
