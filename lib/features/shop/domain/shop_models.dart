import '../../matches/domain/feed_models.dart' show asStringMap;
import '../../partners/domain/partner_models.dart';
import '../../profile/domain/user_profile.dart';

List<String> _strings(Object? v) => v is List<Object?> ? v.whereType<String>().toList() : const [];

/// A flower or chocolate item. Phase 5 uses a fictional sample catalogue
/// (assets/data/shop_bengaluru.json); real florists/chocolatiers come in Phase 8.
class ShopItem {
  const ShopItem({
    required this.id,
    required this.type,
    required this.name,
    required this.tags,
    required this.price,
    required this.description,
    required this.vendor,
    this.contains = const [],
    this.vegan = false,
    this.sample = false,
  });

  final String id;
  final String type; // flower | chocolate
  final String name;
  final List<String> tags; // flower / chocolate option ids
  final int price; // ₹
  final String description;
  final String vendor;
  final List<String> contains; // nuts | dairy | gluten | soy | egg
  final bool vegan;
  final bool sample;

  bool get isFlower => type == 'flower';

  static ShopItem fromMap(String id, Object? raw) {
    final m = asStringMap(raw);
    return ShopItem(
      id: id,
      type: m['type'] as String? ?? 'flower',
      name: m['name'] as String? ?? '',
      tags: _strings(m['tags']),
      price: (m['price'] as num?)?.toInt() ?? 0,
      description: m['description'] as String? ?? '',
      vendor: m['vendor'] as String? ?? '',
      contains: _strings(m['contains']),
      vegan: m['vegan'] == true,
      sample: m['sample'] == true,
    );
  }
}

/// What we know about the person receiving the surprise.
class GiftRecipient {
  const GiftRecipient({this.flowers = const [], this.chocolates = const [], this.allergies = const [], this.diet});

  final List<String> flowers;
  final List<String> chocolates;
  final List<String> allergies;
  final String? diet;

  factory GiftRecipient.fromProfile(UserProfile p) => GiftRecipient(
        flowers: p.littleThings.flowers,
        chocolates: p.littleThings.chocolates,
        allergies: p.food.allergies,
        diet: p.food.diet,
      );

  factory GiftRecipient.fromMap(Map<String, dynamic> m) => GiftRecipient(
        flowers: _strings(m['flowers']),
        chocolates: _strings(m['chocolates']),
        allergies: _strings(m['allergies']),
        diet: m['diet'] as String?,
      );
}

// --------------------------------------------------------------- picks
// 1:1 port of functions/shop/gifts.py (pick_gifts / is_safe_for), checked
// against test/fixtures/shop_vectors.json.

const _noEggDiets = {'veg', 'jain', 'vegan'};

bool isSafeFor(ShopItem item, GiftRecipient r) {
  if (item.type != 'chocolate') return true;
  if (item.contains.any(r.allergies.contains)) return false;
  if (r.diet == 'vegan' && !item.vegan) return false;
  if (_noEggDiets.contains(r.diet) && item.contains.contains('egg')) return false;
  return true;
}

class GiftPicks {
  const GiftPicks({
    required this.flowers,
    required this.chocolates,
    required this.flowersNote,
    required this.chocolatesNote,
    required this.matched,
  });

  final List<ShopItem> flowers;
  final List<ShopItem> chocolates;

  /// null, "not_into" (they said it's not their thing) or "no_favourites".
  final String? flowersNote;
  final String? chocolatesNote;

  /// item id -> the recipient's favourites it matches.
  final Map<String, List<String>> matched;
}

