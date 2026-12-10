// Profile models. Hand-written (no code generation) so there is nothing to build.
//
// Firestore layout:
//   users/{uid}                  UserProfile (readable by signed-in users)
//   users/{uid}/private/birth    BirthDetails (owner only)
//   users/{uid}/private/stars    StarsSummary (owner read, server write)
//   users/{uid}/private/kundli   server only

List<String> _strings(Object? v) => v is List<Object?> ? v.whereType<String>().toList() : const [];

/// A searchable place: birth place or current city.
class Place {
  const Place({
    required this.name,
    required this.region,
    required this.countryCode,
    required this.lat,
    required this.lon,
    required this.tz,
  });

  final String name;
  final String region; // state for India, country name elsewhere
  final String countryCode;
  final double lat;
  final double lon;
  final String tz;

  String get label => '$name, $region';

  Map<String, dynamic> toMap() => {
        'name': name,
        'region': region,
        'countryCode': countryCode,
        'lat': lat,
        'lon': lon,
        'tz': tz,
      };

  static Place? fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final m = Map<String, dynamic>.from(raw);
    return Place(
      name: m['name'] as String? ?? '',
      region: m['region'] as String? ?? '',
      countryCode: m['countryCode'] as String? ?? '',
      lat: (m['lat'] as num?)?.toDouble() ?? 0,
      lon: (m['lon'] as num?)?.toDouble() ?? 0,
      tz: m['tz'] as String? ?? 'Asia/Kolkata',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Place && other.name == name && other.region == region && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(name, region, lat, lon);
}

class FoodPrefs {
  const FoodPrefs({
    this.diet,
    this.cuisines = const [],
    this.drink,
    this.sweetTooth,
    this.allergies = const [],
  });

  final String? diet;
  final List<String> cuisines;
  final String? drink;
  final String? sweetTooth;
  final List<String> allergies;

  FoodPrefs copyWith({
    String? diet,
    List<String>? cuisines,
    String? drink,
    String? sweetTooth,
    List<String>? allergies,
  }) =>
      FoodPrefs(
        diet: diet ?? this.diet,
        cuisines: cuisines ?? this.cuisines,
        drink: drink ?? this.drink,
        sweetTooth: sweetTooth ?? this.sweetTooth,
        allergies: allergies ?? this.allergies,
      );

  Map<String, dynamic> toMap() => {
        if (diet != null) 'diet': diet,
        'cuisines': cuisines,
        if (drink != null) 'drink': drink,
        if (sweetTooth != null) 'sweetTooth': sweetTooth,
        'allergies': allergies,
      };

  static FoodPrefs fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return const FoodPrefs();
    final m = Map<String, dynamic>.from(raw);
    return FoodPrefs(
      diet: m['diet'] as String?,
      cuisines: _strings(m['cuisines']),
      drink: m['drink'] as String?,
      sweetTooth: m['sweetTooth'] as String?,
      allergies: _strings(m['allergies']),
    );
  }
}

class DatePrefs {
  const DatePrefs({this.budget, this.vibes = const [], this.times = const []});

  final String? budget;
  final List<String> vibes;
  final List<String> times;

  DatePrefs copyWith({String? budget, List<String>? vibes, List<String>? times}) => DatePrefs(
        budget: budget ?? this.budget,
        vibes: vibes ?? this.vibes,
        times: times ?? this.times,
      );

  Map<String, dynamic> toMap() => {
        if (budget != null) 'budget': budget,
        'vibes': vibes,
        'times': times,
      };

  static DatePrefs fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return const DatePrefs();
    final m = Map<String, dynamic>.from(raw);
    return DatePrefs(
      budget: m['budget'] as String?,
      vibes: _strings(m['vibes']),
      times: _strings(m['times']),
    );
  }
}

class LittleThings {
  const LittleThings({this.flowers = const [], this.chocolates = const [], this.hobbies = const []});

  final List<String> flowers;
  final List<String> chocolates;
  final List<String> hobbies;

  LittleThings copyWith({List<String>? flowers, List<String>? chocolates, List<String>? hobbies}) =>
      LittleThings(
        flowers: flowers ?? this.flowers,
        chocolates: chocolates ?? this.chocolates,
        hobbies: hobbies ?? this.hobbies,
      );

