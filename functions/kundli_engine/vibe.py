"""Turn a guna score into what users actually see: %, a tag, a line, highlights.

Users never see "guna", "dosha", "Nadi" or "18/36".
Mirrored in Dart: lib/features/kundli/domain/match_vibe.dart
"""
from __future__ import annotations

import math

from .ashtakoota import AshtakootaResult

FRIENDLY_NAMES = {
    "varna": "Shared values",
    "vashya": "Natural pull",
    "tara": "Luck together",
    "yoni": "Physical chemistry",
    "maitri": "Mind connection",
    "gana": "Temperament match",
    "bhakoot": "Emotional bond",
    "nadi": "Long-term harmony",
}

HIGHLIGHT_LINES = {
    "varna": "You value the same things",
    "vashya": "There's a natural pull between you",
    "tara": "Luck is on your side",
    "yoni": "The chemistry is real",
    "maitri": "Your mind connection is rare",
    "gana": "Your temperaments just fit",
    "bhakoot": "Your emotional bond runs deep",
    "nadi": "Built for the long run",
}

# (min guna score, tag, emoji, line). Checked top-down.
BANDS = (
    (28.0, "Written in the stars", "✨", "Your energies just click."),
    (21.0, "Beautiful vibe", "💫", "You two balance each other out."),
    (18.0, "Sparks with potential", "🔥", "Worth a coffee to find out."),
    (0.0, "Unexpected pair", "🌙", "Opposites can attract."),
)


def to_vibe(result: AshtakootaResult) -> dict:
    # Half-up rounding (Python's round() is banker's rounding; Dart's .round() is half-up).
    percent = int(math.floor(result.total / 36.0 * 100 + 0.5))
    tag, emoji, line = next((b[1], b[2], b[3]) for b in BANDS if result.total >= b[0])
    # Top 2 kootas by how full they are; heavier koota wins ties.
    ranked = sorted(result.kootas, key=lambda k: (k.score / k.max, k.max), reverse=True)
    highlights = [HIGHLIGHT_LINES[k.key] for k in ranked[:2] if k.score > 0]
    return {
        "percent": percent,
        "tag": tag,
        "emoji": emoji,
        "line": line,
        "highlights": highlights,
        "breakdown": [
            {"label": FRIENDLY_NAMES[k.key], "fill": round(k.score / k.max, 3)} for k in result.kootas
        ],
    }
