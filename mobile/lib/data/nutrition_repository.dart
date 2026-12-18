import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/nutrition.dart';
import 'backend_api.dart';

class NutritionRepository {
  NutritionRepository(this._db, this._api);

  final SupabaseClient _db;
  final BackendApi _api;

  /// The last saved plan, read straight from the database (fast, works while the server sleeps).
  Future<MealPlan?> latest(String userId) async {
    final row = await _db
        .from('meal_plans')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : MealPlan.fromMap(row);
  }

  /// Targets + plan from the server. It reuses this week's plan unless [refresh] or the goal changed.
  Future<MealPlan> fetch({required String goal, bool refresh = false}) async =>
      MealPlan.fromMap(await _api.post('/api/nutrition/plan', {'goal': goal, 'refresh': refresh}));
}
