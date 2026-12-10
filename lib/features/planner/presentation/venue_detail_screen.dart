import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/router.dart';
import '../../chat/application/chat_providers.dart';
import '../../profile/domain/profile_options.dart';
import '../application/planner_providers.dart';
import '../domain/date_plan.dart';
import '../domain/venue.dart';
import '../domain/venue_scoring.dart';
import 'widgets/slot_picker.dart';
import 'widgets/venue_card.dart';

const _weekdayNames = ['Mondays', 'Tuesdays', 'Wednesdays', 'Thursdays', 'Fridays', 'Saturdays', 'Sundays'];

/// /plan/venue/:venueId?with={pairId}
class VenueDetailScreen extends ConsumerStatefulWidget {
  const VenueDetailScreen({super.key, required this.venueId, this.pairId});
  final String venueId;
  final String? pairId;

  @override
  ConsumerState<VenueDetailScreen> createState() => _VenueDetailScreenState();
}

class _VenueDetailScreenState extends ConsumerState<VenueDetailScreen> {
  DateTime? _slot;
  bool _sending = false;

  Future<void> _invite(Venue venue) async {
    final pairId = widget.pairId;
    final slot = _slot;
    if (pairId == null || slot == null) return;
    setState(() => _sending = true);
    try {
      await ref.read(datesRepositoryProvider).propose(pairId: pairId, venueId: venue.id, slot: slot);
      if (mounted) context.go(Routes.chat(pairId));
    } on DateFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openMaps(Venue v) async {
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=${v.lat},${v.lon}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final venueAsync = ref.watch(venueByIdProvider(widget.venueId));
    final pair = widget.pairId == null ? null : ref.watch(pairByIdProvider(widget.pairId!));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(),
      body: venueAsync.when<Widget>(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text("Couldn't load this place.")),
        data: (venue) {
          if (venue == null) return const Center(child: Text("This place isn't available any more."));
          final ranked = pair == null ? null : ref.watch(rankedVenuesProvider(pair.id)).valueOrNull;
          final mine = ranked?.where((r) => r.venue.id == venue.id).firstOrNull;
          final them = pair == null ? null : ref.watch(otherTasteProvider(pair.otherUid)).valueOrNull;
          final preferred = {...ref.watch(myTasteProvider).times, ...?them?.times}.toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              Text(venue.name, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                '${venue.area} · ★ ${venue.rating.toStringAsFixed(1)} · ${rupees(venue.costForTwo)} for two',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Text(venue.description, style: theme.textTheme.bodyLarge),
              if (mine != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Chip(label: Text('${mine.score.fit}% fit for you two')),
                    for (final r in mine.reasons) Chip(label: Text(r)),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              _Section(title: 'Try', lines: venue.highlights),
              _Section(title: 'Food', lines: [
                cuisineLine(venue),
                'Options: ${venue.dietOptions.map((d) => labelFor(ProfileOptions.diets, d)).join(', ')}',
                if (venue.allergyFriendly.isNotEmpty)
                  'Can cater for: ${venue.allergyFriendly.map((a) => labelFor(ProfileOptions.allergies, a).toLowerCase()).join(', ')} allergies',
              ]),
              _Section(title: 'Hours', lines: [
                '${venue.opens} – ${venue.closes}',
                if (venue.closedOn.isNotEmpty)
                  'Closed ${venue.closedOn.map((d) => _weekdayNames[d - 1]).join(', ')}',
              ]),
              _Section(title: 'Where', lines: [venue.address]),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _openMaps(venue),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Open in Maps'),
                ),
              ),
              if (venue.sample)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Sample venue for testing. Real partner places arrive later.',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              const Divider(height: 40),
              if (pair == null)
                Text('Open this from a match to invite them here.', style: theme.textTheme.bodyMedium)
              else ...[
                Text('Pick a time with ${pair.otherName}', style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                SlotPicker(
                  venue: venue,
                  now: DateTime.now(),
                  selected: _slot,
                  preferredTimes: preferred,
                  onSelected: (s) => setState(() => _slot = s),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('send-invite'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _slot == null || _sending ? null : () => _invite(venue),
                  icon: const Icon(Icons.favorite_rounded),
                  label: Text(_slot == null
                      ? 'Pick a time'
                      : 'Invite ${pair.otherName} · ${formatSlot(_slot!, utcOffsetMinutes: venue.utcOffsetMinutes)}'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final l in lines) Text(l, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
