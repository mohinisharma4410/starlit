// Store screenshots from the demo account (Phase 10). On a phone or emulator:
//   flutter drive --driver=test_driver/integration_test.dart --target=integration_test/screenshots_test.dart
// PNGs land in screenshots/. Use a 1080x1920+ device (e.g. Pixel 7) for Play Store sizes.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester, const Duration(seconds: 1)); // let rings and reveals finish
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  testWidgets('store screenshots', (tester) async {
    await startDemoApp(tester);
    await shot(tester, '01_welcome');

    await signInWithDemoAccount(tester);
    await shot(tester, '02_matches');

    final firstCard = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('card-safety-'),
    );
    if (firstCard.evaluate().isNotEmpty) {
      // Tap the card body (not the menu) to open the "why you match" breakdown.
      await tester.tap(find.textContaining('km away').first);
      await shot(tester, '03_why_you_match');
      await tester.tapAt(const Offset(20, 60)); // close the sheet
      await settle(tester);
    }

    await tapOn(tester, find.byIcon(Icons.chat_bubble_outline_rounded));
    await shot(tester, '04_chats');
    await tapText(tester, 'I made us a Day Out plan');
    await shot(tester, '05_chat_with_dates');
    await tester.pageBack();
    await settle(tester);

    await tapOn(tester, find.byIcon(Icons.local_cafe_outlined));
    await shot(tester, '06_plan_a_date');

    await tapOn(tester, find.byIcon(Icons.map_outlined));
    await tapKey(tester, 'day-out-pair-demo_m5');
    await shot(tester, '07_day_out');
    await tester.pageBack();
    await settle(tester);

    await tapOn(tester, find.byIcon(Icons.person_outline_rounded));
    await shot(tester, '08_profile');
  });
}
