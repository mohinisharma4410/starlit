import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/application/auth_providers.dart';
import '../../chat/application/chat_providers.dart';
import '../../partners/application/partner_providers.dart';
import '../../planner/application/planner_providers.dart';
import '../../planner/domain/venue.dart';
import '../../planner/domain/venue_scoring.dart';
import '../../planner/presentation/widgets/venue_card.dart' show rupees;
import '../../profile/application/profile_providers.dart';
import '../application/itinerary_providers.dart';
import '../domain/day_out_models.dart';
import '../domain/itinerary_engine.dart';
import '../domain/plan_edits.dart';
import 'widgets/plan_setup_form.dart';
import 'widgets/route_map.dart';
import 'widgets/stop_sheets.dart';
import 'widgets/stop_tile.dart';

/// The pair's shared Day Out: make a plan, then both of you can reorder,
/// swap, add, note and book stops. Changes show up live for both.
class DayOutPlanScreen extends ConsumerStatefulWidget {
  const DayOutPlanScreen({super.key, required this.pairId});

  final String pairId;

  @override
  ConsumerState<DayOutPlanScreen> createState() => _DayOutPlanScreenState();
}

class _DayOutPlanScreenState extends ConsumerState<DayOutPlanScreen> {
  bool _generating = false;
  String? _generateError;
  bool _replanning = false;
  bool _showMap = false;
  String? _booking;

