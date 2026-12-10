import '../../matches/domain/feed_models.dart' show asStringMap;

List<String> _strings(Object? v) => v is List<Object?> ? v.whereType<String>().toList() : const [];
List<int> _ints(Object? v) => v is List<Object?> ? v.whereType<num>().map((n) => n.toInt()).toList() : const [];
double? _double(Object? v) => v is num ? v.toDouble() : null;

/// Something to do on a Day Out (park, gallery, workshop...). Phase 7 uses
/// fictional samples (assets/data/activities_bengaluru.json).
class Activity {
  const Activity({
    required this.id,
    required this.name,
    required this.kind,
    required this.emoji,
    required this.area,
    required this.lat,
    required this.lon,
    required this.opens,
    required this.closes,
    this.closedOn = const [],
    required this.minutes,
    this.costForTwo = 0,
    this.interests = const [],
    this.vibes = const [],
    this.moods = const [],
    this.bestTimes = const [],
    this.outdoor = false,
    this.description = '',
  });

  final String id;
  final String name;
  final String kind; // park | lake | museum | gallery | market | workshop | games | ...
  final String emoji;
  final String area;
  final double lat;
  final double lon;
  final String opens;
  final String closes;
  final List<int> closedOn;
  final int minutes;
  final int costForTwo;
  final List<String> interests; // hobby ids
  final List<String> vibes; // date-vibe ids
  final List<String> moods; // chill | adventurous | foodie | artsy
  final List<String> bestTimes; // morning | afternoon | sunset | evening
  final bool outdoor;
  final String description;

  static Activity fromMap(String id, Object? raw) {
    final m = asStringMap(raw);
    return Activity(
      id: id,
      name: m['name'] as String? ?? '',
      kind: m['kind'] as String? ?? '',
      emoji: m['emoji'] as String? ?? '📍',
      area: m['area'] as String? ?? '',
      lat: _double(m['lat']) ?? 0,
      lon: _double(m['lon']) ?? 0,
      opens: m['opens'] as String? ?? '09:00',
      closes: m['closes'] as String? ?? '21:00',
      closedOn: _ints(m['closedOn']),
      minutes: (m['minutes'] as num?)?.toInt() ?? 60,
      costForTwo: (m['costForTwo'] as num?)?.toInt() ?? 0,
      interests: _strings(m['interests']),
      vibes: _strings(m['vibes']),
      moods: _strings(m['moods']),
      bestTimes: _strings(m['bestTimes']),
      outdoor: m['outdoor'] == true,
      description: m['description'] as String? ?? '',
    );
  }
}

const dayOutMoods = ['chill', 'adventurous', 'foodie', 'artsy'];

/// Most the day should cost, for two (₹). null = no limit.
const dayOutBudgets = <String, int?>{'easy': 3000, 'comfy': 6000, 'splurge': null};

/// What the pair asked for. Times are minutes from local midnight.
class DayOutInputs {
  const DayOutInputs({
    required this.date,
    required this.start,
    required this.end,
    required this.mood,
    required this.budget,
  });

  final String date; // YYYY-MM-DD, local
  final int start;
  final int end;
  final String mood;
  final String budget;

  int get weekday {
    final p = date.split('-').map(int.parse).toList();
    return DateTime.utc(p[0], p[1], p[2]).weekday;
  }

  Map<String, Object?> toMap() => {
        'date': date,
        'start': hhmm(start),
        'end': hhmm(end),
        'mood': mood,
        'budget': budget,
      };

  static DayOutInputs fromMap(Object? raw) {
    final m = asStringMap(raw);
    return DayOutInputs(
      date: m['date'] as String? ?? '',
      start: parseHm(m['start'] as String? ?? '11:00'),
      end: parseHm(m['end'] as String? ?? '21:00'),
      mood: m['mood'] as String? ?? 'chill',
      budget: m['budget'] as String? ?? 'comfy',
    );
  }
}

