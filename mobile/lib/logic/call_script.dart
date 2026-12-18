/// What the reminder call says, and how the patient's spoken reply is understood.
///
/// Kept as plain functions (no plugins) so the wording and the reply rules are unit-tested.
library;

import 'package:intl/intl.dart';

enum CallReply { confirm, callback, none }

/// Locale for text-to-speech and speech recognition.
const callLocales = {'en': 'en-IN', 'te': 'te-IN', 'hi': 'hi-IN'};

String _when(DateTime at, DateTime now, String lang) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final diff = day.difference(today).inDays;
  final time = DateFormat('h:mm a').format(at);
  switch (lang) {
    case 'te':
      final d = diff == 0 ? 'ఈరోజు' : diff == 1 ? 'రేపు' : DateFormat('d MMMM').format(at);
      return '$d $time కి';
    case 'hi':
      final d = diff == 0 ? 'आज' : diff == 1 ? 'कल' : DateFormat('d MMMM').format(at);
      return '$d $time बजे';
    default:
      final d = diff == 0 ? 'today' : diff == 1 ? 'tomorrow' : 'on ${DateFormat('EEEE, d MMMM').format(at)}';
      return '$d at $time';
  }
}

/// The opening message of the call.
String callScript({
  required String language,
  required String firstName,
  required String title,
  required DateTime at,
  String? doctor,
  String? hospital,
  DateTime? now,
}) {
  final when = _when(at, now ?? DateTime.now(), language);
  final withWhom = [
    if (doctor != null && doctor.isNotEmpty) doctor,
    if (hospital != null && hospital.isNotEmpty) hospital,
  ].join(', ');
  final name = firstName.isEmpty ? '' : ' $firstName';
  switch (language) {
    case 'te':
      return 'నమస్కారం$name గారు. ఇది రెస్క్యూలైఫ్ నుండి గుర్తు చేస్తున్నాము. '
          'మీకు $when $title ఉంది${withWhom.isEmpty ? '' : ', $withWhom వద్ద'}. '
          'మీరు వెళ్తారా? అవును అంటే "అవును" అనండి, తర్వాత గుర్తు చేయాలంటే "తర్వాత" అనండి.';
    case 'hi':
      return 'नमस्ते$name जी. यह रेस्क्यूलाइफ से रिमाइंडर कॉल है. '
          'आपका $title $when है${withWhom.isEmpty ? '' : ', $withWhom में'}. '
          'क्या आप जाएंगे? हाँ के लिए "हाँ" कहें, बाद में याद दिलाने के लिए "बाद में" कहें.';
    default:
      return 'Hello$name. This is a reminder call from ResQLife. '
          'You have $title $when${withWhom.isEmpty ? '' : ' with $withWhom'}. '
          'Will you be going? Say "yes" to confirm, or say "later" and I will remind you again.';
  }
}

/// What the assistant says after the reply.
String callReplyMessage(CallReply reply, String language) => switch ((reply, language)) {
      (CallReply.confirm, 'te') => 'ధన్యవాదాలు. జాగ్రత్తగా ఉండండి.',
      (CallReply.confirm, 'hi') => 'धन्यवाद. अपना ध्यान रखें.',
      (CallReply.confirm, _) => 'Thank you. Your visit is confirmed. Take care.',
      (CallReply.callback, 'te') => 'సరే, ఒక గంటలో మళ్ళీ గుర్తు చేస్తాను.',
      (CallReply.callback, 'hi') => 'ठीक है, मैं एक घंटे बाद फिर याद दिलाऊंगा.',
      (CallReply.callback, _) => 'Okay, I will remind you again in one hour.',
      (CallReply.none, 'te') => 'క్షమించండి, అర్థం కాలేదు. దయచేసి కింది బటన్ నొక్కండి.',
      (CallReply.none, 'hi') => 'माफ़ कीजिए, समझ नहीं आया. कृपया नीचे बटन दबाएं.',
      (CallReply.none, _) => 'Sorry, I did not catch that. Please tap a button below.',
    };

// Words checked after lower-casing. "Later" words win over "yes" words, so
// "yes, but call me later" asks for a callback rather than confirming.
const _laterWords = [
  'later', 'call back', 'call me back', 'call again', 'callback', 'remind', 'not now', 'busy', 'cannot', "can't", 'no',
  'tarvata', 'taruvata', 'తర్వాత', 'తరువాత', 'ledu', 'లేదు', 'kaadu', 'కాదు', 'busy ga',
  'baad', 'बाद', 'nahi', 'नहीं', 'नही', 'abhi nahi', 'फिर से',
];
const _yesWords = [
  'yes', 'yeah', 'yep', 'sure', 'ok', 'okay', 'confirm', 'i will', "i'll", 'coming', 'going', 'attend',
  'avunu', 'అవును', 'sare', 'సరే', 'vastanu', 'వస్తాను', 'veltanu', 'వెళ్తాను', 'tappakunda', 'తప్పకుండా',
  'haan', 'han', 'हाँ', 'हां', 'ji', 'जी', 'theek', 'ठीक', 'aaunga', 'आऊंगा', 'आऊँगा', 'जाऊंगा', 'जरूर', 'ज़रूर',
];

bool _hasWord(String text, String word) {
  // Plain English-letter words match whole words only ("no" must not match "know").
  if (RegExp(r'^[a-z ]+$').hasMatch(word)) {
    return RegExp('(^|[^a-z])${RegExp.escape(word)}(\$|[^a-z])').hasMatch(text);
  }
  return text.contains(word);
}

/// Understands the spoken reply in English, Telugu or Hindi (native script or typed in English letters).
CallReply parseCallReply(String spoken) {
  final text = spoken.toLowerCase().replaceAll(RegExp(r'no problem|no issues?|koi baat nahi'), 'ok').trim();
  if (text.isEmpty) return CallReply.none;
  if (_laterWords.any((w) => _hasWord(text, w))) return CallReply.callback;
  if (_yesWords.any((w) => _hasWord(text, w))) return CallReply.confirm;
  return CallReply.none;
}
