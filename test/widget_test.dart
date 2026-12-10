import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/app/app.dart';
import 'package:starlit/features/auth/application/auth_providers.dart';
import 'package:starlit/features/auth/data/demo_auth_repository.dart';
import 'package:starlit/features/auth/domain/auth_repository.dart';
import 'package:starlit/features/beta/application/beta_providers.dart';
import 'package:starlit/features/beta/data/demo_beta_repository.dart';
import 'package:starlit/features/beta/domain/beta_models.dart';
import 'package:starlit/features/itinerary/application/itinerary_providers.dart';
import 'package:starlit/features/itinerary/data/activity_repository.dart';
import 'package:starlit/features/itinerary/domain/day_out_models.dart';
import 'package:starlit/features/itinerary/presentation/widgets/stop_tile.dart';
import 'package:starlit/features/planner/application/planner_providers.dart';
import 'package:starlit/features/planner/data/venue_repository.dart';
import 'package:starlit/features/planner/domain/venue.dart';
import 'package:starlit/features/planner/presentation/widgets/venue_card.dart';
import 'package:starlit/features/profile/application/profile_providers.dart';
import 'package:starlit/features/profile/data/demo_profile_data.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';
import 'package:starlit/features/safety/application/safety_providers.dart';
import 'package:starlit/features/safety/data/demo_safety_repository.dart';
import 'package:starlit/features/safety/presentation/verify_screen.dart';
import 'package:starlit/features/shop/application/shop_providers.dart';
import 'package:starlit/features/shop/data/shop_data.dart';
import 'package:starlit/features/shop/domain/shop_models.dart';

const _onboarded = UserProfile(
  uid: 'u1',
  name: 'Asha',
  gender: 'woman',
  interestedIn: ['men'],
  age: 27,
  food: FoodPrefs(diet: 'veg', cuisines: ['italian'], drink: 'chai'),
  date: DatePrefs(budget: 'lt1000', vibes: ['cosy']),
  littleThings: LittleThings(flowers: ['sunflowers'], chocolates: ['dark'], hobbies: ['music']),
  city: Place(name: 'Pune', region: 'Maharashtra', countryCode: 'IN', lat: 18.52, lon: 73.86, tz: 'Asia/Kolkata'),
  onboardingComplete: true,
);

/// Every widget test runs on a tall phone-shaped screen. The default 800x600
/// test surface leaves the bottom of lazy lists unbuilt, so finders miss them.
void testApp(String description, WidgetTesterCallback body) {
  testWidgets(description, (tester) async {
    tester.view.physicalSize = const Size(1290, 4200); // 430 x 1400 logical
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await body(tester);
  });
}

/// The sample venues and shop read straight from disk. Loading them through
/// the asset bundle is real file I/O, which the test clock doesn't wait for,
/// so the "loading" spinner could keep spinning and pumpAndSettle time out.
class _DiskVenues implements VenueRepository {
  late final _all = parseVenues(File(sampleVenuesAsset).readAsStringSync());

  @override
  Future<List<Venue>> venuesIn(String? city) async => _all;

  @override
  Future<Venue?> byId(String id) async => _all.where((v) => v.id == id).firstOrNull;
}

class _DiskActivities implements ActivityRepository {
  late final _all = parseActivities(File(sampleActivitiesAsset).readAsStringSync());

  @override
  Future<List<Activity>> activitiesIn(String? city) async => _all;
}

class _DiskShop implements ShopRepository {
  late final _all = parseShop(File(sampleShopAsset).readAsStringSync());

  @override
  Future<List<ShopItem>> catalogue() async => _all;
}

Widget _signedInApp() => ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'u1'))),
        profileRepositoryProvider.overrideWithValue(DemoProfileRepository(seed: _onboarded)),
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    );

