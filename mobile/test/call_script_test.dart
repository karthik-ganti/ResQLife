import 'package:flutter_test/flutter_test.dart';
import 'package:resqlife/logic/call_script.dart';

void main() {
  final now = DateTime(2026, 12, 18, 19, 0);

  test('script names the visit, day and place', () {
    final en = callScript(language: 'en', firstName: 'Lakshmi', title: 'Eye checkup',
        at: DateTime(2026, 12, 19, 10, 30), doctor: 'Dr. Rao', hospital: 'GSL Hospital', now: now);
    expect(en, contains('Hello Lakshmi'));
    expect(en, contains('Eye checkup tomorrow at 10:30 AM with Dr. Rao, GSL Hospital'));
    final te = callScript(language: 'te', firstName: '', title: 'Eye checkup', at: DateTime(2026, 12, 18, 21), now: now);
    expect(te, contains('ఈరోజు'));
    final hi = callScript(language: 'hi', firstName: 'Ravi', title: 'BP checkup', at: DateTime(2026, 12, 25, 9), now: now);
    expect(hi, contains('नमस्ते Ravi'));
    expect(hi, contains('25 December'));
  });

  test('understands yes in three languages', () {
    for (final s in ['Yes', 'yeah sure', 'okay I will come', 'avunu', 'అవును వస్తాను', 'haan ji', 'हाँ', 'no problem']) {
      expect(parseCallReply(s), CallReply.confirm, reason: s);
    }
  });

  test('understands later, and later wins over yes', () {
    for (final s in ['later', 'call me back', 'yes but remind me later', 'తర్వాత', 'baad mein', 'अभी नहीं', 'no']) {
      expect(parseCallReply(s), CallReply.callback, reason: s);
    }
  });

  test('whole words only, and silence is none', () {
    expect(parseCallReply('I know'), CallReply.none); // "no" inside "know"
    expect(parseCallReply('what?'), CallReply.none);
    expect(parseCallReply('   '), CallReply.none);
  });

  test('every reply has a message in every language', () {
    for (final lang in ['en', 'te', 'hi']) {
      for (final r in CallReply.values) {
        expect(callReplyMessage(r, lang), isNotEmpty);
      }
    }
  });
}
