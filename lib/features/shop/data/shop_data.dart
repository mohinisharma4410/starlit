import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart';

import '../../../core/firestore_convert.dart';
import '../../partners/domain/partner_models.dart';
import '../../planner/domain/date_plan.dart';
import '../domain/shop_models.dart';

const sampleShopAsset = 'assets/data/shop_bengaluru.json';

List<ShopItem> parseShop(String json) {
  final list = (jsonDecode(json) as Map<String, dynamic>)['items'] as List<dynamic>;
  return [for (final raw in list) ShopItem.fromMap((raw as Map<String, dynamic>)['id'] as String, raw)];
}

// ------------------------------------------------------------ catalogue

class AssetShopRepository implements ShopRepository {
  AssetShopRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;
  final AssetBundle _bundle;
  List<ShopItem>? _cache;

  @override
  Future<List<ShopItem>> catalogue() async => _cache ??= parseShop(await _bundle.loadString(sampleShopAsset));
}

class FirestoreShopRepository implements ShopRepository {
  FirestoreShopRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;
  final FirebaseFirestore _db;
  List<ShopItem>? _cache;

  @override
  Future<List<ShopItem>> catalogue() async {
    if (_cache != null) return _cache!;
    final snap = await _db.collection('shopItems').get();
    return _cache = [for (final d in snap.docs) ShopItem.fromMap(d.id, d.data())];
  }
}

// --------------------------------------------------------------- orders

/// Orders go through the place_order function (it prices items from the
/// catalogue and re-checks allergies). The buyer reads their own order doc.
class FirebaseOrdersRepository implements OrdersRepository {
  FirebaseOrdersRepository({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: 'asia-south1'),
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;

  @override
  Stream<Surprise?> watch(String uid, String dateId) =>
      _db.collection('users').doc(uid).collection('orders').doc(dateId).snapshots().map((s) {
        final data = s.data();
        return data == null ? null : Surprise.fromMap(s.id, plainDoc(data));
      });

  @override
  Future<void> place(String dateId, Map<String, int> items, {String note = ''}) async {
    try {
      await _functions.httpsCallable('place_order').call<Object?>({
        'dateId': dateId,
        'items': [for (final e in items.entries) {'itemId': e.key, 'qty': e.value}],
        'note': note,
      });
    } on FirebaseFunctionsException catch (e) {
      throw ShopFailure(e.message?.isNotEmpty == true && e.code != 'internal'
          ? e.message!
          : 'Something went wrong. Please try again.');
    }
  }
}

/// Demo mode: same rules as place_order, kept in memory.
class DemoOrdersRepository implements OrdersRepository {
  DemoOrdersRepository({
    required this.myUid,
    required this.dateById,
    required this.recipientOf,
    required this.catalogue,
  });

  final String Function() myUid;
  final Future<DatePlan?> Function(String dateId) dateById;
  final Future<GiftRecipient> Function(String uid) recipientOf;
  final Future<List<ShopItem>> Function() catalogue;

  final _orders = <String, Surprise>{}; // "$uid/$dateId"
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<Surprise?> watch(String uid, String dateId) async* {
    yield _orders['$uid/$dateId'];
    yield* _changes.stream.map((_) => _orders['$uid/$dateId']);
  }

  /// What the backend writes to the order when it's paid for (Phase 8).
  void setPayment(String uid, String dateId, GiftPayment payment) {
    final o = _orders['$uid/$dateId'];
    if (o == null) return;
    _orders['$uid/$dateId'] = o.withPayment(payment);
    _changes.add(null);
  }

  /// My order for [dateId], if any.
  Surprise? orderOf(String uid, String dateId) => _orders['$uid/$dateId'];

  @override
  Future<void> place(String dateId, Map<String, int> items, {String note = ''}) async {
    final me = myUid();
    final paid = _orders['$me/$dateId']?.payment?.isPaid ?? false;
    if (paid) throw const ShopFailure('This surprise is already paid for, so it can\'t be changed.');
    final d = await dateById(dateId);
    final now = DateTime.now();
    if (d == null || !d.users.contains(me)) throw const ShopFailure("That date isn't available.");
    if (!d.isUpcoming(now)) throw const ShopFailure("This date isn't coming up any more.");
    if (items.isEmpty) {
      _orders['$me/$dateId'] = Surprise(dateId: dateId, items: const [], total: 0, note: '', status: 'cancelled');
      _changes.add(null);
      return;
    }
    if (d.slot.difference(now) < surpriseCutoff) {
      throw const ShopFailure("It's too close to the date to arrange this. Surprises need 3 hours.");
    }
    if (items.values.any((q) => q < 1 || q > maxQtyEach)) throw const ShopFailure('Up to $maxQtyEach of each item.');
    if (items.values.fold(0, (a, b) => a + b) > maxQtyTotal) {
      throw const ShopFailure('Up to $maxQtyTotal items per surprise.');
    }
    if (note.length > maxNote) throw const ShopFailure('Card message can be up to $maxNote characters.');
    final all = {for (final it in await catalogue()) it.id: it};
    final recipient = await recipientOf(d.otherUid(me));
    final lines = <SurpriseLine>[];
    for (final e in items.entries) {
      final it = all[e.key];
      if (it == null) throw const ShopFailure("Some items aren't available any more.");
      if (!isSafeFor(it, recipient)) {
        throw ShopFailure("${it.name} isn't suitable for ${d.otherName(me)}'s diet or allergies.");
      }
      lines.add(SurpriseLine(itemId: it.id, name: it.name, type: it.type, price: it.price, qty: e.value));
    }
    _orders['$me/$dateId'] = Surprise(
      dateId: dateId,
      items: lines,
      total: lines.fold(0, (a, l) => a + l.lineTotal),
      note: note.trim(),
      status: 'placed',
    );
    _changes.add(null);
  }
}
