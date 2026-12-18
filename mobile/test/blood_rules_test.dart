import 'package:flutter_test/flutter_test.dart';

import 'package:resqlife/logic/blood_rules.dart';
import 'package:resqlife/models/profile.dart';

void main() {
  test('O- is the universal donor and AB+ the universal recipient', () {
    expect(canGiveTo('O-').toSet(), bloodGroups.toSet());
    expect(compatibleDonors['AB+']!.toSet(), bloodGroups.toSet());
    expect(canGiveTo('AB+'), ['AB+']);
  });

  test('a recipient never receives incompatible groups', () {
    expect(compatibleDonors['A+'], isNot(contains('B+')));
    expect(compatibleDonors['O+'], isNot(contains('A+')));
    expect(compatibleDonors['B-'], ['B-', 'O-']);
  });

  test('every group has a compatibility rule', () {
    for (final g in bloodGroups) {
      expect(compatibleDonors[g], contains(g), reason: g);
    }
  });

  group('donorEligibility', () {
    final today = DateTime(2026, 12, 18);

    test('eligible adult', () {
      final e = donorEligibility(age: 25, weightKg: 60, sex: 'male', lastDonation: null, today: today);
      expect(e.eligible, isTrue);
    });

    test('age and weight limits', () {
      expect(donorEligibility(age: 17, weightKg: 60, sex: 'male', lastDonation: null, today: today).eligible, isFalse);
      expect(donorEligibility(age: 66, weightKg: 60, sex: 'male', lastDonation: null, today: today).eligible, isFalse);
      expect(donorEligibility(age: 30, weightKg: 44, sex: 'female', lastDonation: null, today: today).eligible,
          isFalse);
    });

    test('90-day gap for men, 120 for women', () {
      final last = DateTime(2026, 10, 1);
      final man = donorEligibility(age: 30, weightKg: 70, sex: 'male', lastDonation: last, today: today);
      final woman = donorEligibility(age: 30, weightKg: 60, sex: 'female', lastDonation: last, today: today);
      expect(man.nextEligibleDate, DateTime(2026, 12, 30));
      expect(woman.nextEligibleDate, DateTime(2027, 1, 29));
      expect(man.eligible, isFalse);
      expect(woman.eligible, isFalse);
      final later = donorEligibility(age: 30, weightKg: 70, sex: 'male', lastDonation: last, today: DateTime(2026, 12, 30));
      expect(later.eligible, isTrue);
    });
  });
}