  String get _me => ref.read(authStateProvider).valueOrNull?.uid ?? 'me';

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _generate(DayOutInputs inputs) async {
    setState(() {
      _generating = true;
      _generateError = null;
    });
    try {
      await ref.read(dayOutRepositoryProvider).generate(widget.pairId, inputs);
      if (mounted) setState(() => _replanning = false);
    } on DayOutFailure catch (e) {
      if (mounted) setState(() => _generateError = e.message);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _edit(PlanEdit edit) async {
    try {
      await ref.read(dayOutRepositoryProvider).edit(widget.pairId, edit);
    } on DayOutFailure catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _book(PlanStop stop) async {
    setState(() => _booking = stop.id);
    try {
      final slot = await ref.read(dayOutRepositoryProvider).book(widget.pairId, stop.id);
      _toast('Table booked at ${stop.name} for ${clock(slot)} 🍽️');
    } on DayOutFailure catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _booking = null);
    }
  }

  Future<(Taste, Taste, List<Venue>, List<Activity>)?> _context(DayOutPlan plan) async {
    final other = plan.users.firstWhere((u) => u != _me, orElse: () => '');
    try {
      return (
        ref.read(myTasteProvider),
        await loadTaste(ref.read(profileRepositoryProvider), other),
        await ref.read(venuesProvider.future),
        await ref.read(activitiesProvider.future),
      );
    } catch (_) {
      _toast('Couldn\'t load places. Please try again.');
      return null;
    }
  }

  Future<void> _onAction(DayOutPlan plan, int index, StopAction action) async {
    final stop = plan.stops[index];
    switch (action) {
      case StopAction.note:
        final note = await showNoteSheet(context, stop);
        if (note != null) await _edit(setNote(stop.id, note));
      case StopAction.remove:
        if (plan.bookingFor(stop.id) != null && !await _confirmRemoveBooked(stop)) return;
        await _edit(removeStop(stop.id));
      case StopAction.swap:
        final ctx = await _context(plan);
        if (ctx == null || !mounted) return;
        final (a, b, venues, activities) = ctx;
        final options = alternativesFor(plan, index, a, b, venues, activities, addedBy: _me);
        final pick = await showPickStopSheet(context, title: 'Swap ${stop.name} for…', options: options);
        if (pick != null) await _edit(swapStop(stop.id, pick));
    }
  }

  Future<bool> _confirmRemoveBooked(PlanStop stop) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${stop.name}?'),
        content: const Text('Your table there will be released.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
          FilledButton(
            key: const Key('confirm-remove'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _addStop(DayOutPlan plan) async {
    final ctx = await _context(plan);
    if (ctx == null || !mounted) return;
    final (a, b, _, activities) = ctx;
    final api = ref.read(partnerApiProvider);
    final last = plan.stops.lastWhere((s) => s.hasPoint, orElse: () => const PlanStop(id: '', kind: 'custom', name: '', minutes: 0));
    final stop = await showAddStopSheet(
      context,
      suggestions: suggestionsToAdd(plan, a, b, activities, addedBy: _me),
      me: _me,
      search: api == null ? null : (q) => api.searchPlaces(q, lat: last.lat, lon: last.lon),
    );
    if (stop != null) await _edit(addStop(stop));
  }

  Future<void> _openRoute(DayOutPlan plan) async {
    final url = routeUrl(plan.stops);
    if (url == null) return;
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) _toast('Couldn\'t open Maps.');
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? 'me';
    final pair = ref.watch(pairByIdProvider(widget.pairId));
    final planAsync = ref.watch(dayOutPlanProvider(widget.pairId));
    final plan = planAsync.valueOrNull;

    // Live: tell me when my match changes something.
    ref.listen(dayOutPlanProvider(widget.pairId), (prev, next) {
      final before = prev?.valueOrNull, after = next.valueOrNull;
      final change = after?.lastChange;
      if (before == null || after == null || change == null) return;
      if (after.version <= before.version || change.by == me) return;
      final name = after.nameOf(change.by);
      _toast(change.kind == 'generate' ? '$name made a new plan ✨' : '$name ${change.summary} ✏️');
    });

    final title = pair == null ? 'Day Out' : 'Day Out with ${pair.otherName}';
    final Widget body;
    if (planAsync.isLoading && plan == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (pair != null && !pair.dayOutUnlocked) {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Day Out unlocks after your first date.', textAlign: TextAlign.center),
        ),
      );
    } else if (plan == null || _replanning) {
      body = PlanSetupForm(
        onSubmit: _generate,
        initial: plan?.inputs,
        busy: _generating,
        error: _generateError,
      );
    } else {
      body = _showMap ? _MapView(plan: plan, onOpen: () => _openRoute(plan)) : _timeline(plan, me);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: _replanning && plan != null
            ? IconButton(
                tooltip: 'Back to the plan',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _replanning = false),
              )
            : null,
        actions: [
          if (plan != null && !_replanning) ...[
            IconButton(
              key: const Key('toggle-map'),
              tooltip: _showMap ? 'Timeline' : 'Map',
              icon: Icon(_showMap ? Icons.view_timeline_rounded : Icons.map_rounded),
              onPressed: () => setState(() => _showMap = !_showMap),
            ),
            IconButton(
              key: const Key('replan'),
              tooltip: 'Make a new plan',
              icon: const Icon(Icons.auto_awesome_rounded),
              onPressed: () => setState(() {
                _replanning = true;
                _generateError = null;
              }),
            ),
          ],
        ],
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _timeline(DayOutPlan plan, String me) {
    final times = schedule(plan.stops, plan.inputs.start);
    final venues = ref.watch(venuesProvider).valueOrNull ?? const <Venue>[];
    final activities = ref.watch(activitiesProvider).valueOrNull ?? const <Activity>[];
    final warnings = warningsFor(plan, placeHours(venues, activities));

    return ReorderableListView.builder(
      key: const Key('day-out-timeline'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      header: _Summary(plan: plan, me: me, times: times),
      footer: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          children: [
            OutlinedButton.icon(
              key: const Key('add-stop'),
              onPressed: plan.stops.length >= maxEditStops ? null : () => _addStop(plan),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add a stop'),
            ),
            const SizedBox(height: 8),
            Text(
              'Hold and drag a stop to change the order. Times update for both of you.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      itemCount: plan.stops.length,
      onReorder: (from, to) {
        final target = to > from ? to - 1 : to;
        if (target != from) _edit(moveStop(plan.stops[from].id, target));
      },
      itemBuilder: (context, i) {
        final s = plan.stops[i];
        return StopTile(
          key: ValueKey('stop-${s.id}'),
          stop: s,
          time: times[i],
          index: i,
          booking: plan.bookingFor(s.id),
          warnings: warnings[s.id] ?? const [],
          addedByName: s.addedBy == 'auto' ? null : (s.addedBy == me ? 'you' : plan.nameOf(s.addedBy)),
          onAction: (a) => _onAction(plan, i, a),
          onBook: s.isFood ? () => _book(s) : null,
          busy: _booking == s.id,
        );
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.plan, required this.me, required this.times});

  final DayOutPlan plan;
  final String me;
  final List<StopTime> times;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mood = moodLabels[plan.inputs.mood];
    final change = plan.lastChange;
    final who = change == null ? null : (change.by == me ? 'You' : plan.nameOf(change.by));
    final ends = times.isEmpty ? plan.inputs.end : times.last.end;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${formatDay(parseDay(plan.inputs.date))} · ${clock(plan.inputs.start)} – ${clock(ends)}',
            key: const Key('day-out-when'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (mood != null) Chip(label: Text('${mood.$2} ${mood.$1}'), visualDensity: VisualDensity.compact),
              Chip(
                key: const Key('day-out-cost'),
                label: Text('About ${rupees(totalCost(plan.stops))} for two'),
                visualDensity: VisualDensity.compact,
              ),
              Chip(label: Text('${plan.stops.length} stops'), visualDensity: VisualDensity.compact),
            ],
          ),
          if (change != null && who != null && change.summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Last change: $who ${change.summary}',
                key: const Key('last-change'),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _MapView extends StatelessWidget {
  const _MapView({required this.plan, required this.onOpen});

  final DayOutPlan plan;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final times = schedule(plan.stops, plan.inputs.start);
    return ListView(
      key: const Key('day-out-map'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        RouteMap(stops: plan.stops),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('open-route'),
          onPressed: routeUrl(plan.stops) == null ? null : onOpen,
          icon: const Icon(Icons.directions_rounded),
          label: const Text('Open the route in Google Maps'),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < plan.stops.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
            title: Text('${plan.stops[i].emoji} ${plan.stops[i].name}'),
            subtitle: Text(
              '${clock(times[i].start)} – ${clock(times[i].end)}'
              '${plan.stops[i].hasPoint ? '' : ' · not on the map'}',
            ),
          ),
      ],
    );
  }
}
