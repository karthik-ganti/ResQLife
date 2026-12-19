import 'package:flutter_test/flutter_test.dart';
import 'package:resqlife/models/nutrition.dart';

void main() {
  final reply = {
    'targets': {'calories_kcal': 1650.0, 'protein_g': 70, 'bmi': 28.04, 'goal': 'lose', 'water_ml': null,
        'notes': ['Diabetes: avoid added sugar.']},
    'plan': {
      'days': [
        {'day': 'Monday', 'date': '2026-12-21', 'total_kcal': 1600,
          'meals': {'breakfast': {'items': 'Ragi dosa', 'kcal': 280}, 'lunch': {'items': '2 rotis + dal', 'kcal': 520},
            'snack': {'items': 'Sprouts', 'kcal': '150'}, 'dinner': {'items': 'Khichdi'}, 'junk': {'items': 'x'}}},
        {'day': 'Tuesday', 'date': '2026-12-22', 'meals': {'lunch': 'not a map'}},
        'garbage',
      ],
      'tips': ['Walk daily'],
      'allergies_checked': ['peanut', 'tree_nut'],
    },
    'source': 'ai',
    'provider': 'gemini',
    'cautions': [{'medicine': 'Glycomet', 'advice': 'Avoid alcohol.'}],
    'valid_until': '2026-12-27',
  };

  test('parses the API reply and tolerates bad entries', () {
    final plan = MealPlan.fromMap(reply);
    expect(plan.targets.calories, 1650);
    expect(plan.targets.waterMl, isNull);
    expect(plan.targets.goal, 'lose');
    expect(plan.days, hasLength(2));
    expect(plan.days.first.meals.keys, ['breakfast', 'lunch', 'snack', 'dinner']);
    expect(plan.days.first.meals['snack']!.kcal, 150);
    expect(plan.days.first.meals['dinner']!.kcal, isNull);
    expect(plan.days[1].meals, isEmpty);
    expect(plan.byAi, isTrue);
    expect(plan.cautions.single.medicine, 'Glycomet');
    expect(plan.validUntil, DateTime(2026, 12, 27));
    expect(plan.allergiesChecked, ['peanut', 'tree nut']);
  });

  test('opens on today when the plan covers it', () {
    final plan = MealPlan.fromMap(reply);
    expect(plan.todayIndex(DateTime(2026, 12, 22, 9)), 1);
    expect(plan.todayIndex(DateTime(2027, 1, 5)), 0);
  });

  test('a database row without cautions still parses', () {
    final plan = MealPlan.fromMap({'targets': {}, 'plan': {}, 'source': 'rules', 'valid_until': '2026-12-27'});
    expect(plan.days, isEmpty);
    expect(plan.cautions, isEmpty);
    expect(plan.byAi, isFalse);
  });
}
