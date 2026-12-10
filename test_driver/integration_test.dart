// Saves screenshots taken by integration_test/screenshots_test.dart to
// screenshots/<name>.png on your computer. See docs/PHASE_10.md §6.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
      onScreenshot: (name, bytes, [args]) async {
        final file = File('screenshots/$name.png');
        await file.create(recursive: true);
        await file.writeAsBytes(bytes);
        return true;
      },
    );
