import 'package:flutter/material.dart';

import '../../domain/venue.dart';
import '../../domain/venue_scoring.dart';

/// Day chips + time chips for a venue. Times that suit both people's
/// preferred time of day are marked with a ✨.
class SlotPicker extends StatefulWidget {
  const SlotPicker({
    super.key,
    required this.venue,
    required this.now,
    required this.selected,
    required this.onSelected,
    this.preferredTimes = const [],
    this.exclude,
  });

  final Venue venue;
  final DateTime now;
  final DateTime? selected;
  final ValueChanged<DateTime> onSelected;
  final List<String> preferredTimes;

  /// A slot that can't be picked (e.g. the current one when suggesting another time).
  final DateTime? exclude;

  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  late final List<DateTime> _days = bookableDays(widget.venue, widget.now);
  late DateTime? _day = widget.selected != null
      ? venueDay(widget.venue, widget.selected!)
      : (_days.isEmpty ? null : _days.first);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_days.isEmpty || _day == null) {
      return Text('No times available in the next two weeks.', style: theme.textTheme.bodyMedium);
    }
    final slots = slotsForDay(widget.venue, _day!, widget.now).where((s) => s != widget.exclude).toList();
    final offset = widget.venue.utcOffsetMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _days.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final d = _days[i];
              return ChoiceChip(
                key: ValueKey('day-$i'),
                label: Text(i == 0 && d == venueDay(widget.venue, widget.now) ? 'Today' : formatDay(d)),
                selected: d == _day,
                onSelected: (_) => setState(() => _day = d),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, s) in slots.indexed)
              ChoiceChip(
                key: ValueKey('slot-$i'),
                label: Text(
                  slotMatchesTimes(s, widget.preferredTimes, utcOffsetMinutes: offset)
                      ? '${formatTimeOnly(s, utcOffsetMinutes: offset)} ✨'
                      : formatTimeOnly(s, utcOffsetMinutes: offset),
                ),
                selected: s == widget.selected,
                onSelected: (_) => widget.onSelected(s),
              ),
          ],
        ),
        if (widget.preferredTimes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('✨ suits when you both like to go out', style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}

/// Bottom sheet to pick a new time (used for "Suggest another time").
Future<DateTime?> pickSlotSheet(
  BuildContext context, {
  required Venue venue,
  DateTime? current,
  List<String> preferredTimes = const [],
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      DateTime? picked;
      return StatefulBuilder(
        builder: (context, setState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Suggest another time', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(venue.name, style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 16),
                SlotPicker(
                  venue: venue,
                  now: DateTime.now(),
                  selected: picked,
                  exclude: current,
                  preferredTimes: preferredTimes,
                  onSelected: (s) => setState(() => picked = s),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const Key('confirm-new-time'),
                  onPressed: picked == null ? null : () => Navigator.of(context).pop(picked),
                  child: Text(picked == null ? 'Pick a time' : 'Suggest ${formatSlot(picked!)}'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
