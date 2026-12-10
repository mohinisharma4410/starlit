import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../partners/presentation/table_reservation.dart';
import '../../../safety/domain/safety_models.dart';
import '../../../safety/presentation/report_sheet.dart';
import '../../../safety/presentation/share_date.dart';
import '../../../shop/application/shop_providers.dart';
import '../../../shop/domain/shop_models.dart';
import '../../application/planner_providers.dart';
import '../../data/demo_dates_repository.dart';
import '../../domain/date_plan.dart';
import '../../domain/venue_scoring.dart';
import 'met_feedback_sheet.dart';
import 'slot_picker.dart';
import 'venue_card.dart' show rupees;

String dateStatusLine(DatePlan d, String me, DateTime now) {
  final other = d.otherName(me);
  if (d.status == 'cancelled') return 'Cancelled';
  if (d.status == 'declined') return d.proposedBy == me ? "$other can't make it" : 'You declined';
  if (d.status == 'completed') return 'You met 💕';
  if (d.status == 'missed') return "Didn't happen";
  if (!d.slot.isAfter(now)) {
    if (d.status != 'accepted') return 'Expired';
    if (d.waitingForOtherCheckIn(me)) return 'Waiting for $other';
    return d.needsCheckIn(me, now) ? 'How did it go?' : 'Past date';
  }
  if (d.status == 'accepted') return 'Confirmed 🎉';
  return d.proposedBy == me ? 'Waiting for $other' : '$other invited you';
}

/// Live invite card shown in the chat (and in My Dates). Reads dates/{id}, so
/// it always shows the current time and status, whoever changed it.
class DateCard extends ConsumerStatefulWidget {
  const DateCard({super.key, required this.dateId, required this.me, this.compact = false});
  final String dateId;
  final String me;
  final bool compact;

  @override
  ConsumerState<DateCard> createState() => _DateCardState();
}

class _DateCardState extends ConsumerState<DateCard> {
  bool _busy = false;

