import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_state.dart';
import '../../models/medicine.dart';
import '../../models/report.dart';
import '../../widgets/form_helpers.dart';

/// One record: preview, AI summary with flagged values, and medicines read from prescriptions.
class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({super.key, required this.state, required this.report});

  final AppState state;
  final Report report;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  String? _url;
  String? _summary;
  List<ReportValue> _values = [];
  List<ExtractedMedicine> _medicines = [];
  bool _analysing = false;

  Report get r => widget.report;

  @override
  void initState() {
    super.initState();
    _summary = r.aiSummary;
    _loadFile();
    _loadValues();
  }

  Future<void> _loadFile() async {
    try {
      final url = await widget.state.reports!.fileUrl(r);
      if (mounted) setState(() => _url = url);
    } catch (_) {}
  }

  Future<void> _loadValues() async {
    try {
      final values = await widget.state.reports!.values(r.id);
      if (mounted) setState(() => _values = values);
    } catch (_) {}
  }

  Future<void> _analyse() async {
    if (widget.state.profile?.aiConsent != true) {
      final ok = await confirm(
        context,
        'Use AI to read this record?',
        'The file is sent to a free AI service (Google Gemini) to read it, including anything printed on it, '
            'such as your name. Google may use it to improve its products. You can turn AI off in your profile.',
        action: 'Allow and read',
      );
      if (!ok) return;
      final p = widget.state.profile!..aiConsent = true;
      await widget.state.repo!.save(p);
    }
    setState(() => _analysing = true);
    try {
      final result = await widget.state.reports!.analyze(r.id);
      if (!mounted) return;
      setState(() {
        _summary = result.summary;
        _values = result.values;
        _medicines = result.medicines;
      });
    } catch (e) {
      if (mounted) showSnack(context, '$e');
    } finally {
      if (mounted) setState(() => _analysing = false);
    }
  }

  Future<void> _addMedicine(ExtractedMedicine e) async {
    // Spread the doses across the day; the user checks and edits before saving.
    const slots = {
      1: [TimeOfDay(hour: 9, minute: 0)],
      2: [TimeOfDay(hour: 9, minute: 0), TimeOfDay(hour: 21, minute: 0)],
      3: [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 14, minute: 0), TimeOfDay(hour: 21, minute: 0)],
      4: [
        TimeOfDay(hour: 7, minute: 0),
        TimeOfDay(hour: 12, minute: 0),
        TimeOfDay(hour: 17, minute: 0),
        TimeOfDay(hour: 22, minute: 0)
      ],
    };
    final today = DateUtils.dateOnly(DateTime.now());
    final m = Medicine(
      userId: widget.state.userId,
      name: e.name,
      dosage: e.dosage,
      instructions: e.instructions,
      times: slots[e.timesPerDay] ?? const [TimeOfDay(hour: 9, minute: 0)],
      startDate: today,
      endDate: e.durationDays == null ? null : today.add(Duration(days: e.durationDays! - 1)),
      source: 'prescription',
    );
    final saved = await context.push<bool>('/medicines/edit', extra: m);
    if (saved == true && mounted) showSnack(context, '${e.name} added with reminders');
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Delete "${r.title}"?', 'The file and its AI summary will be removed.')) return;
    try {
      await widget.state.reports!.delete(r);
      if (mounted) context.pop(true);
    } catch (e) {
      if (mounted) showSnack(context, 'Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(r.title),
        actions: [IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: _delete)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${reportTypes[r.reportType] ?? r.reportType} · ${dateLabel.format(r.reportDate ?? r.createdAt)}',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          if (_url == null)
            const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
          else if (r.isImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(_url!, fit: BoxFit.contain, height: 320,
                  errorBuilder: (_, _, _) => const Text('Could not load the image')),
            )
          else
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(_url!), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('Open PDF'),
            ),
          const SizedBox(height: 20),
          Row(children: [
            Text('AI summary', style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: _analysing ? null : _analyse,
              icon: _analysing
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome),
              label: Text(_analysing ? 'Reading…' : (_summary == null ? 'Read with AI' : 'Read again')),
            ),
          ]),
          const SizedBox(height: 8),
          Text(_summary ?? 'Not read yet. Tap "Read with AI" for a plain-language summary and the test values.'),
          if (_values.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Test values', style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            for (final v in _values) _valueTile(v),
          ],
          if (_medicines.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Medicines on this prescription', style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const Text('Check each one against the prescription before adding it.'),
            const SizedBox(height: 4),
            for (final m in _medicines)
              Card(
                margin: const EdgeInsets.only(top: 8),
                child: ListTile(
                  leading: const Icon(Icons.medication),
                  title: Text(m.name),
                  subtitle: Text([
                    if (m.dosage != null) m.dosage!,
                    if (m.timesPerDay != null) '${m.timesPerDay}× a day',
                    if (m.durationDays != null) 'for ${m.durationDays} days',
                    if (m.instructions != null) m.instructions!,
                  ].join(' · ')),
                  trailing: TextButton(onPressed: () => _addMedicine(m), child: const Text('Add')),
                ),
              ),
          ],
          const SizedBox(height: 24),
          Text(
            'AI summaries can be wrong. Always confirm with your doctor.',
            style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _valueTile(ReportValue v) {
    final color = switch (v.flag) {
      'high' => Colors.red,
      'low' => Colors.orange,
      'normal' => Colors.green,
      _ => Colors.grey,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        v.flag == 'high' ? Icons.arrow_upward : (v.flag == 'low' ? Icons.arrow_downward : Icons.check),
        color: color,
      ),
      title: Text(v.testName),
      subtitle: v.range == null ? null : Text('Normal: ${v.range} ${v.unit ?? ''}'),
      trailing: Text('${v.display} ${v.unit ?? ''}',
          style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }
}
