import 'package:flutter/foundation.dart';

/// Keep in step with `version:` in pubspec.yaml (a test checks). Bump the
/// build number for every beta or store upload.
const appVersion = '0.10.0';
const appBuild = 10;

/// android | ios | web | other, as the server expects.
String get platformName {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'other',
  };
}
