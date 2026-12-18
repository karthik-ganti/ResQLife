import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../app_state.dart';
import '../../logic/call_script.dart';
import '../../models/appointment.dart';
import '../../models/call_log.dart';
import '../../services/reminders.dart';

enum _Phase { loading, speaking, listening, buttons, done, missing }

/// The reminder "call": the assistant speaks the reminder, listens for yes / later, and logs the result.
/// Free: on-device text-to-speech and speech recognition, no telephony.
class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.state, required this.appointmentId, this.attempt = 1});

  final AppState state;
  final String appointmentId;
  final int attempt;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _tts = FlutterTts();
  final _speech = SpeechToText();
  Appointment? _appt;
  _Phase _phase = _Phase.loading;
  String _script = '';
  String _heard = '';
  String? _reply;
  bool _speechReady = false;
  bool _finished = false;
  int _listenTries = 0;
  final _started = DateTime.now();

  String get _lang => widget.state.profile?.preferredLanguage ?? 'en';

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _tts.stop();
    _speech.cancel();
    super.dispose();
  }

  Future<void> _say(String text) async {
    try {
      await _tts.speak(text);
    } catch (_) {
      // No speech engine: the text is on screen anyway.
    }
  }

  Future<void> _run() async {
    final appt = await widget.state.appointments!.get(widget.appointmentId).catchError((_) => null);
    if (!mounted) return;
    if (appt == null || !appt.isOpen) {
      setState(() => _phase = _Phase.missing);
      return;
    }
    final first = (widget.state.profile?.fullName ?? '').trim().split(' ').first;
    _appt = appt;
    _script = callScript(
      language: _lang,
      firstName: first,
      title: appt.title,
      at: appt.scheduledAt,
      doctor: appt.doctorName,
      hospital: appt.hospital,
    );
    setState(() => _phase = _Phase.speaking);
    try {
      await _tts.setLanguage(callLocales[_lang] ?? 'en-IN');
      await _tts.setSpeechRate(0.45);
      await _tts.awaitSpeakCompletion(true);
    } catch (_) {}
    _speechReady = await _speech.initialize(onStatus: _onSpeechStatus, onError: (_) => _noAnswer()).catchError((_) => false);
    await _say(_script);
    if (!mounted || _finished) return;
    _listen();
  }

  void _listen() {
    if (!_speechReady) {
      setState(() => _phase = _Phase.buttons);
      return;
    }
    _listenTries++;
    setState(() {
      _phase = _Phase.listening;
      _heard = '';
    });
    _speech.listen(
      onResult: (r) {
        if (!mounted || _finished) return;
        setState(() => _heard = r.recognizedWords);
        if (r.finalResult) _understand(r.recognizedWords);
      },
      listenOptions: SpeechListenOptions(
        localeId: (callLocales[_lang] ?? 'en-IN').replaceAll('-', '_'),
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
      ),
    );
  }

  void _onSpeechStatus(String status) {
    // "done" without a final result: nothing was heard.
    if (status == 'done' && mounted && _phase == _Phase.listening && !_finished) {
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (mounted && _phase == _Phase.listening && !_finished) _noAnswer();
      });
    }
  }

  Future<void> _noAnswer() async {
    if (!mounted || _finished || _phase != _Phase.listening) return;
    if (_heard.isNotEmpty) return _understand(_heard);
    setState(() => _phase = _Phase.buttons);
    await _say(callReplyMessage(CallReply.none, _lang));
  }

  Future<void> _understand(String words) async {
    final reply = parseCallReply(words);
    if (reply == CallReply.none) {
      if (_listenTries < 2) {
        await _say(callReplyMessage(CallReply.none, _lang).split('.').first);
        if (mounted && !_finished) _listen();
      } else {
        setState(() => _phase = _Phase.buttons);
      }
      return;
    }
    await _finish(reply, spoken: words);
  }

  Future<void> _finish(CallReply reply, {String? spoken, bool quiet = false}) async {
    if (_finished) return;
    _finished = true;
    _speech.cancel();
    final appt = _appt!;
    setState(() {
      _phase = _Phase.done;
      _reply = callReplyMessage(reply, _lang);
    });
    if (quiet) {
      await _tts.stop();
    } else {
      unawaited(_say(_reply!));
    }

    final state = widget.state;
    try {
      await state.calls!.log(CallLog(
        appointmentId: appt.id!,
        userId: state.userId,
        calledUserId: state.userId,
        attempt: widget.attempt,
        script: _script,
        rangAt: _started,
        outcome: 'answered',
        response: reply.name,
        speechText: spoken,
      ));
      if (reply == CallReply.confirm) {
        await state.appointments!.setStatus(appt.id!, 'confirmed');
      } else if (reply == CallReply.callback) {
        await state.appointments!.setStatus(appt.id!, 'callback_requested');
        await Reminders.instance.scheduleCallRetry(appt, attempt: widget.attempt + 1);
      }
    } catch (e) {
      if (mounted) setState(() => _reply = '${_reply ?? ''}\n(Could not save: $e)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appt = _appt;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xFF1B1F24),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const SizedBox(height: 24),
            CircleAvatar(
              radius: 48,
              backgroundColor: scheme.primary,
              child: Icon(_phase == _Phase.listening ? Icons.mic : Icons.support_agent, size: 48, color: Colors.white),
            ),
            const SizedBox(height: 16),
            const Text('ResQLife assistant', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_statusText(), style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 24),
            if (appt != null)
              Card(
                child: ListTile(
                  leading: Icon(appt.kind == 'checkup' ? Icons.event_repeat : Icons.local_hospital),
                  title: Text(appt.title),
                  subtitle: Text([
                    DateFormat('EEE d MMM, h:mm a').format(appt.scheduledAt),
                    if ((appt.doctorName ?? '').isNotEmpty) appt.doctorName!,
                    if ((appt.hospital ?? '').isNotEmpty) appt.hospital!,
                  ].join(' · ')),
                ),
              ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  _phase == _Phase.done ? (_reply ?? '') : _script,
                  style: const TextStyle(color: Colors.white, fontSize: 18, height: 1.4),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            if (_phase == _Phase.listening)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(_heard.isEmpty ? 'Listening…' : '“$_heard”',
                    style: const TextStyle(color: Colors.white70, fontSize: 16)),
              ),
            if (_phase == _Phase.missing)
              const Text('This appointment is no longer scheduled.', style: TextStyle(color: Colors.white)),
            if (_phase == _Phase.speaking || _phase == _Phase.listening || _phase == _Phase.buttons) ...[
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700, minimumSize: const Size(0, 56)),
                    onPressed: () => _finish(CallReply.confirm),
                    icon: const Icon(Icons.check),
                    label: const Text("Yes, I'll go"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800, minimumSize: const Size(0, 56)),
                    onPressed: () => _finish(CallReply.callback),
                    icon: const Icon(Icons.schedule),
                    label: const Text('Remind later'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
            ],
            FloatingActionButton(
              heroTag: 'end-call',
              backgroundColor: Colors.red,
              onPressed: () async {
                if (!_finished && _appt != null) await _finish(CallReply.none, quiet: true);
                if (context.mounted) context.go('/');
              },
              child: const Icon(Icons.call_end, color: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  String _statusText() => switch (_phase) {
        _Phase.loading => 'Connecting…',
        _Phase.speaking => 'Speaking',
        _Phase.listening => 'Listening — say "yes" or "later"',
        _Phase.buttons => 'Tap your answer',
        _Phase.done => 'Call finished',
        _Phase.missing => 'Nothing to remind',
      };
}