  Map<String, dynamic> toMap() => {'flowers': flowers, 'chocolates': chocolates, 'hobbies': hobbies};

  static LittleThings fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return const LittleThings();
    final m = Map<String, dynamic>.from(raw);
    return LittleThings(
      flowers: _strings(m['flowers']),
      chocolates: _strings(m['chocolates']),
      hobbies: _strings(m['hobbies']),
    );
  }
}

/// Public profile: users/{uid}.
class UserProfile {
  const UserProfile({
    required this.uid,
    this.name = '',
    this.gender,
    this.interestedIn = const [],
    this.bio = '',
    this.photos = const [],
    this.age,
    this.food = const FoodPrefs(),
    this.date = const DatePrefs(),
    this.littleThings = const LittleThings(),
    this.city,
    this.maxDistanceKm = 25,
    this.ageMin = 21,
    this.ageMax = 35,
    this.onboardingStep = 0,
    this.onboardingComplete = false,
    this.kundliReady = false,
    this.verified = false,
    this.suspended = false,
  });

  final String uid;
  final String name;
  final String? gender; // man | woman | nonbinary
  final List<String> interestedIn; // men | women | everyone
  final String bio;
  final List<String> photos; // download URLs, first one is the main photo
  final int? age;
  final FoodPrefs food;
  final DatePrefs date;
  final LittleThings littleThings;
  final Place? city;
  final int maxDistanceKm;
  final int ageMin;
  final int ageMax;
  final int onboardingStep;
  final bool onboardingComplete;

  /// Set by the calc_kundli Cloud Function only (rules block clients).
  final bool kundliReady;

  /// Server-owned (Phase 9): passed the selfie check / paused for a safety review.
  final bool verified;
  final bool suspended;

  UserProfile copyWith({
    String? name,
    String? gender,
    List<String>? interestedIn,
    String? bio,
    List<String>? photos,
    int? age,
    FoodPrefs? food,
    DatePrefs? date,
    LittleThings? littleThings,
    Place? city,
    int? maxDistanceKm,
    int? ageMin,
    int? ageMax,
    int? onboardingStep,
    bool? onboardingComplete,
  }) =>
      UserProfile(
        uid: uid,
        name: name ?? this.name,
        gender: gender ?? this.gender,
        interestedIn: interestedIn ?? this.interestedIn,
        bio: bio ?? this.bio,
        photos: photos ?? this.photos,
        age: age ?? this.age,
        food: food ?? this.food,
        date: date ?? this.date,
        littleThings: littleThings ?? this.littleThings,
        city: city ?? this.city,
        maxDistanceKm: maxDistanceKm ?? this.maxDistanceKm,
        ageMin: ageMin ?? this.ageMin,
        ageMax: ageMax ?? this.ageMax,
        onboardingStep: onboardingStep ?? this.onboardingStep,
        onboardingComplete: onboardingComplete ?? this.onboardingComplete,
        kundliReady: kundliReady,
        verified: verified,
        suspended: suspended,
      );

  /// What the client writes. `kundliReady`, `verified` and `suspended` are deliberately absent (server-owned).
  Map<String, dynamic> toMap() => {
        'name': name,
        if (gender != null) 'gender': gender,
        'interestedIn': interestedIn,
        'bio': bio,
        'photos': photos,
        if (age != null) 'age': age,
        'foodPrefs': food.toMap(),
        'datePrefs': date.toMap(),
        'littleThings': littleThings.toMap(),
        if (city != null) 'city': city!.toMap(),
        'maxDistanceKm': maxDistanceKm,
        'ageMin': ageMin,
        'ageMax': ageMax,
        'onboardingStep': onboardingStep,
        'onboardingComplete': onboardingComplete,
      };

