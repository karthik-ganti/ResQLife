import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../app_state.dart';
import '../../data/catalog_repository.dart';
import '../../logic/ocr_candidates.dart';
import '../../models/medicine.dart';
import '../../services/ocr.dart';
import '../../widgets/form_helpers.dart';

/// Below this name similarity the phone's reading is treated as unsure and AI reading is offered.
const _goodMatch = 0.45;

/// Identify a medicine from a photo of its strip or box, or by typing its name.
class IdentifyScreen extends StatefulWidget {
  const IdentifyScreen({super.key, required this.state});

  final AppState state;

  @override
  State<IdentifyScreen> createState() => _IdentifyScreenState();
}

class _IdentifyScreenState extends State<IdentifyScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  Uint8List? _photo;
  String? _photoPath;
  List<String> _readLines = [];
  AiRead? _aiRead;
  List<CatalogMedicine> _matches = [];
  String? _status;
  String? _error;
  bool _busy = false;
  bool _searched = false;

  CatalogRepository get _catalog => widget.state.catalog!;
  bool get _aiAllowed => widget.state.profile?.aiConsent == true;
  // An ingredient-only match is the right drug but maybe not the right brand, so it counts as unsure.
  bool get _unsure => _matches.isEmpty || _matches.first.score < _goodMatch || _matches.first.byIngredient;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    _search.clear();
    setState(() {
      _photo = bytes;
      _photoPath = file.path;
      _readLines = [];
      _aiRead = null;
      _matches = [];
      _error = null;
      _searched = true;
    });
    if (ocrAvailable) {
      await _readOnPhone();
    } else if (_aiAllowed) {
      await _readWithAi();
    }
  }

  Future<void> _readOnPhone() async {
    setState(() {
      _busy = true;
      _status = 'Reading the pack…';
    });
    try {
      final lines = await readTextLines(_photoPath!);
      _readLines = nameCandidates(lines);
      _status = 'Looking it up…';
      if (mounted) setState(() {});
      _matches = await _catalog.match(_readLines);
    } catch (e) {
      _error = 'Could not read the photo: $e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = null;
      });
    }
  }

  Future<void> _readWithAi() async {
    setState(() {
      _busy = true;
      _status = 'AI is reading the pack… (up to a minute the first time)';
      _error = null;
    });
    try {
      final (read, matches) = await _catalog.identifyWithAi(_photo!);
      _aiRead = read;
      if (matches.isNotEmpty || _matches.isEmpty) _matches = matches;
      if (!read.isPack) _error = 'This does not look like a medicine strip or box. Photograph the side with the name.';
    } catch (e) {
      _error = '$e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = null;
      });
    }
  }

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (q.trim().length < 3) return;
      try {
        final results = await _catalog.search(q);
        if (!mounted || _search.text != q) return;
        setState(() {
          _photo = null;
          _aiRead = null;
          _readLines = [];
          _matches = results;
          _searched = true;
          _error = null;
        });
      } catch (e) {
        if (mounted) setState(() => _error = 'Search failed: $e');
      }
    });
  }

  Future<void> _add({CatalogMedicine? product}) async {
    final read = _aiRead;
    final name = product?.name ??
        [read?.brandName, read?.strength].whereType<String>().join(' ').trim();
    if (name.isEmpty) return;
    final m = Medicine(
      userId: widget.state.userId,
      name: name,
      composition: product?.composition ?? read?.composition,
      form: product?.form ?? (medicineForms.containsKey(read?.form) ? read!.form! : 'tablet'),
      expiryDate: read?.expiry,
      source: _photo != null ? 'image' : 'manual',
    );
    final saved = await context.push<bool>('/medicines/edit', extra: m);
    if (saved == true && mounted) showSnack(context, '$name added to your medicines');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Identify medicine')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Photograph the strip or box on the side where the name is printed. '
                    'Loose tablets cannot be identified from a photo.'),
                const SizedBox(height: 12),
                Row(children: [
                  if (!kIsWeb) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Gallery'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Or type the name or ingredient',
              hintText: 'e.g. Dolo 650 or Paracetamol',
            ),
          ),
          const SizedBox(height: 12),
          if (_photo != null) _photoCard(),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Expanded(child: Text(_status!)),
              ]),
            ),
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(leading: const Icon(Icons.error_outline), title: Text(_error!)),
            ),
          if (_aiRead != null && _aiRead!.isPack) _aiReadCard(),
          if (!_busy && _photo != null && _unsure && _aiRead == null) _askAiCard(),
          if (!_busy && _searched && _matches.isEmpty && _status == null && _aiRead == null && _photo == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No match in the medicine list. Check the spelling, or add it yourself from Medicines.'),
            ),
          for (final m in _matches) _MatchCard(product: m, onAdd: () => _add(product: m)),
          if (_matches.isNotEmpty || _aiRead != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Always compare the name and strength with the pack. Ask your pharmacist or doctor if unsure. '
                'Information is general and not a prescription.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _photoCard() => Card(
        clipBehavior: Clip.antiAlias,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Image.memory(_photo!, width: 110, height: 110, fit: BoxFit.cover),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _readLines.isEmpty
                  ? Text(ocrAvailable || _busy ? '' : 'Text reading on the phone is available in the Android app.',
                      style: Theme.of(context).textTheme.bodySmall)
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Read on your phone', style: Theme.of(context).textTheme.labelMedium),
                      const SizedBox(height: 4),
                      Wrap(spacing: 4, runSpacing: 4, children: [
                        for (final l in _readLines.take(5))
                          Chip(label: Text(l), visualDensity: VisualDensity.compact),
                      ]),
                    ]),
            ),
          ),
        ]),
      );

  Widget _askAiCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_matches.isEmpty ? 'Could not find this medicine' : 'Not sure this is right?',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(_aiAllowed
                ? 'The AI can read the photo more carefully. Only the photo is sent.'
                : 'Turn on AI features in your profile to let the AI read the photo, or type the name above.'),
            const SizedBox(height: 12),
            _aiAllowed
                ? FilledButton.tonalIcon(
                    onPressed: _readWithAi,
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Ask AI to read it'),
                  )
                : OutlinedButton(onPressed: () => context.push('/profile'), child: const Text('Open profile')),
          ]),
        ),
      );

  Widget _aiReadCard() {
    final r = _aiRead!;
    final expiry = r.expiry;
    final expired = expiry != null && expiry.isBefore(DateTime.now());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.auto_awesome, size: 18),
            const SizedBox(width: 6),
            Text('AI read the pack', style: Theme.of(context).textTheme.labelLarge),
            const Spacer(),
            if (r.confidence != null) Text('${r.confidence} confidence', style: Theme.of(context).textTheme.bodySmall),
          ]),
          const SizedBox(height: 8),
          Text([r.brandName, r.strength].whereType<String>().join(' · '),
              style: Theme.of(context).textTheme.titleMedium),
          if (r.composition != null) Text(r.composition!),
          if (r.manufacturer != null) Text(r.manufacturer!, style: Theme.of(context).textTheme.bodySmall),
          if (expiry != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${expired ? 'EXPIRED' : 'Expires'} end of ${DateFormat('MMM yyyy').format(expiry)}',
                style: TextStyle(
                  color: expired ? Theme.of(context).colorScheme.error : null,
                  fontWeight: expired ? FontWeight.bold : null,
                ),
              ),
            ),
          if (_matches.isEmpty && r.brandName != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _add(),
              icon: const Icon(Icons.add),
              label: const Text('Add to my medicines'),
            ),
          ],
        ]),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.product, required this.onAdd});

  final CatalogMedicine product;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.medication),
        title: Text(product.name),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.composition ?? product.manufacturer ?? ''),
          if (product.byIngredient)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Same ingredients — check the brand name on your pack',
                  style: t.bodySmall?.copyWith(color: Colors.orange.shade900)),
            ),
        ]),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (product.manufacturer != null) _row('Maker', product.manufacturer!, t),
          if (product.packSize != null) _row('Pack', product.packSize!, t),
          if (product.uses != null) _row('Used for', product.uses!, t),
          if (product.sideEffects != null) _row('Side effects', product.sideEffects!, t),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_alarm), label: const Text('Add & set reminder')),
        ],
      ),
    );
  }

  Widget _row(String label, String value, TextTheme t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 92, child: Text(label, style: t.bodySmall)),
          Expanded(child: Text(value)),
        ]),
      );
}
