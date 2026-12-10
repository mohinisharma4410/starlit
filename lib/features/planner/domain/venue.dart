import '../../matches/domain/feed_models.dart' show asStringMap;

List<String> _strings(Object? v) => v is List<Object?> ? v.whereType<String>().toList() : const [];
List<int> _ints(Object? v) => v is List<Object?> ? v.whereType<num>().map((n) => n.toInt()).toList() : const [];

/// A place to go on a date. Phase 4 uses fictional sample venues
/// (assets/data/venues_bengaluru.json); Phase 8 swaps in real partners.
class Venue {
  const Venue({
    required this.id,
    required this.name,
    required this.area,
    required this.address,
    required this.city,
    required this.lat,
    required this.lon,
    required this.utcOffsetMinutes,
    required this.cuisines,
    required this.vibes,
    required this.dietOptions,
    required this.allergyFriendly,
    required this.priceBand,
    required this.costForTwo,
    required this.rating,
    required this.opens,
    required this.closes,
    required this.closedOn,
    required this.highlights,
    required this.description,
    this.sample = false,
    this.category = '',
    this.partner = false,
    this.depositPaise = 0,
    this.public = true,
  });

  final String id;
  final String name;
  final String area;
  final String address;
  final String city;
  final double lat;
  final double lon;
  final int utcOffsetMinutes;
  final List<String> cuisines;
  final List<String> vibes;
  final List<String> dietOptions;
  final List<String> allergyFriendly;
  final String priceBand;
  final int costForTwo;
  final double rating;
  final String opens; // "HH:MM", venue-local
  final String closes;
  final List<int> closedOn; // ISO weekdays, 1 = Monday
  final List<String> highlights;
  final String description;
  final bool sample;

  /// cafe | rooftop | south_indian | italian | ... (used by Day Out to match meals).
  final String category;

  /// Takes table bookings through Starlit (set by the partner backend, Phase 8).
  final bool partner;
  final int depositPaise;

  /// A public place (Phase 9). Only public places can host a first date.
  final bool public;

  static Venue fromMap(String id, Object? raw) {
    final m = asStringMap(raw);
    return Venue(
      id: id,
      name: m['name'] as String? ?? '',
      area: m['area'] as String? ?? '',
      address: m['address'] as String? ?? '',
      city: m['city'] as String? ?? '',
      lat: (m['lat'] as num?)?.toDouble() ?? 0,
      lon: (m['lon'] as num?)?.toDouble() ?? 0,
      utcOffsetMinutes: (m['utcOffsetMinutes'] as num?)?.toInt() ?? 330,
      cuisines: _strings(m['cuisines']),
      vibes: _strings(m['vibes']),
      dietOptions: _strings(m['dietOptions']),
      allergyFriendly: _strings(m['allergyFriendly']),
      priceBand: m['priceBand'] as String? ?? '1000_2500',
      costForTwo: (m['costForTwo'] as num?)?.toInt() ?? 0,
      rating: (m['rating'] as num?)?.toDouble() ?? 3.0,
      opens: m['opens'] as String? ?? '09:00',
      closes: m['closes'] as String? ?? '22:00',
      closedOn: _ints(m['closedOn']),
      highlights: _strings(m['highlights']),
      description: m['description'] as String? ?? '',
      sample: m['sample'] == true,
      category: m['category'] as String? ?? '',
      partner: m['partner'] == true,
      depositPaise: (m['depositPaise'] as num?)?.toInt() ?? 0,
      public: m['public'] != false,
    );
  }
}

/// Mirrors functions/safety/first_dates.py: first dates only at public places,
/// and only at partner venues when `config/safety.firstDatePartnerOnly` is on.
bool firstDateAllowed(Venue v, {required bool partnerOnly}) => v.public && (!partnerOnly || v.partner);
