import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/error_reporter.dart';
import 'features/beta/application/beta_providers.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The app still runs before `flutterfire configure` has been done, so the
  // UI can be worked on right away. The Profile tab shows the Firebase status.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    firebaseReady = true;
  } catch (e) {
    debugPrint('Firebase not configured yet: $e');
  }

  final container = ProviderContainer(overrides: [firebaseReadyProvider.overrideWithValue(firebaseReady)]);
  // Phase 10: errors from beta phones show up in the admin panel (release builds only).
  if (kReleaseMode) ErrorReporter(container.read(betaRepositoryProvider).reportError).install();

  runApp(UncontrolledProviderScope(container: container, child: const StarlitApp()));
}
