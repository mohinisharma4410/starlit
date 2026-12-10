/// Chat text checks. Mirrors functions/safety/moderation.py (fixtures:
/// test/fixtures/text_check_vectors.json) so the sender gets a gentle nudge
/// before sending. The server still decides what the other person sees.
library;

enum TextAction { ok, warn, hide }

class TextCheck {
  const TextCheck(this.action, this.reasons);
  final TextAction action;

  /// Sorted: abuse, link, money, phone, upi.
  final List<String> reasons;

  bool get ok => action == TextAction.ok;
}

const _abuse = {
  // English
  'bitch', 'slut', 'whore', 'cunt', 'retard', 'faggot', 'fag', 'nigger', 'nigga',
  // Hindi / Hinglish
  'chutiya', 'chutiye', 'madarchod', 'behenchod', 'bhenchod', 'bhosdike', 'bhosdi', 'randi', 'gandu',
  'harami', 'kutiya', 'chinal', 'lauda', 'lavda', 'lodu',
};

final _abusePhrases = [
  RegExp(r"\b(i('| wi)ll|gonna|going to)\s+(kill|hurt|rape|stab|beat)\s+(you|u)\b"),
  RegExp(r'\b(send|show)\s+(me\s+)?(nudes?|your\s+(boobs|body))\b'),
  RegExp(r'\bkill\s+yourself\b'),
];

const _leet = {'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '@': 'a', r'$': 's', '!': 'i'};

final _phone = RegExp(r'(?:\+?91[\s-]*)?\b[6-9](?:[\s-]*\d){9}\b');
final _upi = RegExp(
  r'\b[\w.\-]{2,}@(?:upi|ybl|ibl|axl|paytm|apl|okaxis|oksbi|okhdfcbank|okicici|yesbank|kotak)\b',
  caseSensitive: false,
);
final _link = RegExp(r'(https?://|www\.)\S+|\b[\w-]+\.(com|in|net|org|xyz|link|ly)\b(/\S*)?', caseSensitive: false);
final _money = RegExp(
  r'\b(send|transfer|lend|need|pay)\s+(me\s+)?(some\s+)?(money|cash|rs\.?|₹|inr|\d{3,})'
  r'|\b(gift\s*card|bitcoin|crypto|usdt|forex|investment plan|trading tips?)\b'
  r'|\b(urgent|emergency)\b.{0,40}\b(money|payment|transfer|₹|rs)\b',
  caseSensitive: false,
);

List<String> _words(String text) {
  var t = text.toLowerCase().split('').map((c) => _leet[c] ?? c).join();
  t = t.replaceAllMapped(RegExp(r'(.)\1{2,}'), (m) => '${m[1]}${m[1]}');
  final words = [for (final m in RegExp('[a-z]+').allMatches(t)) m[0]!];
  final squeezed = [for (final w in words) w.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!)];
  return [...words, ...squeezed];
}

TextCheck checkText(String text) {
  if (text.trim().isEmpty) return const TextCheck(TextAction.ok, []);
  final lower = text.toLowerCase();
  final reasons = <String>{};
  if (_words(text).any(_abuse.contains) || _abusePhrases.any((p) => p.hasMatch(lower))) reasons.add('abuse');
  if (_phone.hasMatch(text)) reasons.add('phone');
  if (_upi.hasMatch(text)) reasons.add('upi');
  if (_link.hasMatch(text) && !reasons.contains('upi')) reasons.add('link');
  if (_money.hasMatch(lower)) reasons.add('money');
  final action = reasons.contains('abuse')
      ? TextAction.hide
      : reasons.isNotEmpty
          ? TextAction.warn
          : TextAction.ok;
  return TextCheck(action, reasons.toList()..sort());
}

/// Shown to the sender before a risky message goes out.
String? senderNudge(TextCheck c) {
  if (c.action == TextAction.hide) {
    return "This message looks hurtful, so it won't be delivered. Starlit is for kindness, even when things don't click.";
  }
  if (c.reasons.contains('money') || c.reasons.contains('upi')) {
    return 'Talking about money this early can feel like a red flag to your match. Send anyway?';
  }
  if (c.reasons.contains('phone') || c.reasons.contains('link')) {
    return 'Sharing your number or links is your call. Many people wait until after the first date. Send anyway?';
  }
  return null;
}

/// Shown under a delivered message that the server flagged.
String? readerTip(List<String> flags) {
  if (flags.contains('money') || flags.contains('upi')) {
    return "Never send money or gift cards to someone you haven't met.";
  }
  if (flags.contains('link')) return 'Be careful with links. Starlit will never ask for your OTP.';
  if (flags.contains('phone')) return 'Keep chatting here until you feel sure. You can always share your number later.';
  return null;
}
