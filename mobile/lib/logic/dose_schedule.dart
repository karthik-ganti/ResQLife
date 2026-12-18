import '../models/medicine.dart';

enum DoseState { upcoming, due, missed, taken, skipped, snoozed }

/// One dose of one medicine at one time on one day.
class DoseSlot {
  DoseSlot(this.medicine, this.at, this.state);

  final Medicine medicine;
  final DateTime at; // local time
  final DoseState state;

  bool get needsAction => state == DoseState.due || state == DoseState.missed || state == DoseState.snoozed;
}

/// A dose counts as "due" for this long after its time, then as "missed".
const dueWindow = Duration(hours: 1);

/// All dose slots for [day], sorted by time, with their state worked out from [logs].
List<DoseSlot> dosesForDay(List<Medicine> medicines, List<DoseLog> logs, DateTime day, {DateTime? now}) {
  final clock = now ?? DateTime.now();
  final byKey = {for (final l in logs) _key(l.medicineId, l.scheduledAt): l.status};
  final slots = <DoseSlot>[];
  for (final m in medicines) {
    if (m.id == null || !m.takenOn(day)) continue;
    for (final t in m.times) {
      final at = DateTime(day.year, day.month, day.day, t.hour, t.minute);
      final logged = byKey[_key(m.id!, at)];
      slots.add(DoseSlot(m, at, _state(logged, at, clock)));
    }
  }
  slots.sort((a, b) => a.at.compareTo(b.at));
  return slots;
}

DoseState _state(String? logged, DateTime at, DateTime now) {
  switch (logged) {
    case 'taken':
      return DoseState.taken;
    case 'skipped':
      return DoseState.skipped;
    case 'snoozed':
      return DoseState.snoozed;
  }
  if (now.isBefore(at)) return DoseState.upcoming;
  if (now.isBefore(at.add(dueWindow))) return DoseState.due;
  return DoseState.missed;
}

String _key(String medicineId, DateTime at) =>
    '$medicineId|${at.year}-${at.month}-${at.day} ${at.hour}:${at.minute}';

/// Share of doses taken among those whose time has passed (null when there are none yet).
double? adherence(List<DoseSlot> slots) {
  final past = slots.where((s) => s.state != DoseState.upcoming && s.state != DoseState.due).toList();
  if (past.isEmpty) return null;
  return past.where((s) => s.state == DoseState.taken).length / past.length;
}