  static UserProfile fromMap(String uid, Map<String, dynamic> m) => UserProfile(
        uid: uid,
        name: m['name'] as String? ?? '',
        gender: m['gender'] as String?,
        interestedIn: _strings(m['interestedIn']),
        bio: m['bio'] as String? ?? '',
        photos: _strings(m['photos']),
        age: (m['age'] as num?)?.toInt(),
        food: FoodPrefs.fromMap(m['foodPrefs']),
        date: DatePrefs.fromMap(m['datePrefs']),
        littleThings: LittleThings.fromMap(m['littleThings']),
        city: Place.fromMap(m['city']),
        maxDistanceKm: (m['maxDistanceKm'] as num?)?.toInt() ?? 25,
        ageMin: (m['ageMin'] as num?)?.toInt() ?? 21,
        ageMax: (m['ageMax'] as num?)?.toInt() ?? 35,
        onboardingStep: (m['onboardingStep'] as num?)?.toInt() ?? 0,
        onboardingComplete: m['onboardingComplete'] as bool? ?? false,
        kundliReady: m['kundliReady'] as bool? ?? false,
        verified: m['verified'] == true,
        suspended: m['suspended'] == true,
      );
}

/// Private: users/{uid}/private/birth. Never shown to anyone else.
class BirthDetails {
  const BirthDetails({this.date, this.hour, this.minute, this.timeUnknown = false, this.place});

  final DateTime? date; // date part only
  final int? hour;
  final int? minute;
  final bool timeUnknown;
  final Place? place;

  bool get hasTime => hour != null && minute != null;

  BirthDetails copyWith({
    DateTime? date,
    int? hour,
    int? minute,
    bool? timeUnknown,
    Place? place,
    bool clearTime = false,
  }) =>
      BirthDetails(
        date: date ?? this.date,
        hour: clearTime ? null : (hour ?? this.hour),
        minute: clearTime ? null : (minute ?? this.minute),
        timeUnknown: timeUnknown ?? this.timeUnknown,
        place: place ?? this.place,
      );

  Map<String, dynamic> toMap() => {
        if (date != null) 'year': date!.year,
        if (date != null) 'month': date!.month,
        if (date != null) 'day': date!.day,
        'hour': timeUnknown ? null : hour,
        'minute': timeUnknown ? null : minute,
        'timeUnknown': timeUnknown,
        if (place != null) 'place': place!.toMap(),
      };

  /// Payload for the calc_kundli Cloud Function.
  Map<String, dynamic> toKundliRequest() => {
        'year': date!.year,
        'month': date!.month,
        'day': date!.day,
        'hour': timeUnknown ? null : hour,
        'minute': timeUnknown ? null : minute,
        'tz': place!.tz,
        'lat': place!.lat,
        'lon': place!.lon,
      };

  static BirthDetails fromMap(Map<String, dynamic> m) {
    final y = (m['year'] as num?)?.toInt();
    final mo = (m['month'] as num?)?.toInt();
    final d = (m['day'] as num?)?.toInt();
    return BirthDetails(
      date: (y != null && mo != null && d != null) ? DateTime(y, mo, d) : null,
      hour: (m['hour'] as num?)?.toInt(),
      minute: (m['minute'] as num?)?.toInt(),
      timeUnknown: m['timeUnknown'] as bool? ?? false,
      place: Place.fromMap(m['place']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BirthDetails &&
      other.date == date &&
      other.hour == hour &&
      other.minute == minute &&
      other.timeUnknown == timeUnknown &&
      other.place == place;

  @override
  int get hashCode => Object.hash(date, hour, minute, timeUnknown, place);
}

/// Owner-readable summary written by the server: users/{uid}/private/stars.
class StarsSummary {
  const StarsSummary({required this.moonSign, required this.nakshatra, required this.birthTimeApprox});
  final String moonSign;
  final String nakshatra;
  final bool birthTimeApprox;

  static StarsSummary? fromMap(Map<String, dynamic>? m) {
    if (m == null || m['moonSign'] == null) return null;
    return StarsSummary(
      moonSign: m['moonSign'] as String,
      nakshatra: m['nakshatra'] as String? ?? '',
      birthTimeApprox: m['birthTimeApprox'] as bool? ?? false,
    );
  }
}

/// Whole years between [birth] and [now].
int ageOn(DateTime birth, DateTime now) {
  var age = now.year - birth.year;
  if (now.month < birth.month || (now.month == birth.month && now.day < birth.day)) age--;
  return age;
}
