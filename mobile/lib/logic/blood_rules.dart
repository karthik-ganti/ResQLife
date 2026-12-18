/// Blood donation rules. Must match compatible_donor_groups() and match_donors() in the SQL migration.
library;

/// Donor groups whose red cells a recipient of [recipient] can receive.
const compatibleDonors = <String, List<String>>{
  'O-': ['O-'],
  'O+': ['O+', 'O-'],
  'A-': ['A-', 'O-'],
  'A+': ['A+', 'A-', 'O+', 'O-'],
  'B-': ['B-', 'O-'],
  'B+': ['B+', 'B-', 'O+', 'O-'],
  'AB-': ['AB-', 'A-', 'B-', 'O-'],
  'AB+': ['AB+', 'AB-', 'A+', 'A-', 'B+', 'B-', 'O+', 'O-'],
};

/// Recipient groups a donor of [donor] can give to.
List<String> canGiveTo(String donor) =>
    [for (final e in compatibleDonors.entries) if (e.value.contains(donor)) e.key];

/// Minimum gap between whole-blood donations (India, NBTC): 90 days for men, 120 for women.
int donationGapDays(String? sex) => sex == 'male' ? 90 : 120;

class Eligibility {
  const Eligibility(this.eligible, this.reasons, this.nextEligibleDate);

  final bool eligible;
  final List<String> reasons;
  final DateTime? nextEligibleDate;
}

Eligibility donorEligibility({
  required int? age,
  required double? weightKg,
  required String? sex,
  required DateTime? lastDonation,
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  final reasons = <String>[];
  if (age == null) {
    reasons.add('Add your date of birth to your profile.');
  } else if (age < 18 || age > 65) {
    reasons.add('Donors must be 18 to 65 years old.');
  }
  if (weightKg == null) {
    reasons.add('Add your weight to your profile.');
  } else if (weightKg < 45) {
    reasons.add('Donors must weigh at least 45 kg.');
  }
  DateTime? next;
  if (lastDonation != null) {
    next = DateTime(lastDonation.year, lastDonation.month, lastDonation.day + donationGapDays(sex));
    if (next.isAfter(DateTime(now.year, now.month, now.day))) {
      reasons.add('You can donate again from ${next.day}/${next.month}/${next.year}.');
    }
  }
  return Eligibility(reasons.isEmpty, reasons, next);
}
