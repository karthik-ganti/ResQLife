import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:resqlife/logic/dose_schedule.dart';
import 'package:resqlife/models/appointment.dart';
import 'package:resqlife/models/medicine.dart';
import 'package:resqlife/services/reminders.dart';

Medicine med({String id = 'm1', List<TimeOfDay>? times, List<int>? days, DateTime? start, DateTime? end}) =>
    Medicine(
      id: id,
      userId: 'u1',
      name: 'Dolo 650',
      times: times ?? const [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 20, minute: 0)],
      daysOfWeek: days ?? const [1, 2, 3, 4, 5, 6, 7],
      startDate: start ?? DateTime(2026, 1, 1),
      endDate: end,
    );

void main() {
  // Friday 18 Dec 2026
  final day = DateTime(2026, 12, 18);

  group('dosesForDay', () {
    test('works out upcoming, due, missed and logged states', () {
      final now = DateTime(2026, 12, 18, 8, 30);
      final slots = dosesForDay([med()], [], day, now: now);
      expect(slots.map((s) => s.state), [DoseState.due, DoseState.upcoming]);

      final later = DateTime(2026, 12, 18, 21, 30);
      final logs = [DoseLog(medicineId: 'm1', scheduledAt: DateTime(2026, 12, 18, 8), status: 'taken')];
      expect(dosesForDay([med()], logs, day, now: later).map((s) => s.state),
          [DoseState.taken, DoseState.missed]);
    });

    test('respects weekdays and the start/end dates', () {
      expect(dosesForDay([med(days: [1])], [], day), isEmpty); // Monday only; 18 Dec is a Friday
      expect(dosesForDay([med(days: [5])], [], day), hasLength(2));
      expect(dosesForDay([med(start: DateTime(2026, 12, 19))], [], day), isEmpty);
      expect(dosesForDay([med(end: DateTime(2026, 12, 17))], [], day), isEmpty);
    });

    test('sorts doses of several medicines by time', () {
      final a = med(id: 'a', times: const [TimeOfDay(hour: 21, minute: 0)]);
      final b = med(id: 'b', times: const [TimeOfDay(hour: 7, minute: 30)]);
      expect(dosesForDay([a, b], [], day).map((s) => s.medicine.id), ['b', 'a']);
    });
  });

  test('adherence counts only doses whose time has passed', () {
    final now = DateTime(2026, 12, 18, 21, 30);
    final logs = [DoseLog(medicineId: 'm1', scheduledAt: DateTime(2026, 12, 18, 8), status: 'taken')];
    expect(adherence(dosesForDay([med()], logs, day, now: now)), 0.5);
    expect(adherence(dosesForDay([med()], [], day, now: DateTime(2026, 12, 18, 6))), isNull);
  });

  test('medicine stock and expiry warnings', () {
    final m = med()
      ..stockCount = 3
      ..refillThreshold = 5
      ..expiryDate = DateTime(2027, 1, 5);
    expect(m.lowStock, isTrue);
    expect(m.expiresWithin(30, today: day), isTrue);
    expect(m.expiresWithin(10, today: day), isFalse);
  });

  test('medicine converts to and from database rows', () {
    final row = {
      ...med().toMap(),
      'id': 'm1',
      'times': ['20:00:00', '08:00:00'],
    };
    final back = Medicine.fromMap(row);
    expect(back.times.map(timeToDb), ['08:00', '20:00']);
    expect(back.startDate, DateTime(2026, 1, 1));
    expect(formatTime(const TimeOfDay(hour: 0, minute: 5)), '12:05 AM');
    expect(formatTime(const TimeOfDay(hour: 13, minute: 0)), '1:00 PM');
  });

  test('monthly checkups roll over safely at month ends', () {
    expect(addMonths(DateTime(2027, 1, 31, 10), 1), DateTime(2027, 2, 28, 10));
    expect(addMonths(DateTime(2026, 12, 15, 9, 30), 1), DateTime(2027, 1, 15, 9, 30));
    final a = Appointment(userId: 'u', title: 'Sugar test', scheduledAt: DateTime(2027, 1, 1), repeatRule: 'custom',
        repeatIntervalDays: 90);
    expect(a.nextOccurrence(), DateTime(2027, 4, 1));
    expect(Appointment(userId: 'u', title: 'x', scheduledAt: day).nextOccurrence(), isNull);
  });

  test('notification ids are stable and positive', () {
    expect(notificationId('med|m1|8:0|0'), notificationId('med|m1|8:0|0'));
    expect(notificationId('med|m1|8:0|0'), isNot(notificationId('med|m1|20:0|0')));
    expect(notificationId('anything'), inInclusiveRange(0, 0x7fffffff));
  });
}
