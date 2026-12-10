import 'package:flutter/material.dart';

import '../../../partners/domain/partner_models.dart';
import '../../../planner/presentation/widgets/venue_card.dart' show rupees;
import '../../domain/day_out_models.dart';
import '../../domain/plan_edits.dart';

/// Returns the new note (may be empty to remove it), or null if cancelled.
Future<String?> showNoteSheet(BuildContext context, PlanStop stop) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _NoteSheet(stop: stop),
  );
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.stop});
  final PlanStop stop;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _controller = TextEditingController(text: widget.stop.note);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Note for ${widget.stop.name}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('You both see this.', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(
            key: const Key('note-field'),
            controller: _controller,
            autofocus: true,
            maxLength: maxNoteLength,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(hintText: 'e.g. Bring a jacket, it gets windy up there'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: const Key('save-note'),
              onPressed: () => Navigator.of(context).pop(_controller.text),
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pick one of [options]. Returns null if dismissed.
Future<PlanStop?> showPickStopSheet(BuildContext context, {required String title, required List<PlanStop> options}) {
  return showModalBottomSheet<PlanStop>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          if (options.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Text('Nothing else fits that time. Try moving it, or add your own stop.'),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final o in options)
                  ListTile(
                    key: Key('pick-${o.refId}'),
                    leading: Text(o.emoji, style: const TextStyle(fontSize: 24)),
                    title: Text(o.name),
                    subtitle: Text([
                      if (o.area != null) o.area!,
                      '${o.minutes} min',
                      if (o.costForTwo > 0) '${rupees(o.costForTwo)} for two' else 'Free',
                    ].join(' · ')),
                    onTap: () => Navigator.of(context).pop(o),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// "Add a stop": any place (search), a suggestion, or your own. Returns the new stop or null.
Future<PlanStop?> showAddStopSheet(
  BuildContext context, {
  required List<PlanStop> suggestions,
  required String me,
  Future<List<PlaceResult>> Function(String query)? search,
}) {
  return showModalBottomSheet<PlanStop>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _AddStopSheet(suggestions: suggestions, me: me, search: search),
  );
}

/// A searched place as a stop: it has a location, so it's on the map and travel is worked out.
PlanStop placeStop(PlaceResult p, String addedBy) => PlanStop(
      id: 'a',
      kind: 'place',
      refId: p.placeId,
      name: p.name,
      area: p.address.split(',').first.trim(),
      emoji: '📍',
      lat: p.lat,
      lon: p.lon,
      minutes: 60,
      addedBy: addedBy,
    );

class _AddStopSheet extends StatefulWidget {
  const _AddStopSheet({required this.suggestions, required this.me, this.search});
  final List<PlanStop> suggestions;
  final String me;
  final Future<List<PlaceResult>> Function(String query)? search;

  @override
  State<_AddStopSheet> createState() => _AddStopSheetState();
}

class _AddStopSheetState extends State<_AddStopSheet> {
  final _name = TextEditingController();
  final _query = TextEditingController();
  int _minutes = 30;
  String? _error;
  String? _searchError;
  List<PlaceResult>? _results;
  bool _searching = false;

  @override
  void dispose() {
    _name.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final search = widget.search;
    if (search == null) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final r = await search(_query.text);
      if (mounted) setState(() => _results = r);
    } on PartnerFailure catch (e) {
      if (mounted) setState(() => _searchError = e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _addOwn() {
    try {
      Navigator.of(context).pop(customStop(_name.text, _minutes, widget.me));
    } on DayOutFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add a stop', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (widget.search != null) ...[
              Text('Any place', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              TextField(
                key: const Key('place-search'),
                controller: _query,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: 'Search, e.g. "botanical garden"',
                  errorText: _searchError,
                  suffixIcon: IconButton(
                    key: const Key('place-search-go'),
                    tooltip: 'Search',
                    onPressed: _searching ? null : _search,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              if (_results != null && _results!.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 6), child: Text('Nothing found. Try other words.')),
              for (final r in _results ?? const <PlaceResult>[])
                ListTile(
                  key: Key('place-${r.name}'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Text('📍', style: TextStyle(fontSize: 22)),
                  title: Text(r.name),
                  subtitle: Text(r.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).pop(placeStop(r, widget.me)),
                ),
              const SizedBox(height: 16),
            ],
            Text('Your own', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            TextField(
              key: const Key('custom-stop-name'),
              controller: _name,
              maxLength: maxCustomNameLength,
              decoration: InputDecoration(hintText: 'e.g. Ice cream at the corner shop', errorText: _error),
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final m in const [30, 60, 90, 120])
                  ChoiceChip(
                    key: Key('custom-minutes-$m'),
                    label: Text(m < 60 ? '$m min' : '${m ~/ 60}${m % 60 == 0 ? '' : '½'} h'),
                    selected: _minutes == m,
                    onSelected: (_) => setState(() => _minutes = m),
                  ),
                FilledButton(key: const Key('add-custom-stop'), onPressed: _addOwn, child: const Text('Add')),
              ],
            ),
            if (widget.suggestions.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Or something that fits at the end of the day', style: theme.textTheme.labelLarge),
              for (final o in widget.suggestions)
                ListTile(
                  key: Key('suggest-${o.refId}'),
                  contentPadding: EdgeInsets.zero,
                  leading: Text(o.emoji, style: const TextStyle(fontSize: 24)),
                  title: Text(o.name),
                  subtitle: Text([if (o.area != null) o.area!, '${o.minutes} min'].join(' · ')),
                  onTap: () => Navigator.of(context).pop(o),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
