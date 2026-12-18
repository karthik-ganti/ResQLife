/// One reminder call: who was called, whether they answered, and what they said.
class CallLog {
  CallLog({
    this.id,
    required this.appointmentId,
    required this.userId,
    required this.calledUserId,
    this.attempt = 1,
    this.script,
    DateTime? rangAt,
    this.outcome,
    this.response,
    this.speechText,
    this.appointmentTitle,
    this.appointmentAt,
  }) : rangAt = rangAt ?? DateTime.now();

  final String? id;
  final String appointmentId;
  final String userId; // the patient
  final String calledUserId; // patient or caretaker
  final int attempt;
  final String? script;
  final DateTime rangAt;
  final String? outcome; // answered | missed | declined
  final String? response; // confirm | callback | none
  final String? speechText;
  final String? appointmentTitle;
  final DateTime? appointmentAt;

  bool get toCaretaker => userId != calledUserId;

  factory CallLog.fromMap(Map<String, dynamic> m) {
    final appt = m['appointment'] as Map<String, dynamic>?;
    return CallLog(
      id: m['id'] as String?,
      appointmentId: m['appointment_id'] as String,
      userId: m['user_id'] as String,
      calledUserId: m['called_user_id'] as String,
      attempt: (m['attempt'] as num?)?.toInt() ?? 1,
      script: m['script'] as String?,
      rangAt: DateTime.parse(m['rang_at'] as String).toLocal(),
      outcome: m['outcome'] as String?,
      response: m['response'] as String?,
      speechText: m['speech_text'] as String?,
      appointmentTitle: appt?['title'] as String?,
      appointmentAt: appt?['scheduled_at'] == null ? null : DateTime.parse(appt!['scheduled_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toInsert() => {
        'appointment_id': appointmentId,
        'user_id': userId,
        'called_user_id': calledUserId,
        'attempt': attempt,
        'script': script,
        'rang_at': rangAt.toUtc().toIso8601String(),
        'outcome': outcome,
        'response': response,
        'speech_text': speechText,
      };
}
