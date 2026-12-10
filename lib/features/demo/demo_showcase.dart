import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/application/chat_providers.dart';
import '../chat/data/demo_chat_repository.dart';
import '../itinerary/application/itinerary_providers.dart';
import '../itinerary/data/day_out_repository.dart';
import '../itinerary/domain/day_out_models.dart';
import '../itinerary/domain/itinerary_engine.dart';
import '../matches/application/feed_providers.dart';
import '../matches/data/demo_feed_repository.dart';
import '../planner/application/planner_providers.dart';
import '../planner/data/demo_dates_repository.dart';
import '../planner/domain/date_plan.dart';
import '../planner/domain/venue.dart';
import '../planner/domain/venue_scoring.dart';
import '../profile/application/profile_providers.dart';
import '../profile/data/demo_profile_data.dart';
import '../profile/domain/user_profile.dart';

/// The ready-made demo account (demo mode, no Firebase): sign in with
/// +91 99999 00001 and code 123456 to land on a lived-in account:
///  - Karan: chatted, first date done, Day Out unlocked with a plan ready,
///    and a second date coming up (so flowers & chocolates can be added)
///  - Aditya: a brand-new match, to try "Say hi" and a first date invite
///  - the rest of the feed to swipe on
/// Mirrors tools/seed/seed_demo_accounts.py, which sets up the same account
/// in a real Firebase project.

UserProfile showcaseProfile(String uid) => UserProfile(
      uid: uid,
      name: 'Asha',
      gender: 'woman',
      interestedIn: const ['men'],
      bio: 'Sunday markets, filter coffee and long walks. Will judge you by your playlist.',
      age: 27,
      food: const FoodPrefs(
        diet: 'nonveg',
        cuisines: ['italian', 'south_indian', 'cafe_bakery'],
        drink: 'coffee',
        sweetTooth: 'high',
      ),
      date: const DatePrefs(budget: '1000_2500', vibes: ['cosy', 'outdoorsy', 'live_music'], times: ['brunch', 'evening']),
      littleThings: const LittleThings(
        flowers: ['sunflowers', 'tulips'],
        chocolates: ['dark', 'hazelnut'],
        hobbies: ['photography', 'reading', 'music', 'travel'],
      ),
      city: const Place(
        name: 'Bengaluru',
        region: 'Karnataka',
        countryCode: 'IN',
        lat: 12.9719,
        lon: 77.6412,
        tz: 'Asia/Kolkata',
      ),
      maxDistanceKm: 25,
      ageMin: 24,
      ageMax: 33,
      onboardingStep: 5,
      onboardingComplete: true,
    );

final showcaseBirth = BirthDetails(
  date: DateTime(1999, 3, 14),
  hour: 10,
  minute: 30,
  place: const Place(
    name: 'Bengaluru',
    region: 'Karnataka',
    countryCode: 'IN',
    lat: 12.9716,
    lon: 77.5946,
    tz: 'Asia/Kolkata',
  ),
);

/// The first [hour]:[minute] (venue time) on or after [fromDays] days from now
/// when [venue] takes bookings.
DateTime? _bookableSlot(Venue venue, DateTime now, {required int fromDays, int hour = 19, int minute = 30}) {
  final today = venueDay(venue, now);
  for (var i = fromDays; i < maxAheadDays; i++) {
    final day = today.add(Duration(days: i));
    final t = venueTime(venue, day, hour, minute);
    if (slotsForDay(venue, day, now).contains(t)) return t;
  }
  return null;
}

