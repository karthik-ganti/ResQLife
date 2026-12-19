import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app_state.dart';
import '../../models/nutrition.dart';

/// AI nutrition assistant: daily targets from formulas, and a 7-day Indian meal plan.
class NutritionScreen extends StatefulWidget {
  const NutritionScreen({super.key, required this.state});

  final AppState state;

  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  MealPlan? _plan;
  String _goal = 'maintain';
  int _day = 0;
  bool _loading = true;
  bool _fetching = false;
  String? _error;

  bool get _profileComplete {
    final p = widget.state.profile;
    return p != null && p.sex != null && p.dateOfBirth != null && p.heightCm != null && p.weightKg != null;
  }

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final saved = await widget.state.nutrition!.latest(widget.state.userId);
      if (saved != null) {
        _show(saved);
        _goal = saved.targets.goal;
      }
    } catch (_) {
      // Nothing saved or offline: the server call below will tell.
    }
    if (mounted) setState(() => _loading = false);
    // Ask the server too: it reuses this week's plan, recalculates targets if the profile changed,
    // and adds food-medicine cautions.
    if (_profileComplete) _fetch();
  }

  void _show(MealPlan plan) {
    _plan = plan;
    _day = plan.todayIndex();
  }

  Future<void> _fetch({bool refresh = false}) async {
    setState(() {
      _fetching = true;
      _error = null;
    });
    try {
      final plan = await widget.state.nutrition!.fetch(goal: _goal, refresh: refresh);
      if (mounted) setState(() => _show(plan));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _fetching = false);
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nutrition'),
        actions: [
          if (plan != null)
            IconButton(
              tooltip: 'Make a new plan',
              icon: const Icon(Icons.refresh),
              onPressed: _fetching ? null : () => _fetch(refresh: true),
            ),
        ],
        bottom: _fetching
            ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (!_profileComplete) _profileCard(context),
                if (_error != null)
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(leading: const Icon(Icons.error_outline), title: Text(_error!)),
                  ),
                if (_profileComplete) ...[
                  _goalPicker(),
                  const SizedBox(height: 12),
                  if (plan == null && !_fetching)
                    FilledButton.icon(
                      onPressed: () => _fetch(),
                      icon: const Icon(Icons.restaurant_menu),
                      label: const Text('Make my meal plan'),
                    ),
                  if (plan == null && _fetching) _waitingCard(),
                ],
                if (plan != null) ...[
                  _TargetsCard(targets: plan.targets),
                  if (plan.cautions.isNotEmpty) _CautionsCard(cautions: plan.cautions),
                  if (plan.allergiesChecked.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        Icon(Icons.verified_user, size: 18, color: Colors.green.shade700),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('Every meal checked for: ${plan.allergiesChecked.join(', ')}',
                              style: Theme.of(context).textTheme.bodySmall),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  _planHeader(plan),
                  _dayPicker(plan),
                  if (plan.days.isNotEmpty) _DayMeals(day: plan.days[_day.clamp(0, plan.days.length - 1)]),
                  if (plan.tips.isNotEmpty) _TipsCard(tips: plan.tips),
                  const SizedBox(height: 12),
                  Text(plan.targets.disclaimer,
                      style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
                ],
              ],
            ),
    );
  }

  Widget _profileCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('A few details needed', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Your targets are calculated from your sex, date of birth, height and weight. '
                'Add them in your profile, along with your diet type and health conditions.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                await context.push('/profile');
                if (mounted) {
                  setState(() {});
                  if (_profileComplete && _plan == null) _fetch();
                }
              },
              child: const Text('Complete profile'),
            ),
          ]),
        ),
      );

  Widget _waitingCard() => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(children: [
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
            SizedBox(width: 16),
            Expanded(child: Text('Preparing your plan… this can take up to a minute the first time.')),
          ]),
        ),
      );

  Widget _goalPicker() => SegmentedButton<String>(
        segments: [
          for (final g in goals.entries) ButtonSegment(value: g.key, label: Text(g.value, textAlign: TextAlign.center)),
        ],
        selected: {_goal},
        showSelectedIcon: false,
        onSelectionChanged: _fetching
            ? null
            : (s) {
                setState(() => _goal = s.first);
                _fetch();
              },
      );

  Widget _planHeader(MealPlan plan) {
    final until = plan.validUntil;
    final source = plan.byAi ? 'Made for you by AI' : 'Built-in plan';
    final note = widget.state.profile?.aiConsent == true ? '' : ' · turn on AI in your profile for a personal plan';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Icon(plan.byAi ? Icons.auto_awesome : Icons.menu_book, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$source${until == null ? '' : ' · until ${DateFormat('d MMM').format(until)}'}$note',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ]),
    );
  }

  Widget _dayPicker(MealPlan plan) => SizedBox(
        height: 56,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: plan.days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (_, i) {
            final d = plan.days[i];
            final label = d.date == null
                ? (d.day.length > 3 ? d.day.substring(0, 3) : d.day)
                : DateFormat('EEE d').format(d.date!);
            return ChoiceChip(
              label: Text(label),
              selected: i == _day,
              onSelected: (_) => setState(() => _day = i),
            );
          },
        ),
      );
}

