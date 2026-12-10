import 'dart:math' as math;

import '../../planner/domain/venue.dart';
import '../../planner/domain/venue_scoring.dart';
import 'day_out_models.dart';

/// Day Out engine. A line-by-line mirror of functions/itinerary/engine.py,
/// checked against shared fixtures (test/fixtures/itinerary_vectors.json).
/// The server builds the real plan; the app uses this in demo mode, to re-flow
/// times after an edit, and to suggest swaps.

const maxStops = 6;
const maxEditStops = 10;
const minStopMinutes = 30;
const earliestStart = 7 * 60;
const latestEnd = 23 * 60 + 30;
const minDay = 3 * 60;
const maxDay = 14 * 60;
const maxAheadDayOut = 14;
const maxWait = 30;
const maxHop = 60;
const cityCentre = (12.9716, 77.5946);

/// Most of the day's budget one meal may use (percent).
const mealShare = {'brunch': 25, 'lunch': 30, 'coffee': 15, 'dinner': 45};

class Meal {
  const Meal(this.id, this.from, this.to, this.minutes, this.categories, this.emoji);
  final String id;
  final int from; // arrive from
  final int to; // arrive by
  final int minutes;
  final List<String> categories;
  final String emoji;
}

const meals = [
  Meal('brunch', 9 * 60, 11 * 60 + 30, 75, ['cafe', 'healthy', 'south_indian', 'garden'], '🥞'),
  Meal('lunch', 12 * 60 + 30, 14 * 60 + 30, 75,
      ['south_indian', 'north_indian', 'asian', 'italian', 'healthy', 'mexican', 'street_food', 'garden'], '🍛'),
  Meal('coffee', 16 * 60, 17 * 60 + 30, 45, ['cafe', 'garden', 'healthy'], '☕'),
  Meal('dinner', 19 * 60, 21 * 60 + 30, 90,
      ['rooftop', 'fine_dining', 'italian', 'asian', 'north_indian', 'mexican', 'garden'], '🍽️'),
];

int _roundHalfUp(double x) => (x + 0.5).floor();

String timeOfDay(int minute) {
  if (minute < 12 * 60) return 'morning';
  if (minute < 16 * 60 + 30) return 'afternoon';
  if (minute < 19 * 60) return 'sunset';
  return 'evening';
}

/// By cab/auto: 10 min to get going + 1.4x the straight line at 22 km/h, up to
/// the next 5 min. 15 min when either end has no location.
int travelMinutes(double? lat1, double? lon1, double? lat2, double? lon2) {
  if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) return 15;
  final km = haversineKm(lat1, lon1, lat2, lon2);
  final raw = _roundHalfUp(10 + km * 1.4 * 60 / 22);
  return ((raw + 4) ~/ 5) * 5;
}

int travelBetween(PlanStop a, PlanStop b) => travelMinutes(a.lat, a.lon, b.lat, b.lon);

class StopTime {
  const StopTime({required this.travel, required this.arrive, required this.start, required this.end});
  final int travel;
  final int arrive;
  final int start;
  final int end;
  int get wait => start - arrive;
}

/// Times for each stop: the first is where you meet (no travel); each next one
/// starts after travel, or at its `notBefore` if that's later.
List<StopTime> schedule(List<PlanStop> stops, int start) {
  final out = <StopTime>[];
  var t = start;
  PlanStop? prev;
  for (final s in stops) {
    final travel = prev == null ? 0 : travelBetween(prev, s);
    final arrive = t + travel;
    final begin = math.max(arrive, s.notBefore ?? 0);
    final end = begin + s.minutes;
    out.add(StopTime(travel: travel, arrive: arrive, start: begin, end: end));
    t = end;
    prev = s;
  }
  return out;
}

int totalCost(List<PlanStop> stops) => stops.fold(0, (sum, s) => sum + s.costForTwo);

/// The local (Asia/Kolkata, UTC+5:30) date and minute of [now].
(DateTime, int) localNow(DateTime now, {int utcOffsetMinutes = 330}) {
  final l = now.toUtc().add(Duration(minutes: utcOffsetMinutes));
  return (DateTime.utc(l.year, l.month, l.day), l.hour * 60 + l.minute);
}

DateTime parseDay(String date) {
  final p = date.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]);
}

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// null if fine, else a friendly message (same wording as the server).
String? validateInputs(DayOutInputs i, DateTime now) {
  final DateTime day;
  try {
    day = parseDay(i.date);
  } on FormatException {
    return 'Pick a day and a start and end time.';
  } on RangeError {
    return 'Pick a day and a start and end time.';
  }
  if (!dayOutMoods.contains(i.mood)) return 'Pick a mood for the day.';
  if (!dayOutBudgets.containsKey(i.budget)) return 'Pick a budget.';
  final (today, minute) = localNow(now);
  final ahead = day.difference(today).inDays;
  if (ahead < 0 || ahead >= maxAheadDayOut) return 'Pick a day in the next two weeks.';
  if (i.start < earliestStart || i.end > latestEnd) return 'Days can run from 7:00 AM to 11:30 PM.';
  final length = i.end - i.start;
  if (length < minDay || length > maxDay) return 'Make the day between 3 and 14 hours long.';
  if (ahead == 0 && i.start < minute + 60) return 'Start at least an hour from now.';
  return null;
}