  Future<bool> _confirmCancel(DatePlan d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this date?'),
        content: Text('${d.otherName(widget.me)} will be told in the chat.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
          FilledButton(
            key: const Key('confirm-cancel'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel date'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<DateTime?> _pickNewTime(DatePlan d) async {
    final venue = await ref.read(venueRepositoryProvider).byId(d.venueId);
    if (!mounted) return null;
    if (venue == null) return null;
    return pickSlotSheet(context, venue: venue, current: d.slot, preferredTimes: ref.read(myTasteProvider).times);
  }

  Future<void> _act(DatePlan d, DateAction action) async {
    DateTime? slot;
    if (action == DateAction.counter) {
      slot = await _pickNewTime(d);
      if (slot == null) return;
    } else if (action == DateAction.cancel) {
      if (!await _confirmCancel(d)) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(datesRepositoryProvider).respond(d.id, action, slot: slot);
    } on DateFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkIn(DatePlan d, {required bool met}) async {
    MetFeedback? feedback;
    if (met) {
      feedback = await showMetFeedbackSheet(context, venueName: d.venueName, otherName: d.otherName(widget.me));
      if (feedback == null) return; // dismissed: ask again later
    } else if (!await _confirmMissed(d)) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(datesRepositoryProvider).confirmMet(d.id, met: met, feedback: feedback);
    } on DateFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmMissed(DatePlan d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("The date didn't happen?"),
        content: Text("We'll let ${d.otherName(widget.me)} know in the chat. You can always plan another."),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Go back')),
          FilledButton(
            key: const Key('confirm-missed'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("Didn't happen"),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dateProvider(widget.dateId)).valueOrNull;
    if (d == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final confirmed = d.isConfirmed(now) || d.status == 'completed';
    final repo = ref.watch(datesRepositoryProvider);
    // Only ever the signed-in user's OWN surprise; the other person's is private to them.
    final surprise = ref.watch(mySurpriseProvider(d.id)).valueOrNull;
    final hasSurprise = (surprise?.isActive ?? false) && d.isUpcoming(now);
    final canSurprise = d.isUpcoming(now) && d.slot.difference(now) >= surpriseCutoff;

    return Container(
      key: ValueKey('date-card-${d.id}'),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: confirmed ? scheme.primaryContainer.withValues(alpha: 0.6) : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: confirmed ? AppColors.sageDeep : scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_cafe_rounded, size: 20, color: scheme.tertiary),
              const SizedBox(width: 8),
              Expanded(child: Text(d.venueName, style: theme.textTheme.titleMedium)),
              Text(dateStatusLine(d, widget.me, now), key: const Key('date-status'), style: theme.textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${formatSlot(d.slot, utcOffsetMinutes: d.utcOffsetMinutes)} · ${d.venueArea}',
            style: theme.textTheme.bodyMedium,
          ),
          if (hasSurprise)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${surprise!.summary} will be waiting at your table · ${rupees(surprise.total)} (only you can see this)',
                key: const Key('surprise-line'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (hasSurprise && !widget.compact) SurprisePayButton(date: d, surprise: surprise!, me: widget.me),
          if (!widget.compact) TableReservation(date: d),
          if (!widget.compact) ...[
            if (d.canRespond(widget.me, now)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton(
                    key: const Key('date-accept'),
                    onPressed: _busy ? null : () => _act(d, DateAction.accept),
                    child: const Text("I'm in"),
                  ),
                  OutlinedButton(
                    key: const Key('date-counter'),
                    onPressed: _busy ? null : () => _act(d, DateAction.counter),
                    child: const Text('Another time'),
                  ),
                  TextButton(
                    key: const Key('date-decline'),
                    onPressed: _busy ? null : () => _act(d, DateAction.decline),
                    child: const Text('Decline'),
                  ),
                ],
              ),
            ],
            if (d.needsCheckIn(widget.me, now)) ...[
              const SizedBox(height: 10),
              Text('Did you meet ${d.otherName(widget.me)}? Tell us to unlock Day Out.',
                  style: theme.textTheme.bodyMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton(
                    key: const Key('met-yes'),
                    onPressed: _busy ? null : () => _checkIn(d, met: true),
                    child: const Text('We met 💕'),
                  ),
                  TextButton(
                    key: const Key('met-no'),
                    onPressed: _busy ? null : () => _checkIn(d, met: false),
                    child: const Text("Didn't happen"),
                  ),
                ],
              ),
            ],
            if (repo is DemoDatesRepository && d.isConfirmed(now))
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton.icon(
                  key: const Key('demo-skip-after'),
                  onPressed: () => repo.skipToAfter(d.id),
                  icon: const Icon(Icons.fast_forward_rounded, size: 18),
                  label: const Text('Demo: skip to after the date'),
                ),
              ),
            if (canSurprise)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  key: const Key('add-surprise'),
                  onPressed: () => context.push('/plan/date/${d.id}/surprise'),
                  icon: const Text('💐'),
                  label: Text(hasSurprise ? 'Change surprise' : 'Add flowers or chocolates'),
                ),
              ),
            if (d.isConfirmed(now))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton.icon(
                  key: const Key('share-my-date'),
                  onPressed: () => shareMyDate(context, ref, d, myUid: widget.me),
                  icon: const Icon(Icons.shield_outlined, size: 18),
                  label: const Text('Share my date with a friend'),
                ),
              ),
            Row(
              children: [
                TextButton(
                  onPressed: () => context.push('/plan/venue/${d.venueId}?with=${d.pairId}'),
                  child: const Text('View place'),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('date-safety'),
                  tooltip: 'Report a problem',
                  icon: const Icon(Icons.flag_outlined, size: 20),
                  onPressed: () => showSafetySheet(
                    context,
                    targetUid: d.otherUid(widget.me),
                    name: d.otherName(widget.me),
                    reportContext: ReportContext(screen: 'date', pairId: d.pairId, dateId: d.id),
                  ),
                ),
                if (d.canCancel(now))
                  TextButton(
                    key: const Key('date-cancel'),
                    onPressed: _busy ? null : () => _act(d, DateAction.cancel),
                    child: Text('Cancel', style: TextStyle(color: scheme.error)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
