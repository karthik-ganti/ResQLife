/// Daily targets and a 7-day meal plan, as returned by /api/nutrition/plan and stored in meal_plans.
library;

const goals = {'lose': 'Lose weight', 'maintain': 'Stay the same', 'gain': 'Gain weight'};
const mealSlots = {'breakfast': 'Breakfast', 'lunch': 'Lunch', 'snack': 'Evening snack', 'dinner': 'Dinner'};

num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');

class NutritionTargets {
  NutritionTargets(this.raw);

  final Map<String, dynamic> raw;

  int get calories => (_num(raw['calories_kcal']) ?? 0).round();
  int get protein => (_num(raw['protein_g']) ?? 0).round();
  int get carbs => (_num(raw['carbs_g']) ?? 0).round();
  int get fat => (_num(raw['fat_g']) ?? 0).round();
  int get fibre => (_num(raw['fibre_g']) ?? 0).round();
  int get sodiumMax => (_num(raw['sodium_mg_max']) ?? 0).round();
  int get sugarMax => (_num(raw['added_sugar_g_max']) ?? 0).round();
  int? get waterMl => _num(raw['water_ml'])?.round();
  double? get bmi => _num(raw['bmi'])?.toDouble();
  String get bmiCategory => (raw['bmi_category'] as String?) ?? '';
  String get goal => (raw['goal'] as String?) ?? 'maintain';
  List<String> get notes => [for (final n in (raw['notes'] as List? ?? const [])) '$n'];
  String get disclaimer => (raw['disclaimer'] as String?) ?? '';
}

class Meal {
  Meal(this.items, this.kcal);

  final String items;
  final int? kcal;
}

class PlanDay {
  PlanDay(this.day, this.date, this.meals, this.totalKcal);

  final String day;
  final DateTime? date;
  final Map<String, Meal> meals;
  final int? totalKcal;

  factory PlanDay.fromMap(Map<String, dynamic> m) {
    final meals = <String, Meal>{};
    final raw = (m['meals'] as Map?) ?? const {};
    for (final slot in mealSlots.keys) {
      final meal = raw[slot];
      if (meal is Map && meal['items'] is String) {
        meals[slot] = Meal(meal['items'] as String, _num(meal['kcal'])?.round());
      }
    }
    return PlanDay(
      (m['day'] as String?) ?? '',
      DateTime.tryParse('${m['date'] ?? ''}'),
      meals,
      _num(m['total_kcal'])?.round(),
    );
  }
}

class Caution {
  Caution(this.medicine, this.advice);

  final String medicine;
  final String advice;
}

class MealPlan {
  MealPlan({
    required this.targets,
    required this.days,
    required this.tips,
    required this.source,
    this.provider,
    this.cautions = const [],
    this.validUntil,
    this.allergiesChecked = const [],
  });

  final NutritionTargets targets;
  final List<PlanDay> days;
  final List<String> tips;
  final String source; // ai | rules
  final String? provider;
  final List<Caution> cautions;
  final DateTime? validUntil;

  /// Allergies the server checked every meal against (labels like "peanut", "milk").
  final List<String> allergiesChecked;

  bool get byAi => source == 'ai';

  /// From the API reply, or a meal_plans row (which has no cautions).
  factory MealPlan.fromMap(Map<String, dynamic> m) {
    final plan = (m['plan'] as Map?)?.cast<String, dynamic>() ?? const {};
    return MealPlan(
      targets: NutritionTargets((m['targets'] as Map?)?.cast<String, dynamic>() ?? {}),
      days: [
        for (final d in (plan['days'] as List? ?? const []))
          if (d is Map) PlanDay.fromMap(d.cast<String, dynamic>()),
      ],
      tips: [for (final t in (plan['tips'] as List? ?? const [])) '$t'],
      source: (m['source'] as String?) ?? 'rules',
      provider: m['provider'] as String?,
      cautions: [
        for (final c in (m['cautions'] as List? ?? const []))
          if (c is Map) Caution('${c['medicine']}', '${c['advice']}'),
      ],
      validUntil: DateTime.tryParse('${m['valid_until'] ?? ''}'),
      allergiesChecked: [for (final a in (plan['allergies_checked'] as List? ?? const [])) '$a'.replaceAll('_', ' ')],
    );
  }

  /// Index of today's day in the plan, or 0.
  int todayIndex([DateTime? now]) {
    final t = now ?? DateTime.now();
    final i = days.indexWhere((d) => d.date != null && d.date!.year == t.year && d.date!.month == t.month && d.date!.day == t.day);
    return i < 0 ? 0 : i;
  }
}
