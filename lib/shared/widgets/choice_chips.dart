import 'package:flutter/material.dart';

import '../../features/profile/domain/profile_options.dart';

/// Small heading above a group of inputs.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.hint});
  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleMedium),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint!,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

/// Pick exactly one.
class SingleChoiceChips extends StatelessWidget {
  const SingleChoiceChips({super.key, required this.options, required this.selected, required this.onSelected});

  final List<ChoiceOption> options;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o.display),
            selected: o.id == selected,
            onSelected: (_) => onSelected(o.id),
          ),
      ],
    );
  }
}

/// Pick any number. Options whose id is in [exclusiveIds] (e.g. "none")
/// clear everything else, and picking anything else clears them.
class MultiChoiceChips extends StatelessWidget {
  const MultiChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.exclusiveIds = const {'none'},
    this.max,
  });

  final List<ChoiceOption> options;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final Set<String> exclusiveIds;
  final int? max;

  void _toggle(String id) {
    if (selected.contains(id)) {
      onChanged(selected.where((s) => s != id).toList());
    } else if (exclusiveIds.contains(id)) {
      onChanged([id]);
    } else {
      final next = selected.where((s) => !exclusiveIds.contains(s)).toList();
      if (max != null && next.length >= max!) return;
      onChanged([...next, id]);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          FilterChip(
            label: Text(o.display),
            selected: selected.contains(o.id),
            onSelected: (_) => _toggle(o.id),
          ),
      ],
    );
  }
}
