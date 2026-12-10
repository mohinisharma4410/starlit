import 'dart:math' as math;

import '../../profile/domain/profile_options.dart';
import '../../profile/domain/user_profile.dart';
import 'venue.dart';

// 1:1 port of functions/planner/venues.py, checked against
// test/fixtures/planner_vectors.json (python tools/planner/generate_fixtures.py).

const budgets = ['lt1000', '1000_2500', '2500_5000', 'gt5000'];

/// A diet needs the venue to offer this; non-vegetarians can eat anywhere.
const dietNeeds = {'veg': 'veg', 'egg': 'veg', 'vegan': 'vegan', 'jain': 'jain'};

const nearKm = 15.0;

/// What one person brings to the table when choosing a place.
class Taste {
  const Taste({
    this.diet,
    this.cuisines = const [],
    this.allergies = const [],
    this.budget,
    this.vibes = const [],
    this.times = const [],
    this.hobbies = const [],
    this.lat,
    this.lon,
  });

  final String? diet;
  final List<String> cuisines;
  final List<String> allergies;
  final String? budget;
  final List<String> vibes;
  final List<String> times; // brunch | afternoon | evening | late
  final List<String> hobbies; // used by Day Out (Phase 7)
  final double? lat;
  final double? lon;

  factory Taste.fromProfile(UserProfile p) => Taste(
        diet: p.food.diet,
        cuisines: p.food.cuisines,
        allergies: p.food.allergies,
        budget: p.date.budget,
        vibes: p.date.vibes,
        times: p.date.times,
        hobbies: p.littleThings.hobbies,
        lat: p.city?.lat,
        lon: p.city?.lon,
      );

  factory Taste.fromMap(Map<String, dynamic> m) {
    List<String> s(Object? v) => v is List<Object?> ? v.whereType<String>().toList() : const [];
    return Taste(
      diet: m['diet'] as String?,
      cuisines: s(m['cuisines']),
      allergies: s(m['allergies']),
      budget: m['budget'] as String?,
      vibes: s(m['vibes']),
      hobbies: s(m['hobbies']),
      lat: (m['lat'] as num?)?.toDouble(),
      lon: (m['lon'] as num?)?.toDouble(),
    );
  }
}

class VenueScore {
  const VenueScore({
    required this.fit,
    required this.distanceKm,
    required this.cuisine,
    required this.vibe,
    required this.budget,
    required this.distance,
    required this.rating,
  });

  final int fit; // 0-100
  final double distanceKm;
  final double cuisine;
  final double vibe;
  final double budget;
  final double distance;
  final double rating;
}

class RankedVenue {
  const RankedVenue(this.venue, this.score, this.reasons);
  final Venue venue;
  final VenueScore score;
  final List<String> reasons;
}

double _rad(double d) => d * (math.pi / 180);

double haversineKm(double lat1, double lon1, double lat2, double lon2) {
  final p1 = _rad(lat1), p2 = _rad(lat2);
  final dp = _rad(lat2 - lat1), dl = _rad(lon2 - lon1);
  final s1 = math.sin(dp / 2), s2 = math.sin(dl / 2);
  final h = s1 * s1 + math.cos(p1) * math.cos(p2) * s2 * s2;
  return 6371.0 * 2 * math.asin(math.sqrt(h));
}

bool passesHardFilters(Venue v, List<Taste> people) {
  for (final p in people) {
    final need = dietNeeds[p.diet];
    if (need != null && !v.dietOptions.contains(need)) return false;
  }
  final allergies = {for (final p in people) ...p.allergies};
  return allergies.every(v.allergyFriendly.contains);
}

/// Shared by the Day Out engine. [both] if something you both like is there,
/// [either] if something one of you likes is, else 0.
double overlapScore(List<String> items, List<String> a, List<String> b, double both, double either) =>
    _overlap(items, a, b, both, either);