void main() {
  testApp('demo account (+91 99999 00001): matches, chats, dates and a Day Out ready to go', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('use-demo-account')));
    await tester.pumpAndSettle();
    expect(find.text('Sent to +919999900001'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fill-demo-code')));
    await tester.pumpAndSettle();

    // Straight in: no signup, and Karan and Aditya are already matches.
    expect(find.text("Let's start with you"), findsNothing);
    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Karan'), findsWidgets);
    expect(find.textContaining('I made us a Day Out plan'), findsOneWidget);
    expect(find.text('Aditya'), findsWidgets);

    // The chat has the whole story, with the first date marked as done.
    await tester.tap(find.textContaining('I made us a Day Out plan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A fellow filter coffee person'), findsOneWidget);
    expect(find.text('You met 💕'), findsOneWidget);
    expect(find.byKey(const Key('add-surprise')), findsOneWidget, reason: 'the second date is coming up');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Day Out is unlocked, with Karan's plan waiting.
    await tester.tap(find.byIcon(Icons.map_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('day-out-pair-demo_m5')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-out-timeline')), findsOneWidget);
    expect(find.text('Last change: Karan planned your Day Out'), findsOneWidget);
  });

  testApp('demo account: reserve a table, pay the deposit (test), check in with the QR', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('use-demo-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fill-demo-code')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('I made us a Day Out plan'));
    await tester.pumpAndSettle();

    // The upcoming second date with Karan.
    await tester.scrollUntilVisible(find.byKey(const Key('reserve-table')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('reserve-table')));
    await tester.pumpAndSettle();
    expect(find.text('TEST MODE · no real money'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);
    await tester.tap(find.byKey(const Key('test-pay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-reserved')), findsOneWidget);

    await tester.tap(find.byKey(const Key('show-qr')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkin-qr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('demo-venue-scan')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-checked-in')), findsOneWidget);
    expect(find.textContaining('Checked in at the venue'), findsWidgets);
  });

  testApp('new user: phone + demo OTP lands on onboarding step 1', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: StarlitApp()));
    await tester.pumpAndSettle();

    expect(find.text('Starlit'), findsOneWidget);
    expect(find.textContaining('Demo mode'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phone-field')), '9876543210');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-code')));
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp-field')), '000000');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-error')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('otp-field')), DemoAuthRepository.demoOtp);
    await tester.pumpAndSettle();

    expect(find.text("Let's start with you"), findsOneWidget);
    expect(find.text('1 of 6'), findsOneWidget);

    // Continue without a name shows a friendly message, not a crash.
    await tester.tap(find.byKey(const Key('onboarding-continue')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-error')), findsOneWidget);
  });

  testApp('onboarded user goes straight to the 5-tab app with a feed sorted by %', (tester) async {
    await tester.pumpWidget(_signedInApp());
    await tester.pumpAndSettle();

    for (final label in ['Matches', 'Chats', 'Plan a Date', 'Day Out', 'Profile']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Your matches'), findsOneWidget);
    // Asha wants men: the top demo match is Karan at 72%.
    expect(find.text('Karan, 27'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('Ananya, 26'), findsNothing, reason: 'women are not shown to someone looking for men');
  });

  testApp('like -> "It\'s a match" -> they appear in Chats; pass just removes the card', (tester) async {
    await tester.pumpWidget(_signedInApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('like-m5'))); // Karan likes back in demo data
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('its-a-match')), findsOneWidget);
    expect(find.text('You and Karan both said yes.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('keep-looking')));
    await tester.pumpAndSettle();
    expect(find.text('Karan, 27'), findsNothing);

    // Next card down is Aditya (69%); passing removes him without a match.
    await tester.tap(find.byKey(const Key('pass-m4')));
    await tester.pumpAndSettle();
    expect(find.text('Aditya, 29'), findsNothing);
    expect(find.byKey(const Key('its-a-match')), findsNothing);

    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('New matches'), findsOneWidget);
    expect(find.text('Karan'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
  });

  testApp('chat: say hi, icebreakers, reply, Seen, unread badge, Plan a date', (tester) async {
    await tester.pumpWidget(_signedInApp());
    await tester.pumpAndSettle();

    // Match with Karan, then "Say hi" goes to Chats.
    await tester.tap(find.byKey(const Key('like-m5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('say-hi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('new-match-demo_m5')));
    await tester.pumpAndSettle();

    // Empty chat shows icebreakers; tapping one sends it.
    expect(find.text('You matched with Karan'), findsOneWidget);
    expect(find.text('Not sure what to say? Tap one:'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('message-field')), 'Hey Karan! Coffee or chai?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();
    expect(find.text('Hey Karan! Coffee or chai?'), findsOneWidget);

    // Demo Karan replies after 2s; my message shows "Seen".
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Haha, I was hoping you would message first 😄'), findsOneWidget);
    expect(find.textContaining('Seen'), findsOneWidget);

    // "Plan a date" opens the Plan tab for this match.
    await tester.tap(find.byKey(const Key('plan-a-date')));
    await tester.pumpAndSettle();
    expect(find.text('Planning a date with Karan'), findsOneWidget);
  });

  testApp('Day Out tab is locked before the first date', (tester) async {
    await tester.pumpWidget(_signedInApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.map_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Unlocks after your first date'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.byKey(const Key('day-out-step-0')), findsOneWidget);
    expect(find.text('Meet, then both tap "We met"'), findsOneWidget);
  });

  testApp('Profile tab shows the real profile and signing out returns to login', (tester) async {
    await tester.pumpWidget(_signedInApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Asha, 27'), findsOneWidget);
    expect(find.text('Pune, Maharashtra'), findsOneWidget);
    expect(find.byKey(const Key('edit-profile')), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('sign-out')), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Your phone number'), findsOneWidget);
  });

  testApp('plan a date: venues for you two -> pick a time -> invite -> they say yes', (tester) async {
    await _planConfirmedDateWithKaran(tester);

    // Add a secret surprise: Karan loves sunflowers (demo data).
    await tester.tap(find.byKey(const Key('add-surprise')));
    await tester.pumpAndSettle();
    expect(find.text('A surprise for Karan'), findsOneWidget);
    expect(find.textContaining("Karan won't see this until the date"), findsOneWidget);
    expect(find.text('✨ Karan loves sunflowers'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('add-sunflower-sunshine')));
    await tester.pumpAndSettle();
    expect(find.text('Have it waiting · ₹749'), findsOneWidget);
    await tester.tap(find.byKey(const Key('save-surprise')));
    await tester.pumpAndSettle();

    // Back in the chat, only I can see what's planned.
    expect(find.byKey(const Key('surprise-line')), findsOneWidget);
    expect(find.textContaining('Sunflower sunshine bunch will be waiting at your table'), findsOneWidget);
  });

  testApp('after the date: "We met" from both -> celebration -> Day Out unlocked', (tester) async {
    await _unlockDayOutWithKaran(tester);
    expect(find.byKey(const Key('day-out-unlocked')), findsOneWidget);
    expect(find.text('Day Out with Karan'), findsOneWidget);
  });

  testApp('Day Out: plan the day, Karan suggests a change, book a table, map', (tester) async {
    await _unlockDayOutWithKaran(tester);
    await tester.tap(find.byKey(const ValueKey('day-out-pair-demo_m5')));
    await tester.pumpAndSettle();

    // Set up the day: default Saturday 11 AM - 9 PM, pick a mood.
    expect(find.byKey(const Key('day-out-setup')), findsOneWidget);
    await tester.tap(find.byKey(const Key('mood-artsy')));
    await tester.scrollUntilVisible(find.byKey(const Key('generate-day-out')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('generate-day-out')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('day-out-timeline')), findsOneWidget);
    expect(find.byKey(const Key('day-out-cost')), findsOneWidget);
    expect(find.byType(StopTile), findsWidgets);
    expect(find.text('Last change: You planned your Day Out'), findsOneWidget);

    // Karan (demo) adds a note a few seconds later; it shows up live.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.textContaining("Ooh, I've wanted to go here!"), findsOneWidget);
    expect(find.textContaining('Karan added a note to'), findsWidgets);

    // Book the first meal.
    final book = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('book-'));
    expect(book, findsWidgets);
    await tester.ensureVisible(book.first);
    await tester.tap(book.first);
    await tester.pumpAndSettle();
    final booked =
        find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('booked-'));
    expect(booked, findsOneWidget);

    // Add our own stop at the end.
    await tester.scrollUntilVisible(find.byKey(const Key('add-stop')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('add-stop')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-stop-name')), 'Ice cream walk');
    await tester.tap(find.byKey(const Key('add-custom-stop')));
    await tester.pumpAndSettle();
    expect(find.text('Ice cream walk'), findsOneWidget);
    expect(find.text('Last change: You added Ice cream walk'), findsOneWidget);

    // The map view.
    await tester.tap(find.byKey(const Key('toggle-map')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route-map')), findsOneWidget);
    expect(find.textContaining('not on the map'), findsOneWidget, reason: 'our own stop has no location');
  });

  testApp('safety: report from a chat ends it; unblock from Privacy & safety', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('use-demo-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fill-demo-code')));
    await tester.pumpAndSettle();

    // Aditya is a brand-new match: open the chat, report and block him.
    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aditya').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verified-badge')), findsOneWidget, reason: 'Aditya is verified');
    await tester.tap(find.byKey(const Key('chat-safety')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('safety-report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('send-report')));
    await tester.pumpAndSettle();
    expect(find.text('Please choose what happened.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('reason-harassment')));
    await tester.enterText(find.byKey(const Key('report-details')), 'Kept messaging after I said no');
    await tester.tap(find.byKey(const Key('send-report')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat-ended')), findsOneWidget);
    expect(find.byKey(const Key('plan-a-date')), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Chat ended'), findsOneWidget);

    // Privacy & safety lists him; unblocking keeps the old chat closed.
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('privacy-safety')));
    await tester.pumpAndSettle();
    expect(find.text('Aditya'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unblock-m4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unblock-m4')), findsNothing);
    expect(find.text('Aditya is unblocked.'), findsOneWidget);
  });

  testApp('safety: a hurtful message is stopped before sending; money talk asks first', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('use-demo-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fill-demo-code')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aditya').first);
    await tester.pumpAndSettle();

    final box = find.byKey(const Key('message-field'));
    await tester.enterText(box, 'you b1tch');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hurtful-dialog')), findsOneWidget);
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();

    expect(find.text('you b1tch'), findsOneWidget, reason: 'still in the box to edit, never sent');
    await tester.enterText(box, 'Can you send me 500 for the cab?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-message')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nudge-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('send-anyway')));
    await tester.pumpAndSettle();
    expect(find.text('Can you send me 500 for the cab?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // let the demo reply arrive
    await tester.pumpAndSettle();
  });

  testApp('beta: send feedback from Profile; a too-old build is asked to update', (tester) async {
    final beta = DemoBetaRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'u1'))),
        profileRepositoryProvider.overrideWithValue(DemoProfileRepository(seed: _onboarded)),
        betaRepositoryProvider.overrideWithValue(beta),
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('send-feedback-tile')), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const Key('send-feedback-tile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-kind-idea')));
    await tester.enterText(find.byKey(const Key('feedback-text')), 'Let me pick a playlist for the Day Out');
    await tester.tap(find.byKey(const Key('send-feedback')));
    await tester.pumpAndSettle();
    expect(beta.feedback.single.kind, FeedbackKind.idea);
    expect(beta.feedback.single.screen, 'profile');

    // Same app, but the server now needs a newer build.
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'u1'))),
        profileRepositoryProvider.overrideWithValue(DemoProfileRepository(seed: _onboarded)),
        betaRepositoryProvider.overrideWithValue(
          DemoBetaRepository(config: const AppConfig(minBuild: 9999, latestBuild: 9999, message: 'Big update!')),
        ),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('update-required')), findsOneWidget);
    expect(find.text('Big update!'), findsOneWidget);
  });

  testApp('get verified: copy the pose, take a selfie, then the badge appears', (tester) async {
    final profiles = DemoProfileRepository(seed: _onboarded);
    final safety = DemoSafetyRepository(uid: 'u1', profiles: profiles, reviewDelay: null);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(DemoAuthRepository(signedInAs: const AppUser(uid: 'u1'))),
        profileRepositoryProvider.overrideWithValue(profiles),
        safetyRepositoryProvider.overrideWithValue(safety),
        selfieCaptureProvider.overrideWithValue(() async => Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9])),
        venueRepositoryProvider.overrideWithValue(_DiskVenues()),
        shopRepositoryProvider.overrideWithValue(_DiskShop()),
        activityRepositoryProvider.overrideWithValue(_DiskActivities()),
      ],
      child: const StarlitApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verified-badge')), findsNothing);

    await tester.tap(find.byKey(const Key('get-verified')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-verify')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verify-pose')), findsOneWidget);
    await tester.tap(find.byKey(const Key('take-selfie')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verify-pending')), findsOneWidget);

    safety.approve(); // what a reviewer does in the admin panel
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verify-approved')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verified-badge')), findsOneWidget);
    expect(find.byKey(const Key('get-verified')), findsNothing);
    expect(find.byKey(const Key('notice-banner')), findsOneWidget);
  });
}

