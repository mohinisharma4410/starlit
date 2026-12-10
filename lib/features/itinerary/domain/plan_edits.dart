import 'dart:math' as math;

import '../../planner/domain/venue.dart';
import '../../planner/domain/venue_scoring.dart';
import 'day_out_models.dart';
import 'itinerary_engine.dart';

/// An edit to the stops, applied to the *latest* stops inside a transaction,
/// so two people editing at once don't overwrite each other. Returns the new
/// stops and a short summary for the other person ("moved X earlier"), or
/// throws [DayOutFailure] if the edit no longer makes sense.
typedef PlanEdit = ({List<PlanStop> stops, String summary}) Function(List<PlanStop> current);

const maxNoteLength = 200;
const maxCustomNameLength = 60;

int _indexOf(List<PlanStop> stops, String id) {
  final i = stops.indexWhere((s) => s.id == id);
  if (i < 0) throw const DayOutFailure('That stop was just changed. Have another look.');
  return i;
}

/// A fresh stop id that isn't used yet.
String nextStopId(List<PlanStop> stops, String prefix) {
  var n = stops.length + 1;
  while (stops.any((s) => s.id == '$prefix$n')) {
    n++;
  }
  return '$prefix$n';
}

PlanEdit moveStop(String id, int to) => (current) {
      final from = _indexOf(current, id);
      final target = to.clamp(0, current.length - 1);
      if (from == target) return (stops: current, summary: '');
      final list = [...current];
      final stop = list.removeAt(from);
      list.insert(target, stop);
      return (stops: list, summary: 'moved ${stop.name} ${target < from ? 'earlier' : 'later'}');
    };

PlanEdit removeStop(String id) => (current) {
      final i = _indexOf(current, id);
      return (stops: [...current]..removeAt(i), summary: 'removed ${current[i].name}');
    };

PlanEdit addStop(PlanStop stop, {int? at}) => (current) {
      if (current.length >= maxEditStops) {
        throw const DayOutFailure('That\'s a full day already. Remove a stop first.');
      }
      final fresh = stop.copyWith(id: nextStopId(current, stop.kind == 'custom' ? 'c' : 'a'));
      final list = [...current]..insert((at ?? current.length).clamp(0, current.length), fresh);
      return (stops: list, summary: 'added ${stop.name}');
    };

PlanEdit swapStop(String id, PlanStop replacement) => (current) {
      final i = _indexOf(current, id);
      final old = current[i];
      final list = [...current];
      list[i] = replacement.copyWith(id: nextStopId(current, 'w'), note: old.note);
      return (stops: list, summary: 'swapped ${old.name} for ${replacement.name}');
    };

PlanEdit setNote(String id, String note) => (current) {
      final i = _indexOf(current, id);
      final text = note.trim();
      if (text.length > maxNoteLength) throw const DayOutFailure('Notes can be up to $maxNoteLength characters.');
      final list = [...current];
      list[i] = current[i].copyWith(note: text);
      final summary = text.isEmpty
          ? 'removed a note from ${current[i].name}'
          : (current[i].note.isEmpty ? 'added a note to ${current[i].name}' : 'changed the note on ${current[i].name}');
      return (stops: list, summary: summary);
    };

/// A stop of your own ("Ice cream at the corner shop", 30 min). No location,
/// so travel to and from it counts as 15 minutes.
PlanStop customStop(String name, int minutes, String addedBy) {
  final clean = name.trim();
  if (clean.isEmpty) throw const DayOutFailure('Give your stop a name.');
  if (clean.length > maxCustomNameLength) {
    throw const DayOutFailure('Keep the name under $maxCustomNameLength characters.');
  }
  return PlanStop(id: 'c', kind: 'custom', name: clean, emoji: '📍', minutes: math.max(minStopMinutes, minutes), addedBy: addedBy);
}

// ------------------------------------------------------------ suggestions