({double lat, double lon}) startPoint(Taste a, Taste b) {
  final pts = [
    for (final p in [a, b])
      if (p.lat != null && p.lon != null) (p.lat!, p.lon!),
  ];
  if (pts.isEmpty) return (lat: cityCentre.$1, lon: cityCentre.$2);
  var sumLat = 0.0, sumLon = 0.0;
  for (final (la, lo) in pts) {
    sumLat += la;
    sumLon += lo;
  }
  return (lat: sumLat / pts.length, lon: sumLon / pts.length);
}

double _closeness(({double lat, double lon}) here, double lat, double lon) {
  final km = haversineKm(here.lat, here.lon, lat, lon);
  return math.max(0.0, 100 - km * 100 / 12);
}

int scoreActivity(Activity act, Taste a, Taste b, String mood, int arrive, ({double lat, double lon}) here,
    String? lastKind) {
  final interest = overlapScore(act.interests, a.hobbies, b.hobbies, 100, 50);
  final vibe = overlapScore(act.vibes, a.vibes, b.vibes, 100, 60);
  final moodFit = act.moods.contains(mood) ? 100 : 0;
  final timeFit = act.bestTimes.contains(timeOfDay(arrive)) ? 100 : 30;
  final total = (25 * interest + 25 * moodFit + 10 * vibe + 15 * timeFit + 25 * _closeness(here, act.lat, act.lon)) / 100;
  return _roundHalfUp(total) - (act.kind == lastKind ? 30 : 0);
}

int? scoreFood(Venue v, Taste a, Taste b, String mood, ({double lat, double lon}) here) {
  final fit = scoreVenue(v, a, b);
  if (fit == null) return null;
  final bonus = mood == 'foodie' && v.rating >= 4.5 ? 10 : 0;
  return _roundHalfUp(0.6 * fit.fit + 0.4 * _closeness(here, v.lat, v.lon)) + bonus;
}

PlanStop foodStop(String id, Venue v, Meal meal, {String addedBy = 'auto'}) => PlanStop(
      id: id,
      kind: 'food',
      refId: v.id,
      name: v.name,
      area: v.area,
      emoji: meal.emoji,
      lat: v.lat,
      lon: v.lon,
      minutes: meal.minutes,
      costForTwo: v.costForTwo,
      meal: meal.id,
      addedBy: addedBy,
    );

PlanStop activityStop(String id, Activity a, {String addedBy = 'auto'}) => PlanStop(
      id: id,
      kind: 'activity',
      refId: a.id,
      name: a.name,
      area: a.area,
      emoji: a.emoji,
      lat: a.lat,
      lon: a.lon,
      minutes: a.minutes,
      costForTwo: a.costForTwo,
      addedBy: addedBy,
    );