GiftPicks pickGifts(List<ShopItem> items, GiftRecipient r) {
  final matched = <String, List<String>>{};
  List<ShopItem> rank(String kind, List<String> likes) {
    final scored = <(int, ShopItem)>[];
    for (final it in items) {
      if (it.type != kind || !isSafeFor(it, r)) continue;
      final hits = it.tags.where(likes.contains).toList();
      if (hits.isNotEmpty) matched[it.id] = hits;
      final score = hits.isNotEmpty ? 2 : (kind == 'flower' && it.tags.contains('mixed') ? 1 : 0);
      scored.add((score, it));
    }
    scored.sort((a, b) {
      if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
      if (a.$2.price != b.$2.price) return a.$2.price.compareTo(b.$2.price);
      final byName = a.$2.name.compareTo(b.$2.name);
      return byName != 0 ? byName : a.$2.id.compareTo(b.$2.id);
    });
    return [for (final s in scored) s.$2];
  }

  String? note(List<String> likes) => likes.contains('none') ? 'not_into' : (likes.isEmpty ? 'no_favourites' : null);

  return GiftPicks(
    flowers: r.flowers.contains('none') ? const [] : rank('flower', r.flowers),
    chocolates: r.chocolates.contains('none') ? const [] : rank('chocolate', r.chocolates),
    flowersNote: note(r.flowers),
    chocolatesNote: note(r.chocolates),
    matched: matched,
  );
}

// -------------------------------------------------------------- orders

const surpriseCutoff = Duration(hours: 3);
const maxQtyEach = 3;
const maxQtyTotal = 6;
const maxNote = 120;

class SurpriseLine {
  const SurpriseLine({required this.itemId, required this.name, required this.type, required this.price, required this.qty});
  final String itemId;
  final String name;
  final String type;
  final int price;
  final int qty;

  int get lineTotal => price * qty;
}

/// users/{buyer}/orders/{dateId}. Only the buyer can read it.
class Surprise {
  const Surprise({
    required this.dateId,
    required this.items,
    required this.total,
    required this.note,
    required this.status,
    this.payment,
  });

  final String dateId;
  final List<SurpriseLine> items;
  final int total;
  final String note;

  /// placed | cancelled
  final String status;

  /// Paying for it (Phase 8; written by the backend). null = not paid yet.
  final GiftPayment? payment;

  Surprise withPayment(GiftPayment p) =>
      Surprise(dateId: dateId, items: items, total: total, note: note, status: status, payment: p);

  bool get isActive => status == 'placed' && items.isNotEmpty;

  Map<String, int> get quantities => {for (final l in items) l.itemId: l.qty};

  /// "🌻 Sunflower sunshine bunch, 🍫 70% dark bar duo ×2"
  String get summary => items
      .map((l) => '${l.type == 'flower' ? '💐' : '🍫'} ${l.name}${l.qty > 1 ? ' ×${l.qty}' : ''}')
      .join(', ');

  static SurpriseLine _line(Map<String, dynamic> l) => SurpriseLine(
        itemId: l['itemId'] as String? ?? '',
        name: l['name'] as String? ?? '',
        type: l['type'] as String? ?? 'flower',
        price: (l['price'] as num?)?.toInt() ?? 0,
        qty: (l['qty'] as num?)?.toInt() ?? 1,
      );

  static Surprise fromMap(String dateId, Map<String, dynamic> m) {
    final lines = m['items'] is List<Object?> ? (m['items'] as List<Object?>) : const <Object?>[];
    return Surprise(
      dateId: dateId,
      items: [for (final raw in lines) _line(asStringMap(raw))],
      total: (m['total'] as num?)?.toInt() ?? 0,
      note: m['note'] as String? ?? '',
      status: m['status'] as String? ?? 'placed',
      payment: GiftPayment.fromMap(m['payment']),
    );
  }
}

class ShopFailure implements Exception {
  const ShopFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class ShopRepository {
  Future<List<ShopItem>> catalogue();
}

abstract class OrdersRepository {
  /// The signed-in user's own surprise for a date (null if none).
  Stream<Surprise?> watch(String uid, String dateId);

  /// Place or replace. An empty [items] map removes the surprise.
  Future<void> place(String dateId, Map<String, int> items, {String note = ''});
}