/// Other places that would fit where [index] is: places to eat for a meal stop,
/// things to do otherwise. Best first, max [limit]. Ignores places already in the plan.
List<PlanStop> alternativesFor(
  DayOutPlan plan,
  int index,
  Taste a,
  Taste b,
  List<Venue> venues,
  List<Activity> activities, {
  String addedBy = 'auto',
  int limit = 5,
}) {
  final stop = plan.stops[index];
  final at = schedule(plan.stops, plan.inputs.start)[index];
  final here = index == 0
      ? startPoint(a, b)
      : (lat: plan.stops[index - 1].lat ?? cityCentre.$1, lon: plan.stops[index - 1].lon ?? cityCentre.$2);
  final inPlan = {for (final s in plan.stops) s.refId};
  final weekday = plan.inputs.weekday;
  final scored = <(int, String, PlanStop)>[];

  final meal = meals.where((m) => m.id == stop.meal).firstOrNull;
  if (stop.isFood && meal != null) {
    for (final v in venues) {
      if (inPlan.contains(v.id) || !meal.categories.contains(v.category) || v.closedOn.contains(weekday)) continue;
      if (at.start < parseHm(v.opens) || at.start + meal.minutes > parseHm(v.closes)) continue;
      final score = scoreFood(v, a, b, plan.inputs.mood, here);
      if (score != null) scored.add((score, v.name, foodStop('w', v, meal, addedBy: addedBy)));
    }
  } else {
    for (final act in activities) {
      if (inPlan.contains(act.id) || act.closedOn.contains(weekday)) continue;
      if (at.start < parseHm(act.opens) || at.start + act.minutes > parseHm(act.closes)) continue;
      scored.add((
        scoreActivity(act, a, b, plan.inputs.mood, at.start, here, null),
        act.name,
        activityStop('w', act, addedBy: addedBy),
      ));
    }
  }
  scored.sort((x, y) => x.$1 != y.$1 ? y.$1.compareTo(x.$1) : x.$2.compareTo(y.$2));
  return [for (final s in scored.take(limit)) s.$3];
}

/// Things to do that would fit after the last stop (for "Add a stop").
List<PlanStop> suggestionsToAdd(DayOutPlan plan, Taste a, Taste b, List<Activity> activities,
    {String addedBy = 'auto', int limit = 5}) {
  final times = schedule(plan.stops, plan.inputs.start);
  final from = times.isEmpty ? plan.inputs.start : times.last.end;
  final last = plan.stops.isEmpty ? null : plan.stops.last;
  final ({double lat, double lon}) here;
  if (last != null && last.hasPoint) {
    here = (lat: last.lat!, lon: last.lon!);
  } else {
    here = startPoint(a, b);
  }
  final inPlan = {for (final s in plan.stops) s.refId};
  final scored = <(int, String, PlanStop)>[];
  for (final act in activities) {
    if (inPlan.contains(act.id) || act.closedOn.contains(plan.inputs.weekday)) continue;
    final begin = math.max(from + travelMinutes(here.lat, here.lon, act.lat, act.lon), parseHm(act.opens));
    if (begin + act.minutes > parseHm(act.closes)) continue;
    scored.add((scoreActivity(act, a, b, plan.inputs.mood, begin, here, null), act.name, activityStop('a', act, addedBy: addedBy)));
  }
  scored.sort((x, y) => x.$1 != y.$1 ? y.$1.compareTo(x.$1) : x.$2.compareTo(y.$2));
  return [for (final s in scored.take(limit)) s.$3];
}

/// Opening hours for every venue and activity, keyed by id (for [warningsFor]).
Map<String, PlaceHours> placeHours(List<Venue> venues, List<Activity> activities) => {
      for (final v in venues) v.id: (opens: v.opens, closes: v.closes, closedOn: v.closedOn),
      for (final a in activities) a.id: (opens: a.opens, closes: a.closes, closedOn: a.closedOn),
    };

/// "https://www.google.com/maps/dir/?api=1&origin=..&destination=..&waypoints=..": the whole
/// route in Google Maps. Stops without a location are left out. null if fewer than 2 points.
Uri? routeUrl(List<PlanStop> stops) {
  final pts = [for (final s in stops) if (s.hasPoint) '${s.lat},${s.lon}'];
  if (pts.length < 2) return null;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'origin': pts.first,
    'destination': pts.last,
    if (pts.length > 2) 'waypoints': pts.sublist(1, pts.length - 1).join('|'),
    'travelmode': 'driving',
  });
}
