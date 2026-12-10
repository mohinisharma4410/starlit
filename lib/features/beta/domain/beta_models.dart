/// Beta & release (Phase 10): the version gate and in-app feedback.
library;

/// `config/app`, set from the admin panel's Beta page.
class AppConfig {
  const AppConfig({this.minBuild = 0, this.latestBuild = 0, this.message = '', this.androidUrl = '', this.iosUrl = ''});

  final int minBuild;
  final int latestBuild;
  final String message;
  final String androidUrl;
  final String iosUrl;

  static AppConfig fromMap(Map<String, dynamic>? m) {
    if (m == null) return const AppConfig();
    return AppConfig(
      minBuild: (m['minBuild'] as num?)?.toInt() ?? 0,
      latestBuild: (m['latestBuild'] as num?)?.toInt() ?? 0,
      message: m['message'] as String? ?? '',
      androidUrl: m['androidUrl'] as String? ?? '',
      iosUrl: m['iosUrl'] as String? ?? '',
    );
  }

  String storeUrl(String platform) => platform == 'ios' ? iosUrl : androidUrl;
}

enum UpdateStatus { current, available, required }

UpdateStatus updateStatus(AppConfig c, int build) {
  if (build < c.minBuild) return UpdateStatus.required;
  if (build < c.latestBuild) return UpdateStatus.available;
  return UpdateStatus.current;
}

enum FeedbackKind {
  bug('bug', '🐞', 'Something broke'),
  idea('idea', '💡', 'An idea'),
  love('love', '💕', 'Something I love'),
  other('other', '💬', 'Something else');

  const FeedbackKind(this.code, this.emoji, this.label);
  final String code;
  final String emoji;
  final String label;
}

const maxFeedbackLength = 2000;

class BetaFailure implements Exception {
  const BetaFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class BetaRepository {
  Stream<AppConfig> watchAppConfig();
  Future<void> sendFeedback(FeedbackKind kind, String text, {String screen = ''});

  /// Best effort: never throws.
  Future<void> reportError(String message, String stack, {required bool fatal});
}
