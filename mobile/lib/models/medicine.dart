import 'package:flutter/material.dart';

const medicineForms = {
  'tablet': 'Tablet',
  'capsule': 'Capsule',
  'syrup': 'Syrup',
  'injection': 'Injection',
  'drops': 'Drops',
  'inhaler': 'Inhaler',
  'other': 'Other',
};

/// ISO weekdays, same numbering as Dart's DateTime.weekday and the `days_of_week` column.
const weekdayShort = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};

class Medicine {
  Medicine({
    this.id,
    required this.userId,
    required this.name,
    this.composition,
    this.dosage,
    this.form = 'tablet',
    this.instructions,
    this.times = const [],
    this.daysOfWeek = const [1, 2, 3, 4, 5, 6, 7],
    DateTime? startDate,
    this.endDate,
    this.stockCount,
    this.refillThreshold,
    this.expiryDate,
    this.prescribedBy,
    this.source = 'manual',
    this.active = true,
  }) : startDate = startDate ?? DateUtils.dateOnly(DateTime.now());

  final String? id;
  final String userId;
  String name;
  String? composition;
  String? dosage;
  String form;
  String? instructions;
  List<TimeOfDay> times;
  List<int> daysOfWeek;
  DateTime startDate;
  DateTime? endDate;
  int? stockCount;
  int? refillThreshold;
  DateTime? expiryDate;
  String? prescribedBy;
  String source;
  bool active;

  bool get everyDay => daysOfWeek.length == 7;
  bool get lowStock => stockCount != null && refillThreshold != null && stockCount! <= refillThreshold!;

  /// Expired, or expiring within [days] days.
  bool expiresWithin(int days, {DateTime? today}) {
    if (expiryDate == null) return false;
    final t = DateUtils.dateOnly(today ?? DateTime.now());
    return !expiryDate!.isAfter(t.add(Duration(days: days)));
  }

  /// Whether doses are due on [day] (ignores the time of day).
  bool takenOn(DateTime day) {
    final d = DateUtils.dateOnly(day);
    if (!active) return false;
    if (d.isBefore(startDate)) return false;
    if (endDate != null && d.isAfter(endDate!)) return false;
    return daysOfWeek.contains(d.weekday);
  }

  String get scheduleLabel {
    final t = times.map(formatTime).join(', ');
    final days = everyDay ? 'every day' : daysOfWeek.map((d) => weekdayShort[d]).join(' ');
    return t.isEmpty ? 'No reminder times' : '$t · $days';
  }

  factory Medicine.fromMap(Map<String, dynamic> m) => Medicine(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        name: m['name'] as String,
        composition: m['composition'] as String?,
        dosage: m['dosage'] as String?,
        form: (m['form'] as String?) ?? 'tablet',
        instructions: m['instructions'] as String?,
        times: ((m['times'] as List?) ?? const []).map((t) => parseTime(t as String)).toList()
          ..sort(compareTimes),
        daysOfWeek: List<int>.from((m['days_of_week'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7])..sort(),
        startDate: DateTime.parse(m['start_date'] as String),
        endDate: m['end_date'] == null ? null : DateTime.parse(m['end_date'] as String),
        stockCount: m['stock_count'] as int?,
        refillThreshold: m['refill_threshold'] as int?,
        expiryDate: m['expiry_date'] == null ? null : DateTime.parse(m['expiry_date'] as String),
        prescribedBy: m['prescribed_by'] as String?,
        source: (m['source'] as String?) ?? 'manual',
        active: (m['active'] as bool?) ?? true,
      );

  Map<String, dynamic> toMap() => {
        'user_id': userId,
        'name': name.trim(),
        'composition': _blankToNull(composition),
        'dosage': _blankToNull(dosage),
        'form': form,
        'instructions': _blankToNull(instructions),
        'times': times.map(timeToDb).toList(),
        'days_of_week': daysOfWeek,
        'start_date': dateToDb(startDate),
        'end_date': endDate == null ? null : dateToDb(endDate!),
        'stock_count': stockCount,
        'refill_threshold': refillThreshold,
        'expiry_date': expiryDate == null ? null : dateToDb(expiryDate!),
        'prescribed_by': _blankToNull(prescribedBy),
        'source': source,
        'active': active,
      };
}

class DoseLog {
  DoseLog({required this.medicineId, required this.scheduledAt, required this.status});

  final String medicineId;
  final DateTime scheduledAt; // local time
  final String status; // taken | skipped | snoozed | missed

  factory DoseLog.fromMap(Map<String, dynamic> m) => DoseLog(
        medicineId: m['medicine_id'] as String,
        scheduledAt: DateTime.parse(m['scheduled_at'] as String).toLocal(),
        status: m['status'] as String,
      );
}

String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

String dateToDb(DateTime d) => d.toIso8601String().substring(0, 10);

String timeToDb(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}';

TimeOfDay parseTime(String s) {
  final parts = s.split(':');
  return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
}

int compareTimes(TimeOfDay a, TimeOfDay b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

String formatTime(TimeOfDay t) {
  final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
  return '$h:${_two(t.minute)} ${t.period == DayPeriod.am ? 'AM' : 'PM'}';
}

String _two(int n) => n.toString().padLeft(2, '0');