class _TargetsCard extends StatelessWidget {
  const _TargetsCard({required this.targets});

  final NutritionTargets targets;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bmi = targets.bmi;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${targets.calories}', style: t.displaySmall?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(width: 6),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('kcal a day', style: t.titleMedium)),
            const Spacer(),
            if (bmi != null)
              Chip(label: Text('BMI ${bmi.toStringAsFixed(1)} · ${targets.bmiCategory}')),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill('Protein', '${targets.protein} g'),
            _Pill('Carbs', '${targets.carbs} g'),
            _Pill('Fat', '${targets.fat} g'),
            _Pill('Fibre', '${targets.fibre} g'),
            _Pill('Sodium', '≤ ${targets.sodiumMax} mg'),
            _Pill('Added sugar', targets.sugarMax == 0 ? 'avoid' : '≤ ${targets.sugarMax} g'),
            if (targets.waterMl != null) _Pill('Water', '${(targets.waterMl! / 1000).toStringAsFixed(1)} L'),
          ]),
          for (final n in targets.notes) ...[
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(n, style: t.bodySmall)),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$label  ', style: Theme.of(context).textTheme.bodySmall),
          TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ])),
      );
}

class _CautionsCard extends StatelessWidget {
  const _CautionsCard({required this.cautions});

  final List<Caution> cautions;

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.amber.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.warning_amber, color: Colors.amber.shade900),
              const SizedBox(width: 8),
              Text('Food and your medicines', style: Theme.of(context).textTheme.titleSmall),
            ]),
            for (final c in cautions) ...[
              const SizedBox(height: 8),
              Text(c.medicine, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(c.advice),
            ],
          ]),
        ),
      );
}

class _DayMeals extends StatelessWidget {
  const _DayMeals({required this.day});

  final PlanDay day;

  static const _icons = {
    'breakfast': Icons.free_breakfast,
    'lunch': Icons.lunch_dining,
    'snack': Icons.cookie_outlined,
    'dinner': Icons.dinner_dining,
  };

  @override
  Widget build(BuildContext context) => Card(
        child: Column(children: [
          for (final slot in mealSlots.entries)
            if (day.meals[slot.key] != null)
              ListTile(
                leading: Icon(_icons[slot.key]),
                title: Text(slot.value, style: Theme.of(context).textTheme.labelLarge),
                subtitle: Text(day.meals[slot.key]!.items, style: Theme.of(context).textTheme.bodyLarge),
                trailing: day.meals[slot.key]!.kcal == null ? null : Text('${day.meals[slot.key]!.kcal} kcal'),
              ),
          if (day.totalKcal != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('About ${day.totalKcal} kcal today', style: Theme.of(context).textTheme.bodySmall),
              ),
            ),
        ]),
      );
}

class _TipsCard extends StatelessWidget {
  const _TipsCard({required this.tips});

  final List<String> tips;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tips', style: Theme.of(context).textTheme.titleSmall),
            for (final tip in tips)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('•  '),
                  Expanded(child: Text(tip)),
                ]),
              ),
          ]),
        ),
      );
}