int parseHm(String s) {
  final p = s.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

String hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

/// "1:30 PM"
String clock(int minutes) {
  final h = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

/// One stop in the plan. Times aren't stored: see `schedule()`.
class PlanStop {
  const PlanStop({
    required this.id,
    required this.kind,
    this.refId,
    required this.name,
    this.area,
    this.emoji = '📍',
    this.lat,
    this.lon,
    required this.minutes,
    this.notBefore,
    this.costForTwo = 0,
    this.meal,
    this.note = '',
    this.addedBy = 'auto',
  });

  final String id;
  final String kind; // food | activity | custom
  final String? refId; // venue or activity id
  final String name;
  final String? area;
  final String emoji;
  final double? lat;
  final double? lon;
  final int minutes;
  final int? notBefore; // don't start before (meal window, opening time, booked table)
  final int costForTwo;
  final String? meal; // brunch | lunch | coffee | dinner
  final String note;
  final String addedBy; // auto | uid

  bool get isFood => kind == 'food';
  bool get hasPoint => lat != null && lon != null;

  PlanStop copyWith({String? id, String? note, int? minutes, int? notBefore, bool clearNotBefore = false}) => PlanStop(
        id: id ?? this.id,
        kind: kind,
        refId: refId,
        name: name,
        area: area,
        emoji: emoji,
        lat: lat,
        lon: lon,
        minutes: minutes ?? this.minutes,
        notBefore: clearNotBefore ? null : (notBefore ?? this.notBefore),
        costForTwo: costForTwo,
        meal: meal,
        note: note ?? this.note,
        addedBy: addedBy,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind,
        'refId': refId,
        'name': name,
        'area': area,
        'emoji': emoji,
        'lat': lat,
        'lon': lon,
        'minutes': minutes,
        'notBefore': notBefore,
        'costForTwo': costForTwo,
        'meal': meal,
        'note': note,
        'addedBy': addedBy,
      };

  static PlanStop fromMap(Object? raw) {
    final m = asStringMap(raw);
    return PlanStop(
      id: m['id'] as String? ?? '',
      kind: m['kind'] as String? ?? 'custom',
      refId: m['refId'] as String?,
      name: m['name'] as String? ?? '',
      area: m['area'] as String?,
      emoji: m['emoji'] as String? ?? '📍',
      lat: _double(m['lat']),
      lon: _double(m['lon']),
      minutes: (m['minutes'] as num?)?.toInt() ?? 60,
      notBefore: (m['notBefore'] as num?)?.toInt(),
      costForTwo: (m['costForTwo'] as num?)?.toInt() ?? 0,
      meal: m['meal'] as String?,
      note: m['note'] as String? ?? '',
      addedBy: m['addedBy'] as String? ?? 'auto',
    );
  }
}

class StopBooking {
  const StopBooking({required this.status, required this.slotMinute, this.venueName = '', this.by});

  final String status; // confirmed | released
  final int slotMinute;
  final String venueName;
  final String? by;

  bool get isConfirmed => status == 'confirmed';

  static StopBooking fromMap(Object? raw) {
    final m = asStringMap(raw);
    return StopBooking(
      status: m['status'] as String? ?? 'released',
      slotMinute: (m['slotMinute'] as num?)?.toInt() ?? 0,
      venueName: m['venueName'] as String? ?? '',
      by: m['by'] as String?,
    );
  }
}

class PlanChange {
  const PlanChange({required this.by, required this.kind, this.summary = ''});

  final String by;
  final String kind; // generate | edit | book
  final String summary;

  static PlanChange? fromMap(Object? raw) {
    final m = asStringMap(raw);
    final by = m['by'];
    return by is String ? PlanChange(by: by, kind: m['kind'] as String? ?? 'edit', summary: m['summary'] as String? ?? '') : null;
  }
}

/// The pair's shared plan (dayOuts/{pairId}).
class DayOutPlan {
  const DayOutPlan({
    required this.pairId,
    required this.users,
    required this.names,
    required this.inputs,
    required this.stops,
    this.bookings = const {},
    required this.version,
    this.lastChange,
  });

  final String pairId;
  final List<String> users;
  final Map<String, String> names;
  final DayOutInputs inputs;
  final List<PlanStop> stops;
  final Map<String, StopBooking> bookings;
  final int version;
  final PlanChange? lastChange;

  String nameOf(String uid) => names[uid] ?? 'Your match';

  StopBooking? bookingFor(String stopId) {
    final b = bookings[stopId];
    return b != null && b.isConfirmed ? b : null;
  }

  DayOutPlan copyWith({
    List<PlanStop>? stops,
    Map<String, StopBooking>? bookings,
    int? version,
    PlanChange? lastChange,
    DayOutInputs? inputs,
  }) =>
      DayOutPlan(
        pairId: pairId,
        users: users,
        names: names,
        inputs: inputs ?? this.inputs,
        stops: stops ?? this.stops,
        bookings: bookings ?? this.bookings,
        version: version ?? this.version,
        lastChange: lastChange ?? this.lastChange,
      );

  static DayOutPlan fromMap(String pairId, Object? raw) {
    final m = asStringMap(raw);
    final people = asStringMap(m['people']);
    final stops = m['stops'];
    return DayOutPlan(
      pairId: pairId,
      users: _strings(m['users']),
      names: {
        for (final e in people.entries)
          if (asStringMap(e.value)['name'] is String) e.key: asStringMap(e.value)['name'] as String,
      },
      inputs: DayOutInputs.fromMap(m['inputs']),
      stops: stops is List<Object?> ? [for (final s in stops) PlanStop.fromMap(s)] : const [],
      bookings: {for (final e in asStringMap(m['bookings']).entries) e.key: StopBooking.fromMap(e.value)},
      version: (m['version'] as num?)?.toInt() ?? 0,
      lastChange: PlanChange.fromMap(m['lastChange']),
    );
  }
}

class DayOutFailure implements Exception {
  const DayOutFailure(this.message);
  final String message;

  @override
  String toString() => message;
}