/// The whole first-date flow with Karan, ending on the unlocked Day Out tab.
Future<void> _unlockDayOutWithKaran(WidgetTester tester) async {
  await _planConfirmedDateWithKaran(tester);

  // Demo stand-in for waiting until the date has happened.
  await tester.scrollUntilVisible(find.byKey(const Key('demo-skip-after')), 300,
      scrollable: find.byType(Scrollable).first);
  await tester.tap(find.byKey(const Key('demo-skip-after')));
  await tester.pumpAndSettle();
  expect(find.text('How did it go?'), findsOneWidget);
  expect(find.byKey(const Key('add-surprise')), findsNothing);

  await tester.ensureVisible(find.byKey(const Key('met-yes')));
  await tester.tap(find.byKey(const Key('met-yes')));
  await tester.pumpAndSettle();
  expect(find.textContaining('Karan never will'), findsOneWidget, reason: 'feedback is private');
  await tester.tap(find.byKey(const Key('star-5')));
  await tester.tap(find.byKey(const Key('feedback-send')));
  await tester.pumpAndSettle();
  expect(find.text('Waiting for Karan'), findsOneWidget);

  // Karan (demo) says "We met" too: the pair unlocks and the app celebrates.
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('unlock-celebration')), findsOneWidget);
  expect(find.text('You met 💕'), findsOneWidget);
  await tester.tap(find.byKey(const Key('see-day-out')));
  await tester.pumpAndSettle();
}

