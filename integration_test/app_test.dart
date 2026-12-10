// On-device end-to-end tests (Phase 10). Run on a phone or emulator:
//   flutter test integration_test
// They use demo mode, so no Firebase project or network is needed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:starlit/features/planner/presentation/widgets/venue_card.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a new member signs up, fills all 6 steps and sees their matches', (tester) async {
    await startDemoApp(tester);

    await tester.enterText(find.byKey(const Key('phone-field')), '9876500011');
    await tester.pump();
    await tapKey(tester, 'send-code');
    await tester.enterText(find.byKey(const Key('otp-field')), '123456');
    await settle(tester);
    expect(find.text("Let's start with you"), findsOneWidget);

    // 1. Basics
    await tester.enterText(find.byKey(const Key('name-field')), 'Meera');
    await tapText(tester, 'Woman');
    await tapText(tester, 'Men');
    await tapKey(tester, 'onboarding-continue');

    // 2. Birth: the date picker opens on a sensible default; time unknown; place.
    expect(find.text('Your stars'), findsOneWidget);
    await tapText(tester, 'Choose date');
    await tapText(tester, 'OK');
    await tapText(tester, "I don't know my exact birth time");
    await tapText(tester, 'Town or city of birth');
    await tester.enterText(find.byType(TextField).last, 'Pune');
    await settle(tester, const Duration(seconds: 1));
    await tapOn(tester, find.widgetWithText(ListTile, 'Pune'));
    await tapKey(tester, 'consent-box');
    await tapKey(tester, 'onboarding-continue');

    // 3. Food
    await tapText(tester, 'Vegetarian');
    await tapText(tester, 'Italian');
    await tapText(tester, 'Chai');
    await tapKey(tester, 'onboarding-continue');

    // 4. Date style
    await tapText(tester, '₹1,000 – 2,500');
    await tapText(tester, 'Cosy cafe');
    await tapKey(tester, 'onboarding-continue');

    // 5. Little things
    await tapText(tester, 'Sunflowers');
    await tapText(tester, 'Dark');
    await tapText(tester, 'Reading');
    await tapKey(tester, 'onboarding-continue');

    // 6. Location
    await tapText(tester, 'Current city');
    await tester.enterText(find.byType(TextField).last, 'Bengaluru');
    await settle(tester, const Duration(seconds: 1));
    await tapOn(tester, find.widgetWithText(ListTile, 'Bengaluru'));
    await tapKey(tester, 'onboarding-continue');

    expect(find.text('Your matches'), findsOneWidget);
    expect(find.textContaining('%'), findsWidgets);
  });

  testWidgets('feed -> chat -> plan a date -> they say yes -> table paid -> checked in', (tester) async {
    await startDemoApp(tester);
    await signInWithDemoAccount(tester);

    // The feed: pass on the first person (the card slides away).
    final firstPass = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('pass-'),
    );
    expect(firstPass, findsWidgets);
    await tapOn(tester, firstPass);

    // Aditya is a new match: say hi, then invite him to the best place for you two.
    await tapOn(tester, find.byIcon(Icons.chat_bubble_outline_rounded));
    await tapText(tester, 'Aditya');
    await tester.enterText(find.byKey(const Key('message-field')), 'Hi Aditya! Coffee this week?');
    await tester.pump();
    await tapKey(tester, 'send-message');
    expect(find.text('Hi Aditya! Coffee this week?'), findsOneWidget);

    await tapKey(tester, 'plan-a-date');
    expect(find.byKey(const Key('first-date-note')), findsOneWidget, reason: 'first dates: public places only');
    await tapOn(tester, find.byType(VenueCard));
    final main = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const ValueKey('day-1')), 300, scrollable: main);
    await tapKey(tester, 'day-1');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('slot-0')), 300, scrollable: main);
    await tapKey(tester, 'slot-0');
    await tester.scrollUntilVisible(find.byKey(const Key('send-invite')), 300, scrollable: main);
    await tapKey(tester, 'send-invite');
    expect(find.text('Waiting for Aditya'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // the demo match answers
    await settle(tester);
    expect(find.text('Confirmed 🎉'), findsOneWidget);
    expect(find.byKey(const Key('share-my-date')), findsOneWidget);

    // Reserve a table (test payment), then the venue scans the check-in QR.
    await tester.scrollUntilVisible(find.byKey(const Key('reserve-table')), 300, scrollable: find.byType(Scrollable).first);
    await tapKey(tester, 'reserve-table');
    await tapKey(tester, 'test-pay');
    expect(find.byKey(const Key('table-reserved')), findsOneWidget);
    await tapKey(tester, 'show-qr');
    await tapKey(tester, 'demo-venue-scan');
    expect(find.byKey(const Key('table-checked-in')), findsOneWidget);
  });
}
