import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/app/app.dart';
import 'package:starlit/app/providers.dart';

/// Starts the real app in demo mode (no Firebase), so these tests run the
/// same on any phone or emulator, and never touch real users.
Future<void> startDemoApp(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [firebaseReadyProvider.overrideWithValue(false)],
    child: const StarlitApp(),
  ));
  await settle(tester);
}

/// pumpAndSettle, but tolerant of real I/O (asset loading) on a device.
Future<void> settle(WidgetTester tester, [Duration extra = const Duration(milliseconds: 300)]) async {
  await tester.pumpAndSettle();
  await tester.pump(extra);
  await tester.pumpAndSettle();
}

/// Scrolls [finder] into view, taps it, and waits for the UI to settle.
Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await settle(tester);
}

Future<void> tapKey(WidgetTester tester, String key) => tapOn(tester, find.byKey(Key(key)));
Future<void> tapText(WidgetTester tester, String text) => tapOn(tester, find.textContaining(text));

Future<void> signInWithDemoAccount(WidgetTester tester) async {
  await tapKey(tester, 'use-demo-account');
  await tapKey(tester, 'fill-demo-code');
}
