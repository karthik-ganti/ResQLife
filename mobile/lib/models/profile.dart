const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Must match KNOWN_CONDITIONS in backend/app/services/nutrition.py.
const knownConditions = {
  'diabetes': 'Diabetes',
  'hypertension': 'High BP',
  'high_cholesterol': 'High cholesterol',
  'heart_disease': 'Heart disease',
  'kidney_disease': 'Kidney disease',
  'thyroid': 'Thyroid',
  'pregnancy': 'Pregnancy',
  'anemia': 'Anaemia',
};

const activityLevels = {
  'sedentary': 'Sedentary (little exercise)',
  'light': 'Light (1-3 days/week)',
  'moderate': 'Moderate (3-5 days/week)',
  'active': 'Active (6-7 days/week)',
  'very_active': 'Very active (physical job)',
};

const dietTypes = {'veg': 'Vegetarian', 'non_veg': 'Non-vegetarian', 'eggetarian': 'Eggetarian', 'vegan': 'Vegan'};

const languages = {'en': 'English', 'te': 'తెలుగు (Telugu)', 'hi': 'हिन्दी (Hindi)'};

class Profile {
  Profile({
    required this.id,
    this.fullName = '',
    this.phone,
    this.role = 'user',
    this.dateOfBirth,
    this.sex,
    this.bloodGroup,
    this.heightCm,
    this.weightKg,
    this.activityLevel,
    this.dietType,
    this.conditions = const [],
    this.allergies = const [],
    this.preferredLanguage = 'en',
    this.aiConsent = false,
    this.onboarded = false,
  });

  final String id;
  String fullName;
  String? phone;
  String role; // user | driver | admin
  DateTime? dateOfBirth;
  String? sex;
  String? bloodGroup;
  double? heightCm;
  double? weightKg;
  String? activityLevel;
  String? dietType;
  List<String> conditions;
  List<String> allergies;
  String preferredLanguage;
  bool aiConsent;
  bool onboarded;

  int? get age {
    final dob = dateOfBirth;
    if (dob == null) return null;
    final now = DateTime.now();
    var years = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) years--;
    return years;
  }

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        fullName: (m['full_name'] as String?) ?? '',
        phone: m['phone'] as String?,
        role: (m['role'] as String?) ?? 'user',
        dateOfBirth: m['date_of_birth'] == null ? null : DateTime.parse(m['date_of_birth'] as String),
        sex: m['sex'] as String?,
        bloodGroup: m['blood_group'] as String?,
        heightCm: (m['height_cm'] as num?)?.toDouble(),
        weightKg: (m['weight_kg'] as num?)?.toDouble(),
        activityLevel: m['activity_level'] as String?,
        dietType: m['diet_type'] as String?,
        conditions: List<String>.from((m['conditions'] as List?) ?? const []),
        allergies: List<String>.from((m['allergies'] as List?) ?? const []),
        preferredLanguage: (m['preferred_language'] as String?) ?? 'en',
        aiConsent: (m['ai_consent'] as bool?) ?? false,
        onboarded: (m['onboarded'] as bool?) ?? false,
      );

  /// Columns the user may edit. `role` is limited to user/driver here; admin is granted in the DB.
  Map<String, dynamic> toUpdateMap() => {
        'full_name': fullName.trim(),
        'phone': phone?.trim(),
        'role': role == 'admin' ? 'admin' : role,
        'date_of_birth': dateOfBirth?.toIso8601String().substring(0, 10),
        'sex': sex,
        'blood_group': bloodGroup,
        'height_cm': heightCm,
        'weight_kg': weightKg,
        'activity_level': activityLevel,
        'diet_type': dietType,
        'conditions': conditions,
        'allergies': allergies,
        'preferred_language': preferredLanguage,
        'ai_consent': aiConsent,
        'onboarded': onboarded,
      };
}

class EmergencyContact {
  EmergencyContact({this.id, required this.name, required this.phone, this.relation});

  final String? id;
  final String name;
  final String phone;
  final String? relation;

  factory EmergencyContact.fromMap(Map<String, dynamic> m) => EmergencyContact(
        id: m['id'] as String?,
        name: m['name'] as String,
        phone: m['phone'] as String,
        relation: m['relation'] as String?,
      );

  Map<String, dynamic> toInsertMap(String userId) =>
      {'user_id': userId, 'name': name.trim(), 'phone': phone.trim(), 'relation': relation?.trim()};
}
