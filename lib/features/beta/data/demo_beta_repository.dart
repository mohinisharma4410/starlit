import 'package:flutter/foundation.dart';

import '../domain/beta_models.dart';

/// Without Firebase: feedback and errors are kept in memory (and printed in debug).
class DemoBetaRepository implements BetaRepository {
  DemoBetaRepository({this.config = const AppConfig()});

  final AppConfig config;
  final feedback = <({FeedbackKind kind, String text, String screen})>[];
  final errors = <({String message, bool fatal})>[];

  @override
  Stream<AppConfig> watchAppConfig() => Stream.value(config);

  @override
  Future<void> sendFeedback(FeedbackKind kind, String text, {String screen = ''}) async {
    final clean = text.trim();
    if (clean.isEmpty) throw const BetaFailure('Please write a few words.');
    if (clean.length > maxFeedbackLength) throw const BetaFailure('Please keep it under $maxFeedbackLength characters.');
    feedback.add((kind: kind, text: clean, screen: screen));
  }

  @override
  Future<void> reportError(String message, String stack, {required bool fatal}) async {
    errors.add((message: message, fatal: fatal));
    debugPrint('Starlit error${fatal ? ' (fatal)' : ''}: $message');
  }
}