/// Like Karan, open the chat, invite him to the top place, and wait for his yes.
Future<void> _planConfirmedDateWithKaran(WidgetTester tester) async {
  await tester.pumpWidget(_signedInApp());
  await tester.pumpAndSettle();

  await tester.tap(find.byKey(const Key('like-m5')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('say-hi')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('new-match-demo_m5')));
  await tester.pumpAndSettle();

  await tester.tap(find.byKey(const Key('plan-a-date')));
  await tester.pumpAndSettle();
  expect(find.text('Planning a date with Karan'), findsOneWidget);
  expect(find.text("Places you'll both love"), findsOneWidget);

  // Open the best-ranked place, pick the first time, send the invite.
  await tester.tap(find.byType(VenueCard).first);
  await tester.pumpAndSettle();
  final main = find.byType(Scrollable).first;
  // A later day, so the date is far enough ahead for a surprise (3h+).
  await tester.scrollUntilVisible(find.byKey(const ValueKey('day-1')), 300, scrollable: main);
  await tester.tap(find.byKey(const ValueKey('day-1')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const ValueKey('slot-0')), 300, scrollable: main);
  await tester.tap(find.byKey(const ValueKey('slot-0')));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const Key('send-invite')), 300, scrollable: main);
  await tester.tap(find.byKey(const Key('send-invite')));
  await tester.pumpAndSettle();

  // Back in the chat: a live invite card, then Karan (demo) says yes.
  expect(find.byKey(const Key('date-status')), findsOneWidget);
  expect(find.text('Waiting for Karan'), findsOneWidget);
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
  expect(find.text('Confirmed 🎉'), findsOneWidget);
  expect(find.textContaining('Karan: Said yes!'), findsOneWidget);
}
