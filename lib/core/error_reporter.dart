import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Sends uncaught Flutter and Dart errors to the admin panel's Beta page
/// (Phase 10). Deduplicated per run and capped, so a crash loop can't flood it.
class ErrorReporter {
  ErrorReporter(this._send, {this.maxPerRun = 20});

  final Future<void> Function(String message, String stack, {required bool fatal}) _send;
  final int maxPerRun;
  final _seen = <String>{};
  int sent = 0;

  /// Records one error. Returns whether it was sent.
  bool record(Object error, StackTrace? stack, {bool fatal = false}) {
    final message = '$error';
    final trace = '${stack ?? ''}';
    final key = '$message|${trace.split('\n').take(3).join('|')}';
    if (sent >= maxPerRun || !_seen.add(key)) return false;
    sent++;
    unawaited(_send(message.length > 500 ? message.substring(0, 500) : message,
        trace.length > 4000 ? trace.substring(0, 4000) : trace,
        fatal: fatal));
    return true;
  }

  /// Hooks into Flutter (build/layout/paint errors) and the platform (async errors).
  void install() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      record(details.exception, details.stack, fatal: false);
    };
    final platformPrevious = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, fatal: true);
      return platformPrevious?.call(error, stack) ?? true;
    };
  }
}
