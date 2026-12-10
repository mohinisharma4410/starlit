import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../planner/application/planner_providers.dart';
import '../../planner/domain/date_plan.dart';
import '../../planner/domain/venue_scoring.dart';
import '../../planner/presentation/widgets/venue_card.dart' show rupees;
import '../../profile/domain/profile_options.dart';
import '../application/shop_providers.dart';
import '../domain/shop_models.dart';

/// /plan/date/:dateId/surprise. Flowers and chocolates waiting at the table.
/// Only the buyer ever sees this; the match finds out at the date.
class SurpriseScreen extends ConsumerStatefulWidget {
  const SurpriseScreen({super.key, required this.dateId});
  final String dateId;

  @override
  ConsumerState<SurpriseScreen> createState() => _SurpriseScreenState();
}

class _SurpriseScreenState extends ConsumerState<SurpriseScreen> {
  Map<String, int>? _cart; // null until the existing order (if any) has loaded
  final _note = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  int get _count => (_cart ?? const {}).values.fold(0, (a, b) => a + b);

  void _setQty(String id, int qty) {
    final next = {...?_cart};
    if (qty <= 0) {
      next.remove(id);
    } else {
      if (qty > maxQtyEach || _count - (next[id] ?? 0) + qty > maxQtyTotal) return;
      next[id] = qty;
    }
    setState(() => _cart = next);
  }

  Future<void> _save(DatePlan date, bool hadOrder) async {
    final cart = _cart ?? const <String, int>{};
    if (cart.isEmpty && !hadOrder) return;
    setState(() => _saving = true);
    try {
      await ref.read(ordersRepositoryProvider).place(widget.dateId, cart, note: _note.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(cart.isEmpty ? 'Surprise removed' : '💐 All set! It will be waiting at ${date.venueName}.'),
      ));
      Navigator.of(context).pop();
    } on ShopFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    final date = ref.watch(dateProvider(widget.dateId)).valueOrNull;
    final existing = ref.watch(mySurpriseProvider(widget.dateId));
    final catalogue = ref.watch(catalogueProvider).valueOrNull;
    final theme = Theme.of(context);

    if (date == null || catalogue == null || existing.isLoading) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final current = existing.valueOrNull;
    final hadOrder = current?.isActive ?? false;
    if (_cart == null) {
      // First build with data: start from what they already chose.
      _cart = hadOrder ? current!.quantities : <String, int>{};
      if (hadOrder) _note.text = current!.note;
    }

    final them = date.otherName(me);
    final recipient = ref.watch(giftRecipientProvider(date.otherUid(me))).valueOrNull ?? const GiftRecipient();
    final picks = pickGifts(catalogue, recipient);
    final now = DateTime.now();
    final tooLate = date.slot.difference(now) < surpriseCutoff;
    final byId = {for (final it in catalogue) it.id: it};
    final total = (_cart ?? const {}).entries.fold(0, (sum, e) => sum + (byId[e.key]?.price ?? 0) * e.value);

    return Scaffold(
      appBar: AppBar(title: Text('A surprise for $them')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Waiting at ${date.venueName} · ${formatSlot(date.slot, utcOffsetMinutes: date.utcOffsetMinutes)}',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text("🤫 $them won't see this until the date.", style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          if (tooLate)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                "It's too close to the date to arrange flowers or chocolates (they need 3 hours).",
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
              ),
            ),
          _GiftSection(
            title: 'Flowers',
            items: picks.flowers,
            note: _noteText(picks.flowersNote, them, 'flowers'),
            reason: (it) => _reason(picks, it, them, ProfileOptions.flowers),
            qty: (id) => _cart?[id] ?? 0,
            onQty: tooLate ? null : _setQty,
          ),
          _GiftSection(
            title: 'Chocolates',
            items: picks.chocolates,
            note: _noteText(picks.chocolatesNote, them, 'chocolate') ??
                (recipient.allergies.isNotEmpty || {'veg', 'jain', 'vegan'}.contains(recipient.diet)
                    ? "Only showing chocolates that suit $them's diet and allergies."
                    : null),
            reason: (it) => _reason(picks, it, them, ProfileOptions.chocolates),
            qty: (id) => _cart?[id] ?? 0,
            onQty: tooLate ? null : _setQty,
          ),
          const SizedBox(height: 20),
          Text('Card message', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            key: const Key('surprise-note'),
            controller: _note,
            maxLength: maxNote,
            maxLines: 2,
            enabled: !tooLate,
            decoration: InputDecoration(
              hintText: 'Can\'t wait to meet you ✨',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          Text(
            'Sample florist and chocolatier for testing. Payment arrives in a later update; nothing is charged.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            key: const Key('save-surprise'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _saving || tooLate || (_count == 0 && !hadOrder) ? null : () => _save(date, hadOrder),
            child: Text(_count == 0
                ? (hadOrder ? 'Remove surprise' : 'Pick something')
                : 'Have it waiting · ${rupees(total)}'),
          ),
        ),
      ),
    );
  }

  static String? _noteText(String? code, String them, String what) => switch (code) {
        'not_into' => "$them said $what aren't their thing, so we've left these out.",
        'no_favourites' => "$them didn't pick favourites, so here are our best sellers.",
        _ => null,
      };

  static String? _reason(GiftPicks picks, ShopItem it, String them, List<ChoiceOption> options) {
    final hits = picks.matched[it.id];
    if (hits == null || hits.isEmpty) return null;
    final label = labelFor(options, hits.first);
    return it.isFlower ? '$them loves ${label.toLowerCase()}' : '$them\'s favourite: ${label.toLowerCase()}';
  }
}

class _GiftSection extends StatelessWidget {
  const _GiftSection({
    required this.title,
    required this.items,
    required this.note,
    required this.reason,
    required this.qty,
    required this.onQty,
  });

  final String title;
  final List<ShopItem> items;
  final String? note;
  final String? Function(ShopItem) reason;
  final int Function(String id) qty;
  final void Function(String id, int qty)? onQty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(title, style: theme.textTheme.titleLarge),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(note!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        const SizedBox(height: 8),
        for (final it in items.take(6)) _GiftTile(item: it, reason: reason(it), qty: qty(it.id), onQty: onQty),
      ],
    );
  }
}

class _GiftTile extends StatelessWidget {
  const _GiftTile({required this.item, required this.reason, required this.qty, required this.onQty});
  final ShopItem item;
  final String? reason;
  final int qty;
  final void Function(String id, int qty)? onQty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: ValueKey('gift-${item.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: qty > 0 ? scheme.tertiary : scheme.outlineVariant, width: qty > 0 ? 2 : 1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text(item.isFlower ? '💐' : '🍫', style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: theme.textTheme.titleSmall),
                Text('${rupees(item.price)} · ${item.description}',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                if (reason != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('✨ $reason', style: theme.textTheme.labelMedium?.copyWith(color: scheme.tertiary)),
                  ),
              ],
            ),
          ),
          if (qty == 0)
            IconButton.filledTonal(
              key: ValueKey('add-${item.id}'),
              tooltip: 'Add',
              onPressed: onQty == null ? null : () => onQty!(item.id, 1),
              icon: const Icon(Icons.add),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Less',
                  onPressed: onQty == null ? null : () => onQty!(item.id, qty - 1),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('$qty', style: theme.textTheme.titleMedium),
                IconButton(
                  tooltip: 'More',
                  onPressed: onQty == null ? null : () => onQty!(item.id, qty + 1),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
