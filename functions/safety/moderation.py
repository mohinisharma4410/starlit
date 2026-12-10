"""Chat text checks. Mirrored in Dart (lib/features/safety/domain/text_check.dart)
so the sender gets a nudge before sending; the server decides.

  hide  abuse, slurs, threats or sexual harassment: the message is hidden from
        the recipient and a report is opened automatically
  warn  a phone number, a UPI id, a link, or talk of money: delivered, with a
        safety tip shown to the recipient ("Never send money to someone you
        haven't met")
  ok    everything else
"""
from __future__ import annotations

import re
import unicodedata

# Kept short and specific on purpose: false positives in a dating chat hurt.
# Normalised words (lowercase, look-alike characters mapped, repeats squeezed).
ABUSE = {
    # English
    "bitch", "slut", "whore", "cunt", "retard", "faggot", "fag", "nigger", "nigga",
    # Hindi / Hinglish
    "chutiya", "chutiye", "madarchod", "behenchod", "bhenchod", "bhosdike", "bhosdi", "randi", "gandu",
    "harami", "kutiya", "chinal", "lauda", "lavda", "lodu",
}
ABUSE_PHRASES = [
    r"\b(i('| wi)ll|gonna|going to)\s+(kill|hurt|rape|stab|beat)\s+(you|u)\b",
    r"\b(send|show)\s+(me\s+)?(nudes?|your\s+(boobs|body))\b",
    r"\bkill\s+yourself\b",
]
LEET = str.maketrans({"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"})

PHONE = re.compile(r"(?:\+?91[\s-]*)?\b[6-9](?:[\s-]*\d){9}\b")
UPI = re.compile(r"\b[\w.\-]{2,}@(?:upi|ybl|ibl|axl|paytm|apl|okaxis|oksbi|okhdfcbank|okicici|yesbank|kotak)\b", re.I)
LINK = re.compile(r"(https?://|www\.)\S+|\b[\w-]+\.(com|in|net|org|xyz|link|ly)\b(/\S*)?", re.I)
MONEY = re.compile(
    r"\b(send|transfer|lend|need|pay)\s+(me\s+)?(some\s+)?(money|cash|rs\.?|₹|inr|\d{3,})"
    r"|\b(gift\s*card|bitcoin|crypto|usdt|forex|investment plan|trading tips?)\b"
    r"|\b(urgent|emergency)\b.{0,40}\b(money|payment|transfer|₹|rs)\b",
    re.I,
)


def _normal(text: str) -> str:
    t = unicodedata.normalize("NFKC", text).lower()
    return t


def _words(text: str) -> list[str]:
    t = _normal(text).translate(LEET)
    t = re.sub(r"(.)\1{2,}", r"\1\1", t)  # "biiiitch" -> "biitch"
    words = re.findall(r"[a-z]+", t)
    squeezed = [re.sub(r"(.)\1+", r"\1", w) for w in words]  # and "biitch" -> "bitch"
    return words + squeezed


def check_text(text: str) -> dict:
    """{"action": ok|warn|hide, "reasons": [...]} (reasons sorted, no repeats)."""
    if not isinstance(text, str) or not text.strip():
        return {"action": "ok", "reasons": []}
    reasons: set[str] = set()
    if any(w in ABUSE for w in _words(text)) or any(re.search(p, _normal(text)) for p in ABUSE_PHRASES):
        reasons.add("abuse")
    if PHONE.search(text):
        reasons.add("phone")
    if UPI.search(text):
        reasons.add("upi")
    if LINK.search(text) and "upi" not in reasons:
        reasons.add("link")
    if MONEY.search(_normal(text)):
        reasons.add("money")
    action = "hide" if "abuse" in reasons else ("warn" if reasons else "ok")
    return {"action": action, "reasons": sorted(reasons)}
