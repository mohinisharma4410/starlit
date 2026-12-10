import 'package:flutter/material.dart';

import '../../../planner/domain/venue_scoring.dart' show formatDay;
import '../../domain/day_out_models.dart';
import '../../domain/itinerary_engine.dart';

const moodLabels = {
  'chill': ('Chill', '🍃', 'Slow walks, books and good coffee'),
  'adventurous': ('Adventurous', '🧗', 'Climbing, cycling, games'),
  'foodie': ('Foodie', '🍜', 'Markets, cooking, great meals'),
  'artsy': ('Artsy', '🎨', 'Galleries, workshops, live music'),
};

const budgetLabels = {
  'easy': ('Easy', 'Up to ₹3,000 for two'),
  'comfy': ('Comfy', 'Up to ₹6,000 for two'),
  'splurge': ('Splurge', 'No limit'),
};

/// Date, start and end time, mood and budget for a new plan.
class PlanSetupForm extends StatefulWidget {
  const PlanSetupForm({super.key, required this.onSubmit, this.initial, this.busy = false, this.error});

  final Future<void> Function(DayOutInputs inputs) onSubmit;
  final DayOutInputs? initial;
  final bool busy;
  final String? error;

  @override
  State<PlanSetupForm> createState() => _PlanSetupFormState();
}

class _PlanSetupFormState extends State<PlanSetupForm> {
  late final List<DateTime> _days;
  late String _date;
  late int _start;
  late int _end;
  late String _mood;
  late String _budget;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final (today, _) = localNow(DateTime.now());
    _days = [for (var i = 0; i < maxAheadDayOut; i++) today.add(Duration(days: i))];
    final i = widget.initial;
    // Default: the coming Saturday (or tomorrow if that's sooner to plan).
    final saturday = _days.firstWhere((d) => d.weekday == DateTime.saturday && d != today, orElse: () => _days[1]);
    _date = i != null && _days.any((d) => isoDay(d) == i.date) ? i.date : isoDay(saturday);
    _start = i?.start ?? 11 * 60;
    _end = i?.end ?? 21 * 60;
    _mood = i?.mood ?? 'chill';
    _budget = i?.budget ?? 'comfy';
  }

  List<int> get _times => [for (var m = earliestStart; m <= latestEnd; m += 30) m];

  Widget _timePicker(String label, String key, int value, ValueChanged<int> onChanged) => InputDecorator(
        decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: Key(key),
            value: value,
            isExpanded: true,
            items: [for (final t in _times) DropdownMenuItem(value: t, child: Text(clock(t)))],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      );

  Future<void> _submit() async {
    final inputs = DayOutInputs(date: _date, start: _start, end: _end, mood: _mood, budget: _budget);
    final problem = validateInputs(inputs, DateTime.now());
    setState(() => _problem = problem);
    if (problem == null) await widget.onSubmit(inputs);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _problem ?? widget.error;
    return ListView(
      key: const Key('day-out-setup'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('Plan your day together', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'Pick a day and a mood. We\'ll build a timeline from places you\'ll both enjoy, and you can both change it.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),
        Text('Which day?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _days.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final d = _days[i];
              final id = isoDay(d);
              return ChoiceChip(
                key: Key('day-$i'),
                label: Text(i == 0 ? 'Today' : (i == 1 ? 'Tomorrow' : formatDay(d))),
                selected: _date == id,
                onSelected: (_) => setState(() => _date = id),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _timePicker('From', 'day-start', _start, (v) => setState(() => _start = v))),
            const SizedBox(width: 12),
            Expanded(child: _timePicker('Until', 'day-end', _end, (v) => setState(() => _end = v))),
          ],
        ),
        const SizedBox(height: 20),
        Text('What kind of day?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final e in moodLabels.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _OptionTile(
              key: Key('mood-${e.key}'),
              title: '${e.value.$2}  ${e.value.$1}',
              subtitle: e.value.$3,
              selected: _mood == e.key,
              onTap: () => setState(() => _mood = e.key),
            ),
          ),
        const SizedBox(height: 14),
        Text('Budget', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in budgetLabels.entries)
              ChoiceChip(
                key: Key('budget-${e.key}'),
                label: Text('${e.value.$1} · ${e.value.$2}'),
                selected: _budget == e.key,
                onSelected: (_) => setState(() => _budget = e.key),
              ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 16),
          Text(error, key: const Key('day-out-error'), style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('generate-day-out'),
          onPressed: widget.busy ? null : _submit,
          child: Text(widget.busy ? 'Planning your day…' : 'Plan our day ✨'),
        ),
      ],
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({super.key, required this.title, required this.subtitle, required this.selected, required this.onTap});

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleSmall),
                      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                if (selected) Icon(Icons.check_circle_rounded, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
