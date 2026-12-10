import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/planner/domain/date_plan.dart';
import 'package:starlit/features/shop/data/shop_data.dart';
import 'package:starlit/features/shop/domain/shop_models.dart';

/// Compares the Dart gift picks with the Python reference (functions/shop).
/// Regenerate fixtures with: python tools/shop/generate_fixtures.py
void main() {
  final items = parseShop(File(sampleShopAsset).readAsStringSync());
  final byId = {for (final it in items) it.id: it};
  final fx = jsonDecode(File('test/fixtures/shop_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (fx['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

  test('catalogue: 12 flowers + 12 chocolates, all samples', () {
    expect(items.where((i) => i.isFlower), hasLength(12));
    expect(items.where((i) => i.type == 'chocolate'), hasLength(12));
    expect(items.every((i) => i.sample && i.price > 0), isTrue);
  });

  test('picks match Python for ${cases.length} recipients', () {
    for (final (i, c) in cases.indexed) {
      final r = GiftRecipient.fromMap(c['recipient'] as Map<String, dynamic>);
      final e = c['expected'] as Map<String, dynamic>;
      final picks = pickGifts(items, r);
      expect(picks.flowers.map((x) => x.id).toList(), e['flowers'], reason: 'case $i flowers');
      expect(picks.chocolates.map((x) => x.id).toList(), e['chocolates'], reason: 'case $i chocolates');
      expect(picks.flowersNote, e['flowersNote'], reason: 'case $i flowersNote');
      expect(picks.chocolatesNote, e['chocolatesNote'], reason: 'case $i chocolatesNote');
      final matched = (e['matched'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List<dynamic>).cast<String>()));
      expect(picks.matched, matched, reason: 'case $i matched');
    }
  });

  test('safety rules', () {
    expect(isSafeFor(byId['hazelnut-praline']!, const GiftRecipient(allergies: ['nuts'])), isFalse);
    expect(isSafeFor(byId['milk-hearts']!, const GiftRecipient(diet: 'vegan')), isFalse);
    expect(isSafeFor(byId['dark-orange-thins']!, const GiftRecipient(diet: 'vegan')), isTrue);
    expect(isSafeFor(byId['caramel-brownie-bites']!, const GiftRecipient(diet: 'jain')), isFalse);
    expect(isSafeFor(byId['caramel-brownie-bites']!, const GiftRecipient(diet: 'egg')), isTrue);
    expect(isSafeFor(byId['classic-red-roses']!, const GiftRecipient(allergies: ['nuts'], diet: 'vegan')), isTrue);
  });

  test('Surprise parsing and summary', () {
    final s = Surprise.fromMap('d1', {
      'items': [
        {'itemId': 'sunflower-sunshine', 'name': 'Sunflower sunshine bunch', 'type': 'flower', 'price': 749, 'qty': 1},
        {'itemId': 'dark-70-duo', 'name': '70% dark bar duo', 'type': 'chocolate', 'price': 449, 'qty': 2},
      ],
      'total': 1647,
      'note': 'See you soon',
      'status': 'placed',
    });
    expect(s.isActive, isTrue);
    expect(s.quantities, {'sunflower-sunshine': 1, 'dark-70-duo': 2});
    expect(s.summary, '💐 Sunflower sunshine bunch, 🍫 70% dark bar duo ×2');
    expect(Surprise.fromMap('d1', {'status': 'cancelled'}).isActive, isFalse);
  });

  group('demo orders', () {
    DatePlan date({Duration inFuture = const Duration(days: 1), String status = 'accepted'}) => DatePlan(
          id: 'd1', pairId: 'p', users: const ['me', 'm5'], names: const {'m5': 'Karan'}, venueId: 'v',
          venueName: 'Bean & Bloom', venueArea: 'Indiranagar', costForTwo: 1200,
          slot: DateTime.now().add(inFuture), proposedBy: 'me', status: status,
        );

    DemoOrdersRepository repo(DatePlan d, {GiftRecipient recipient = const GiftRecipient()}) => DemoOrdersRepository(
          myUid: () => 'me',
          dateById: (id) async => id == d.id ? d : null,
          recipientOf: (uid) async => recipient,
          catalogue: () async => items,
        );

    test('place, replace and remove; prices from the catalogue', () async {
      final r = repo(date());
      await r.place('d1', {'sunflower-sunshine': 1, 'dark-70-duo': 2}, note: 'Hi');
      var s = await r.watch('me', 'd1').first;
      expect(s!.total, 749 + 2 * 449);
      await r.place('d1', {'single-rose': 1});
      s = await r.watch('me', 'd1').first;
      expect(s!.quantities, {'single-rose': 1});
      await r.place('d1', {});
      expect((await r.watch('me', 'd1').first)!.isActive, isFalse);
      expect(await r.watch('m5', 'd1').first, isNull, reason: "Karan can't see it");
    });

    test('refuses unsafe items, too many, and last-minute surprises', () async {
      final r = repo(date(), recipient: const GiftRecipient(allergies: ['nuts']));
      await expectLater(() => r.place('d1', {'hazelnut-praline': 1}), throwsA(isA<ShopFailure>()));
      await expectLater(() => r.place('d1', {'single-rose': 4}), throwsA(isA<ShopFailure>()));
      await expectLater(() => r.place('d1', {'single-rose': 3, 'gerbera-rainbow': 3, 'dark-70-duo': 1}), throwsA(isA<ShopFailure>()));
      final late = repo(date(inFuture: const Duration(hours: 2)));
      await expectLater(() => late.place('d1', {'single-rose': 1}), throwsA(isA<ShopFailure>()));
      final cancelled = repo(date(status: 'cancelled'));
      await expectLater(() => cancelled.place('d1', {'single-rose': 1}), throwsA(isA<ShopFailure>()));
    });
  });
}
