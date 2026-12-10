import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../planner/presentation/widgets/venue_card.dart' show rupees;
import '../../domain/day_out_models.dart';
import '../../domain/itinerary_engine.dart';

enum StopAction { swap, note, remove }

/// One stop on the timeline, with the travel from the previous stop above it.
class StopTile extends StatelessWidget {
  const StopTile({
    super.key,
    required this.stop,
    required this.time,
    required this.index,
    this.booking,
    this.warnings = const [],
    this.addedByName,
    required this.onAction,
    this.onBook,
    this.busy = false,
  });

  final PlanStop stop;
  final StopTime time;
  final int index;
  final StopBooking? booking;
  final List<StopWarning> warnings;

  /// Who added it, if it was one of you (not the planner).
  final String? addedByName;
  final ValueChanged<StopAction> onAction;
  final VoidCallback? onBook;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final details = [
      '${clock(time.start)} – ${clock(time.end)}',
      if (stop.area != null && stop.area!.isNotEmpty) stop.area!,
      if (stop.costForTwo > 0) '${rupees(stop.costForTwo)} for two' else if (stop.kind == 'activity') 'Free',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (index > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 2, 8, 6),
              child: Text(
                [
                  '🚗 ${time.travel} min',
                  if (time.wait >= 10) '${time.wait} min free time',
                ].join(' · '),
                key: Key('travel-${stop.id}'),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: stop.isFood ? AppColors.blush : AppColors.sage.withValues(alpha: 0.6),
                    child: Text(stop.emoji, style: const TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(stop.name, style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(details, key: Key('stop-time-${stop.id}'), style: theme.textTheme.bodySmall),
                        if (addedByName != null)
                          Text('Added by $addedByName', style: theme.textTheme.labelSmall),
                        if (stop.note.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            '“${stop.note}”',
                            key: Key('note-${stop.id}'),
                            style: theme.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic),
                          ),
                        ],
                        for (final w in warnings)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 16, color: scheme.error),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(warningText(w),
                                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                                ),
                              ],
                            ),
                          ),
                        if (booking != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Chip(
                              key: Key('booked-${stop.id}'),
                              avatar: const Icon(Icons.event_available_rounded, size: 18),
                              label: Text('Table booked · ${clock(booking!.slotMinute)}'),
                              visualDensity: VisualDensity.compact,
                            ),
                          )
                        else if (stop.isFood && onBook != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: TextButton.icon(
                              key: Key('book-${stop.id}'),
                              onPressed: busy ? null : onBook,
                              icon: const Icon(Icons.table_restaurant_rounded, size: 18),
                              label: const Text('Book a table'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  PopupMenuButton<StopAction>(
                    key: Key('stop-menu-${stop.id}'),
                    tooltip: 'Change this stop',
                    onSelected: onAction,
                    itemBuilder: (context) => [
                      if (stop.kind != 'custom')
                        const PopupMenuItem(key: Key('action-swap'), value: StopAction.swap, child: Text('Swap for something else')),
                      PopupMenuItem(
                        key: const Key('action-note'),
                        value: StopAction.note,
                        child: Text(stop.note.isEmpty ? 'Add a note' : 'Edit note'),
                      ),
                      const PopupMenuItem(key: Key('action-remove'), value: StopAction.remove, child: Text('Remove')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
