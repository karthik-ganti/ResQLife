import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_state.dart';
import '../../models/report.dart';
import '../../widgets/form_helpers.dart';

/// The health records vault: lab reports, prescriptions, scans, stored privately.
class RecordsScreen extends StatefulWidget {
  const RecordsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  List<Report> _reports = [];
  String? _filter;
  bool _loading = true;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _reports = await widget.state.reports!.list(widget.state.userId);
    } catch (e) {
      _error = 'Could not load records: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _add() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!kIsWeb)
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Choose a photo'),
            onTap: () => Navigator.pop(context, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: const Text('Choose a PDF'),
            onTap: () => Navigator.pop(context, 'pdf'),
          ),
        ]),
      ),
    );
    if (source == null) return;

    Uint8List? bytes;
    String extension = 'jpg';
    String mime = 'image/jpeg';
    String suggestedTitle = '';
    if (source == 'pdf') {
      final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
      final file = picked?.files.single;
      bytes = file?.bytes;
      extension = 'pdf';
      mime = 'application/pdf';
      suggestedTitle = (file?.name ?? '').replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    } else {
      final image = await ImagePicker().pickImage(
        source: source == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2200,
        imageQuality: 85,
      );
      bytes = await image?.readAsBytes();
    }
    if (bytes == null || !mounted) return;
    if (bytes.lengthInBytes > 10 * 1024 * 1024) {
      return showSnack(context, 'That file is over 10 MB. Please choose a smaller one.');
    }

    final details = await showDialog<_ReportDetails>(
      context: context,
      builder: (_) => _DetailsDialog(suggestedTitle: suggestedTitle),
    );
    if (details == null) return;

    setState(() => _uploading = true);
    try {
      final report = await widget.state.reports!.upload(
        userId: widget.state.userId,
        bytes: bytes,
        extension: extension,
        mimeType: mime,
        title: details.title,
        reportType: details.type,
        reportDate: details.date,
      );
      await _load();
      if (mounted) context.push('/records/view', extra: report).then((_) => _load());
    } catch (e) {
      if (mounted) showSnack(context, 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _filter == null ? _reports : _reports.where((r) => r.reportType == _filter).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Health records')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploading ? null : _add,
        icon: _uploading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.upload_file),
        label: Text(_uploading ? 'Uploading…' : 'Add record'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: _filter == null,
                            onSelected: (_) => setState(() => _filter = null),
                          ),
                          for (final e in reportTypes.entries)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: ChoiceChip(
                                label: Text(e.value),
                                selected: _filter == e.key,
                                onSelected: (_) => setState(() => _filter = e.key),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      if (shown.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Text(
                            'No records yet. Add a lab report, prescription or scan: it is stored privately '
                            'and only you can open it.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      for (final r in shown)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(child: Icon(r.isPdf ? Icons.picture_as_pdf : Icons.image)),
                            title: Text(r.title),
                            subtitle: Text([
                              reportTypes[r.reportType] ?? r.reportType,
                              dateLabel.format(r.reportDate ?? r.createdAt),
                              if (r.aiStatus == 'done') 'AI summary ready',
                            ].join(' · ')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push('/records/view', extra: r).then((_) => _load()),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _ReportDetails {
  _ReportDetails(this.title, this.type, this.date);

  final String title;
  final String type;
  final DateTime? date;
}

class _DetailsDialog extends StatefulWidget {
  const _DetailsDialog({required this.suggestedTitle});

  final String suggestedTitle;

  @override
  State<_DetailsDialog> createState() => _DetailsDialogState();
}

class _DetailsDialogState extends State<_DetailsDialog> {
  late final _title = TextEditingController(text: widget.suggestedTitle);
  String _type = 'lab';
  DateTime? _date = DateTime.now();

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('About this record'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Title', hintText: 'Blood sugar test'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final e in reportTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => _type = v ?? 'lab'),
            ),
            const SizedBox(height: 12),
            DateField(label: 'Report date', value: _date, clearable: true, onChanged: (d) => setState(() => _date = d)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final title = _title.text.trim().isEmpty ? reportTypes[_type]! : _title.text.trim();
              Navigator.pop(context, _ReportDetails(title, _type, _date));
            },
            child: const Text('Upload'),
          ),
        ],
      );
}