double _overlap(List<String> venueItems, List<String> a, List<String> b, double both, double either) {
  final shared = a.where((x) => b.contains(x) && x != 'none');
  if (shared.any(venueItems.contains)) return both;
  if ({...a, ...b}.any(venueItems.contains)) return either;
  return 0.0;
}

VenueScore? scoreVenue(Venue v, Taste a, Taste b) {
  if (!passesHardFilters(v, [a, b])) return null;

  final cuisine = _overlap(v.cuisines, a.cuisines, b.cuisines, 1.0, 0.5);
  final vibe = _overlap(v.vibes, a.vibes, b.vibes, 1.0, 0.6);

  final vi = budgets.indexOf(v.priceBand);
  final fits = [
    for (final p in [a, b])
      if (budgets.contains(p.budget)) math.max(0.0, 1.0 - 0.5 * (budgets.indexOf(p.budget!) - vi).abs()),
  ];
  final budget = fits.isEmpty ? 0.5 : fits.reduce((x, y) => x + y) / fits.length;

  final pts = [
    for (final p in [a, b])
      if (p.lat != null && p.lon != null) (p.lat!, p.lon!),
  ];
  final double km;
  if (pts.isEmpty) {
    km = nearKm;
  } else {
    var sumLat = 0.0, sumLon = 0.0;
    for (final (la, lo) in pts) {
      sumLat += la;
      sumLon += lo;
    }
    km = haversineKm(sumLat / pts.length, sumLon / pts.length, v.lat, v.lon);
  }
  final distance = math.max(0.0, 1.0 - km / nearKm);
  final rating = math.min(1.0, math.max(0.0, (v.rating - 3.0) / 2.0));

  final total = 0.35 * cuisine + 0.20 + 0.15 * vibe + 0.15 * budget + 0.10 * distance + 0.05 * rating;
  return VenueScore(
    fit: (total * 100 + 0.5).floor(),
    distanceKm: (km * 10).round() / 10,
    cuisine: cuisine,
    vibe: vibe,
    budget: budget,
    distance: distance,
    rating: rating,
  );
}

/// Why this place, in a few friendly chips. Max 4.
List<String> venueReasons(Venue v, VenueScore s, Taste a, Taste b) {
  final out = <String>[];
  final shared = a.cuisines.where((c) => b.cuisines.contains(c) && v.cuisines.contains(c)).toList();
  final either = {...a.cuisines, ...b.cuisines}.where(v.cuisines.contains).toList();
  if (shared.isNotEmpty) {
    out.add('You both love ${labelFor(ProfileOptions.cuisines, shared.first)}');
  } else if (either.isNotEmpty) {
    out.add('Great ${labelFor(ProfileOptions.cuisines, either.first)}');
  }
  final diets = {a.diet, b.diet};
  if (diets.contains('jain') && v.dietOptions.contains('jain')) {
    out.add('Jain options');
  } else if (diets.contains('vegan') && v.dietOptions.contains('vegan')) {
    out.add('Vegan options');
  } else if ((diets.contains('veg') || diets.contains('egg')) && !v.dietOptions.contains('nonveg')) {
    out.add('Pure veg kitchen');
  }
  final allergies = {...a.allergies, ...b.allergies};
  if (allergies.isNotEmpty) {
    out.add('Allergy-aware: ${allergies.map((x) => labelFor(ProfileOptions.allergies, x).toLowerCase()).join(', ')}');
  }
  final sharedVibe = a.vibes.where((x) => b.vibes.contains(x) && v.vibes.contains(x)).toList();
  if (sharedVibe.isNotEmpty) out.add('${labelFor(ProfileOptions.vibes, sharedVibe.first)} vibe');
  if (s.budget == 1.0) out.add('Fits both budgets');
  if (s.distanceKm <= 5) out.add('${s.distanceKm.toStringAsFixed(1)} km from you both');
  if (v.rating >= 4.5) out.add('★ ${v.rating.toStringAsFixed(1)}');
  return out.take(4).toList();
}

