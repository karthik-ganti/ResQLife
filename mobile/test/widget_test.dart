import 'package:flutter_test/flutter_test.dart';

import 'package:resqlife/app_state.dart';
import 'package:resqlife/main.dart';
import 'package:resqlife/models/profile.dart';
import 'package:resqlife/modules.dart';

void main() {
  testWidgets('without Supabase keys the app shows the setup screen', (tester) async {
    await tester.pumpWidget(ResQLifeApp(state: AppState()));
    await tester.pumpAndSettle();
    expect(find.text('ResQLife is not configured yet'), findsOneWidget);
  });

  test('profile round-trips through the database map', () {
    final p = Profile.fromMap({
      'id': 'u1',
      'full_name': 'Test User',
      'date_of_birth': '2000-01-31',
      'blood_group': 'O+',
      'height_cm': 170,
      'weight_kg': 65.5,
      'conditions': ['diabetes'],
      'allergies': ['penicillin'],
      'onboarded': true,
    });
    final m = p.toUpdateMap();
    expect(m['date_of_birth'], '2000-01-31');
    expect(m['weight_kg'], 65.5);
    expect(m['conditions'], ['diabetes']);
    expect(p.age, greaterThanOrEqualTo(26));
  });

  test('every module has a unique key', () {
    final keys = [...appModules, sosModule].map((m) => m.key).toList();
    expect(keys.toSet().length, keys.length);
  });
}