/// A day of stops for two. Same walk through the day as the server: eat when a
/// meal window is open, otherwise do something; if nothing fits, wait 15 min.
/// Highest score wins; ties go to the alphabetically-first name.
List<PlanStop> generateDay(DayOutInputs inputs, Taste a, Taste b, List<Venue> venues, List<Activity> activities) {
  final weekday = inputs.weekday;
  final start = inputs.start, end = inputs.end, mood = inputs.mood;
  final cap = dayOutBudgets[inputs.budget];
  final home = startPoint(a, b);
  final stops = <PlanStop>[];
  final had = <String>{};
  final used = <String>{};
  String? lastKind;
  var cursor = start;

  ({double lat, double lon}) here() => stops.isEmpty ? home : (lat: stops.last.lat!, lon: stops.last.lon!);
  bool fitsBudget(int cost) => cap == null || totalCost(stops) + cost <= cap;
  int travelTo(double lat, double lon) =>
      stops.isEmpty ? 0 : travelMinutes(stops.last.lat, stops.last.lon, lat, lon);
  int latest(Meal m) => math.min(m.to, end - m.minutes);
  bool mealPossible(Meal m) => !had.contains(m.id) && m.from <= latest(m);
  Meal? mealDue(int arrive) {
    for (final m in meals) {
      if (mealPossible(m) && m.from - maxWait <= arrive && arrive <= latest(m)) return m;
    }
    return null;
  }

  bool blocksMeal(int begin, int finish) =>
      meals.any((m) => mealPossible(m) && begin <= latest(m) && finish + 15 > latest(m));
  int mealsLeft(int at) => meals.where((m) => mealPossible(m) && latest(m) >= at).length;

  for (var round = 0; round < 80; round++) {
    if (stops.length >= maxStops || end - cursor < minStopMinutes) break;
    int? bestScore;
    String? bestName;
    PlanStop? bestStop;
    var bestBegin = 0;
    String? bestKind;
    var meal = mealDue(cursor);
    if (meal != null) {
      for (final v in venues) {
        if (used.contains(v.id) || !meal.categories.contains(v.category) || v.closedOn.contains(weekday)) continue;
        final hop = travelTo(v.lat, v.lon);
        if (hop > maxHop) continue;
        final begin = math.max(cursor + hop, meal.from);
        if (begin > latest(meal) || begin < parseHm(v.opens) || begin + meal.minutes > math.min(parseHm(v.closes), end)) {
          continue;
        }
        final cost = v.costForTwo;
        if (!fitsBudget(cost) || (cap != null && cost > cap * mealShare[meal.id]! ~/ 100)) continue;
        final score = scoreFood(v, a, b, mood, here());
        if (score == null) continue;
        if (bestScore == null || score > bestScore || (score == bestScore && v.name.compareTo(bestName!) < 0)) {
          bestScore = score;
          bestName = v.name;
          bestStop = foodStop('s${stops.length + 1}', v, meal);
          bestBegin = begin;
          bestKind = null;
        }
      }
      if (bestStop == null) {
        had.add(meal.id); // nowhere suitable (or affordable) for this meal: skip it
        meal = null;
      }
    }
    if (meal == null && stops.length + mealsLeft(cursor) < maxStops) {
      for (final act in activities) {
        if (used.contains(act.id) || act.closedOn.contains(weekday)) continue;
        final hop = travelTo(act.lat, act.lon);
        if (hop > maxHop) continue;
        final arrive = cursor + hop;
        final begin = math.max(arrive, parseHm(act.opens));
        final finish = begin + act.minutes;
        if (begin - arrive > maxWait || finish > math.min(parseHm(act.closes), end) || blocksMeal(begin, finish)) {
          continue;
        }
        if (!fitsBudget(act.costForTwo)) continue;
        final score = scoreActivity(act, a, b, mood, begin, here(), lastKind);
        if (bestScore == null || score > bestScore || (score == bestScore && act.name.compareTo(bestName!) < 0)) {
          bestScore = score;
          bestName = act.name;
          bestStop = activityStop('s${stops.length + 1}', act);
          bestBegin = begin;
          bestKind = act.kind;
        }
      }
    }
    if (bestStop == null) {
      cursor += 15;
      continue;
    }
    var stop = bestStop;
    final natural = stops.isEmpty ? start : schedule(stops, start).last.end + travelBetween(stops.last, stop);
    if (bestBegin > natural) stop = stop.copyWith(notBefore: bestBegin);
    if (meal != null) had.add(meal.id);
    if (bestKind != null) lastKind = bestKind;
    used.add(stop.refId!);
    stops.add(stop);
    cursor = schedule(stops, start).last.end;
  }
  return stops;
}

// ------------------------------------------------------------- warnings

enum StopWarning { closed, notOpenYet, closesEarly, pastEnd, bookingTime }

String warningText(StopWarning w) => switch (w) {
      StopWarning.closed => 'Closed that day',
      StopWarning.notOpenYet => "Won't be open yet",
      StopWarning.closesEarly => 'Closes before you leave',
      StopWarning.pastEnd => 'Runs past the end of your day',
      StopWarning.bookingTime => 'Your table is booked for another time',
    };

/// Opening hours of the place behind a stop, if it's a venue or activity.
typedef PlaceHours = ({String opens, String closes, List<int> closedOn});

Map<String, List<StopWarning>> warningsFor(DayOutPlan plan, Map<String, PlaceHours> places) {
  final out = <String, List<StopWarning>>{};
  final times = schedule(plan.stops, plan.inputs.start);
  for (var i = 0; i < plan.stops.length; i++) {
    final s = plan.stops[i], t = times[i];
    final w = <StopWarning>[];
    final p = places[s.refId];
    if (p != null) {
      if (p.closedOn.contains(plan.inputs.weekday)) {
        w.add(StopWarning.closed);
      } else {
        if (t.start < parseHm(p.opens)) w.add(StopWarning.notOpenYet);
        if (t.end > parseHm(p.closes)) w.add(StopWarning.closesEarly);
      }
    }
    if (t.end > plan.inputs.end) w.add(StopWarning.pastEnd);
    final b = plan.bookingFor(s.id);
    if (b != null && (t.start - b.slotMinute).abs() > 15) w.add(StopWarning.bookingTime);
    if (w.isNotEmpty) out[s.id] = w;
  }
  return out;
}

/// The bookable table time for a stop starting at [startMinute]: the next half hour.
int slotFor(int startMinute) => ((startMinute + 29) ~/ 30) * 30;

/// Local wall time on [date] as a UTC instant (IST has no daylight saving).
DateTime localInstant(String date, int minute, {int utcOffsetMinutes = 330}) =>
    parseDay(date).add(Duration(minutes: minute - utcOffsetMinutes));