List<RankedVenue> rankVenues(List<Venue> venues, Taste a, Taste b) {
  final ranked = <RankedVenue>[
    for (final v in venues)
      if (scoreVenue(v, a, b) case final s?) RankedVenue(v, s, venueReasons(v, s, a, b)),
  ];
  ranked.sort((x, y) {
    final byFit = y.score.fit.compareTo(x.score.fit);
    if (byFit != 0) return byFit;
    final byKm = x.score.distanceKm.compareTo(y.score.distanceKm);
    return byKm != 0 ? byKm : x.venue.name.compareTo(y.venue.name);
  });
  return ranked;
}

// ------------------------------------------------------------------- slots

const slotStep = Duration(minutes: 30);
const lastSlotBeforeClose = Duration(minutes: 60);
const minLead = Duration(hours: 2);
const maxAheadDays = 14;

(int, int) _hm(String s) {
  final parts = s.split(':');
  return (int.parse(parts[0]), int.parse(parts[1]));
}

/// Venue-local wall time on [day] as an absolute (UTC) instant.
DateTime venueTime(Venue v, DateTime day, int hour, int minute) =>
    DateTime.utc(day.year, day.month, day.day, hour, minute).subtract(Duration(minutes: v.utcOffsetMinutes));

/// The venue-local calendar date of an instant.
DateTime venueDay(Venue v, DateTime instant) {
  final local = instant.toUtc().add(Duration(minutes: v.utcOffsetMinutes));
  return DateTime.utc(local.year, local.month, local.day);
}

/// Bookable start times (UTC) on venue-local [day]: every 30 min from opening
/// until an hour before closing, at least 2 hours from [now].
List<DateTime> slotsForDay(Venue v, DateTime day, DateTime now) {
  if (v.closedOn.contains(DateTime.utc(day.year, day.month, day.day).weekday)) return const [];
  final (oh, om) = _hm(v.opens);
  final (ch, cm) = _hm(v.closes);
  var t = venueTime(v, day, oh, om);
  final last = venueTime(v, day, ch, cm).subtract(lastSlotBeforeClose);
  final out = <DateTime>[];
  while (!t.isAfter(last)) {
    if (t.difference(now) >= minLead) out.add(t);
    t = t.add(slotStep);
  }
  return out;
}

List<DateTime> bookableDays(Venue v, DateTime now) {
  final today = venueDay(v, now);
  return [
    for (var i = 0; i < maxAheadDays; i++)
      if (slotsForDay(v, today.add(Duration(days: i)), now).isNotEmpty) today.add(Duration(days: i)),
  ];
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Sat 5 Dec, 7:30 PM" in the venue's time zone (same as the server).
String formatSlot(DateTime t, {int utcOffsetMinutes = 330}) {
  final l = t.toUtc().add(Duration(minutes: utcOffsetMinutes));
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final ampm = l.hour < 12 ? 'AM' : 'PM';
  return '${_weekdays[l.weekday - 1]} ${l.day} ${_months[l.month - 1]}, $h:${l.minute.toString().padLeft(2, '0')} $ampm';
}

String formatTimeOnly(DateTime t, {int utcOffsetMinutes = 330}) => formatSlot(t, utcOffsetMinutes: utcOffsetMinutes).split(', ').last;

String formatDay(DateTime day) =>
    '${_weekdays[DateTime.utc(day.year, day.month, day.day).weekday - 1]} ${day.day} ${_months[day.month - 1]}';

/// Which of the person's preferred times-of-day a venue-local slot falls in.
bool slotMatchesTimes(DateTime slot, List<String> times, {int utcOffsetMinutes = 330}) {
  if (times.isEmpty) return false;
  final h = slot.toUtc().add(Duration(minutes: utcOffsetMinutes)).hour;
  final bucket = h < 12 ? 'brunch' : (h < 17 ? 'afternoon' : (h < 21 ? 'evening' : 'late'));
  return times.contains(bucket);
}