/// Sets up the demo account for [uid] (once per app run). Safe to call again.
Future<void> seedShowcase(Ref ref, String uid, {DateTime? now}) async {
  final at = now ?? DateTime.now();
  final profiles = ref.read(profileRepositoryProvider);
  final feed = ref.read(feedRepositoryProvider);
  final chat = ref.read(chatRepositoryProvider);
  final dates = ref.read(datesRepositoryProvider);
  final dayOuts = ref.read(dayOutRepositoryProvider);
  if (profiles is! DemoProfileRepository ||
      feed is! DemoFeedRepository ||
      chat is! DemoChatRepository ||
      dates is! DemoDatesRepository ||
      dayOuts is! DemoDayOutRepository) {
    return; // Firebase mode: the demo account lives in Firestore instead
  }
  if (await profiles.getProfile(uid) != null) return;

  final me = showcaseProfile(uid);
  await profiles.saveBirth(uid, showcaseBirth);

  final venues = await ref.read(venueRepositoryProvider).venuesIn('Bengaluru');
  Venue venue(String id) => venues.firstWhere((v) => v.id == id, orElse: () => venues.first);

  // ---- Karan: the whole story so far
  const firstDateId = 'demo-first-date';
  final karan = feed.seedMatch('m5', dayOutUnlocked: true, firstDateId: firstDateId);
  final firstVenue = venue('bean-bloom');
  final firstSlot = venueTime(firstVenue, venueDay(firstVenue, at).subtract(const Duration(days: 5)), 18, 0);
  dates.seed(DatePlan(
    id: firstDateId,
    pairId: karan,
    users: [uid, 'm5'],
    names: {uid: me.name, 'm5': 'Karan'},
    venueId: firstVenue.id,
    venueName: firstVenue.name,
    venueArea: firstVenue.area,
    costForTwo: firstVenue.costForTwo,
    slot: firstSlot,
    proposedBy: 'm5',
    status: 'completed',
    metConfirmations: {uid: true, 'm5': true},
  ));

  // A second date, coming up: room for a secret bunch of sunflowers.
  final dinner = venues
      .where((v) => ['italian', 'rooftop', 'garden'].contains(v.category))
      .map((v) => (v, _bookableSlot(v, at, fromDays: 2)))
      .where((x) => x.$2 != null)
      .firstOrNull;
  const secondDateId = 'demo-second-date';
  if (dinner != null) {
    dates.seed(DatePlan(
      id: secondDateId,
      pairId: karan,
      users: [uid, 'm5'],
      names: {uid: me.name, 'm5': 'Karan'},
      venueId: dinner.$1.id,
      venueName: dinner.$1.name,
      venueArea: dinner.$1.area,
      costForTwo: dinner.$1.costForTwo,
      slot: dinner.$2!,
      proposedBy: uid,
      status: 'accepted',
    ));
  }

  DateTime ago(int days, int hour, int minute) =>
      venueDay(firstVenue, at).subtract(Duration(days: days)).add(Duration(hours: hour, minutes: minute - 330));
  ({String senderId, String text, DateTime at, String type, String? dateId}) msg(String from, String text, DateTime when,
          {String type = 'text', String? dateId}) =>
      (senderId: from, text: text, at: when, type: type, dateId: dateId);

  chat.seedHistory(karan, [
    msg('m5', 'Hey Asha! A fellow filter coffee person, I see ☕', ago(9, 20, 5)),
    msg(uid, "Guilty. Though I'll fight anyone who says cold brew is better.", ago(9, 20, 12)),
    msg('m5', 'Ha, no fights here. Have you been to Bean & Bloom in Malleshwaram?', ago(9, 20, 15)),
    msg(uid, 'Never! Their almond croissants are supposed to be amazing.', ago(9, 20, 21)),
    msg('m5', 'Date invite: ${firstVenue.name}, ${formatSlot(firstSlot)} ✨', ago(8, 19, 2),
        type: 'date_invite', dateId: firstDateId),
    msg(uid, 'Said yes! See you at ${firstVenue.name} 🎉', ago(8, 19, 30), type: 'date_update', dateId: firstDateId),
    msg(uid, 'That was so much fun. The croissants lived up to the hype 🥐', ago(4, 22, 10)),
    msg('m5', 'You both said you met 💕 Day Out is unlocked 🗺️', ago(4, 22, 14), type: 'date_update', dateId: firstDateId),
    if (dinner != null) ...[
      msg(uid, 'Date invite: ${dinner.$1.name}, ${formatSlot(dinner.$2!)} ✨', ago(2, 21, 0),
          type: 'date_invite', dateId: secondDateId),
      msg('m5', 'Said yes! See you at ${dinner.$1.name} 🎉', ago(2, 21, 6), type: 'date_update', dateId: secondDateId),
    ],
    msg('m5', 'I made us a Day Out plan for Saturday. Have a look and change anything you like!', ago(1, 18, 40)),
  ]);

  // Karan's Day Out plan for the coming Saturday.
  final (today, _) = localNow(at);
  final saturday = [for (var i = 2; i < 9; i++) today.add(Duration(days: i))].firstWhere((d) => d.weekday == DateTime.saturday);
  await dayOuts.seedPlan(
    pairId: karan,
    inputs: DayOutInputs(date: isoDay(saturday), start: 11 * 60, end: 21 * 60, mood: 'artsy', budget: 'comfy'),
    me: uid,
    myName: me.name,
    myTaste: Taste.fromProfile(me),
    other: 'm5',
    otherName: 'Karan',
    otherTaste: await loadTaste(profiles, 'm5'),
  );

  // ---- Aditya: brand new, nothing said yet
  feed.seedMatch('m4');

  // Saved last: the router waits for the profile, so everything above is ready
  // by the time the first screen shows.
  await profiles.saveProfile(me);
}
