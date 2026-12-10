"""Shared test vectors for the Dart chat text check.

    python tools/safety/generate_fixtures.py
writes test/fixtures/text_check_vectors.json (used by test/safety/safety_test.dart)
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))

from safety.moderation import check_text  # noqa: E402

TEXTS = [
    "", "   ", "hey, how was your weekend?", "Let's meet at 7:30 at Bean & Bloom", "I scored 9876 points lol",
    "My pin is 560038", "Call me on 98765 43210", "my number is +91-9876543210", "+91 98765-43210 whatsapp me",
    "5123456789 is not a mobile", "pay me at asha.k@okaxis", "UPI: rohan99@ybl", "email me at rohan@gmail.com",
    "see www.example.com", "https://insta.gram/me", "check out starlit.in/blog", "I love the .com era",
    "can you send me 5000? it's urgent", "need money for my mother", "I have a great crypto investment plan",
    "buy me a gift card?", "urgent!! I need a transfer of money today", "I paid 300 for coffee",
    "you b1tch", "chutiyaaaa", "CHUTIYA", "I'll kill you", "i will hurt you", "send me nudes", "show me your body",
    "kill yourself", "this skill is great", "that movie was killer", "Scunthorpe is a town", "bitchin' playlist",
    "the class assignment", "harami haha jk", "wow gandu", "assam tea", "Glassy", "B!tch", "5lut",
    "Dinner at 8? I'll share the address on chat", "😊😊😊", "Hiiiii", "मुझे चाय पसंद है",
]


def main():
    cases = [{"text": t, **check_text(t)} for t in TEXTS]
    out = ROOT / "test" / "fixtures" / "text_check_vectors.json"
    out.write_text(json.dumps({"cases": cases}, indent=1, ensure_ascii=False), encoding="utf-8")
    print(f"wrote {len(cases)} cases -> {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
