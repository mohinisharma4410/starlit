"""Phase 0 kundli spike: verify our engine against independent sources.

Run from the repo root:
    pip install pyswisseph kalagana
    python tools/kundli_spike/verify.py [path/to/pyjhora/compatibility.py]

Checks
  A. Moon position: our Swiss Ephemeris pipeline vs kalagana's independent
     pure-Python ephemeris, 2,000 random Indian births.
  B. Koota-by-koota vs kalagana for every one of the 108 x 108 pada pairs,
     on the kootas where both use the same convention.
  C. Our Yoni / Gana tables vs PyJHora's (read from its source, not imported).
  D. Published worked example (Astrotalk): Chitra groom + Shravana bride = 17.5.
Writes a report to tools/kundli_spike/results.md
"""
from __future__ import annotations

import ast
import random
import statistics
import sys
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "functions"))

import kalagana  # noqa: E402
from kalagana.jyotish import match as kg_match  # noqa: E402

from kundli_engine import MoonProfile, ashtakoota, compute_kundli, to_vibe  # noqa: E402
from kundli_engine import tables as t  # noqa: E402

CITIES = [  # name, lat, lon
    ("Delhi", 28.6139, 77.2090), ("Mumbai", 19.0760, 72.8777), ("Kolkata", 22.5726, 88.3639),
    ("Chennai", 13.0827, 80.2707), ("Bengaluru", 12.9716, 77.5946), ("Hyderabad", 17.3850, 78.4867),
    ("Jaipur", 26.9124, 75.7873), ("Lucknow", 26.8467, 80.9462), ("Ahmedabad", 23.0225, 72.5714),
    ("Guwahati", 26.1445, 91.7362), ("Kochi", 9.9312, 76.2673), ("Chandigarh", 30.7333, 76.7794),
]
report: list[str] = ["# Phase 0 — Kundli Engine Verification Results", ""]


def log(line: str = "") -> None:
    print(line)
    report.append(line)


# ------------------------------------------------------------------ A. ephemeris
def check_ephemeris(n: int = 2000) -> None:
    log("## A. Moon position: Swiss Ephemeris vs kalagana (independent ephemeris)")
    rng = random.Random(42)
    diffs, nak_mismatch, rashi_mismatch, near = [], 0, 0, []
    for _ in range(n):
        name, lat, lon = rng.choice(CITIES)
        y, mo, d = rng.randint(1960, 2007), rng.randint(1, 12), rng.randint(1, 28)
        h, mi = rng.randint(0, 23), rng.randint(0, 59)
        ours = compute_kundli(y, mo, d, h, mi, "Asia/Kolkata", lat, lon)
        kg = kalagana.kundali(datetime(y, mo, d, h, mi, tzinfo=ZoneInfo("Asia/Kolkata")),
                              kalagana.Location(name, lat, lon), with_dasha=False).moon
        diff = (ours.moon_longitude - kg.longitude + 540) % 360 - 180
        diffs.append(abs(diff))
        if ours.moon.nakshatra != kg.nakshatra - 1:
            nak_mismatch += 1
            span = 360 / 27
            near.append(min(ours.moon_longitude % span, span - ours.moon_longitude % span))
        if ours.moon.rashi != kg.rashi:
            rashi_mismatch += 1
            near.append(min(ours.moon_longitude % 30, 30 - ours.moon_longitude % 30))
    log(f"- Births compared: **{n}** (12 Indian cities, 1960–2007, random times)")
    log(f"- Moon longitude difference: mean **{statistics.mean(diffs)*3600:.1f}″**, "
        f"max **{max(diffs)*3600:.1f}″** (a nakshatra pada is 12,000″ wide)")
    log(f"- Nakshatra disagreements: **{nak_mismatch}/{n}**; rashi disagreements: **{rashi_mismatch}/{n}**")
    if near:
        log(f"- Every disagreement was within **{max(near)*3600:.1f}″** of a boundary "
            "(the Moon crosses that in under a minute, so both answers are defensible)")
    log()


# ----------------------------------------------------------- B. kootas vs kalagana
def all_profiles() -> list[MoonProfile]:
    span = 360 / 27
    return [MoonProfile.from_longitude(nak * span + (p + 0.5) * span / 4) for nak in range(27) for p in range(4)]


def check_kootas_vs_kalagana() -> None:
    log("## B. Koota-by-koota vs kalagana (all 108 × 108 pada pairs = 11,664)")
    profiles = all_profiles()
    same_convention = {"Varna": "varna", "Graha Maitri": "maitri", "Bhakoot": "bhakoot", "Nadi": "nadi"}
    mism = {k: 0 for k in same_convention}
    for g in profiles:
        for b in profiles:
            ours = {k.key: k.score for k in ashtakoota(g, b).kootas}
            kg = {k.name: k.score for k in kg_match.ashtakoota(g.rashi, g.nakshatra + 1, b.rashi, b.nakshatra + 1).kootas}
            for kg_name, key in same_convention.items():
                if ours[key] != kg[kg_name]:
                    mism[kg_name] += 1
    log("| Koota | Mismatches |")
    log("|---|---|")
    for k, v in mism.items():
        log(f"| {k} | {v} |")
    log("")
    log("Not compared with kalagana (it documents these as simplified or uses a different convention): "
        "Vashya and Yoni (kalagana uses coarse tiers), Gana (kalagana scores it symmetrically), "
        "Tara (kalagana also treats Janma tara as malefic).")
    log()


# ------------------------------------------------------------ C. tables vs PyJHora
def pyjhora_tables(path: Path) -> dict:
    tree = ast.parse(path.read_text(encoding="utf-8"))
    wanted = {"YoniArray", "yoni_mappings", "gana_array"}
    out = {}
    for node in tree.body:
        if isinstance(node, ast.Assign) and isinstance(node.targets[0], ast.Name) and node.targets[0].id in wanted:
            out[node.targets[0].id] = ast.literal_eval(node.value)
    return out


def check_vs_pyjhora(path: Path | None) -> None:
    log("## C. Table comparison vs PyJHora (read as data only; PyJHora is AGPL, no code reused)")
    if not path or not path.exists():
        log("- Skipped (PyJHora source not provided)")
        log()
        return
    pj = pyjhora_tables(path)
    log(f"- Nakshatra → Yoni animal mapping identical: **{list(pj['yoni_mappings']) == list(t.YONI_BY_NAKSHATRA)}**")
    diffs = [(t.YONI_NAMES[i], t.YONI_NAMES[j], t.YONI_TABLE[i][j], pj["YoniArray"][i][j])
             for i in range(14) for j in range(14) if t.YONI_TABLE[i][j] != pj["YoniArray"][i][j]]
    log(f"- Yoni 14×14 cells that differ: **{len(diffs)}/196**")
    for a, b, ours, theirs in diffs:
        log(f"  - {a}–{b}: ours {ours}, PyJHora {theirs} (ours follows FindYourFate / aaps.space: Horse is friendly with Deer)")
    log(f"- Gana table (bride × groom) identical: **{[list(r) for r in t.GANA_TABLE] == pj['gana_array']}**")
    log()


# ------------------------------------------------------- D. published worked example
def check_published_example() -> None:
    log("## D. Published worked example (Astrotalk Ashtakoot guide)")
    span = 360 / 27
    groom = MoonProfile.from_longitude(13 * span + 0.5 * span / 4)  # Chitra pada 1 -> Kanya (Virgo)
    bride = MoonProfile.from_longitude(21 * span + 2.5 * span / 4)  # Shravana pada 3 -> Makara, 2nd half
    expected = {"varna": 1, "vashya": 0.5, "tara": 3, "yoni": 1, "maitri": 4, "gana": 0, "bhakoot": 0, "nadi": 8}
    res = ashtakoota(groom, bride)
    log("| Koota | Published | Ours | ✓ |")
    log("|---|---|---|---|")
    ok_all = True
    for k in res.kootas:
        ok = k.score == expected[k.key]
        ok_all &= ok
        log(f"| {k.key} | {expected[k.key]} | {k.score} | {'✅' if ok else '❌'} |")
    log(f"| **Total** | **17.5** | **{res.total}** | {'✅' if res.total == 17.5 else '❌'} |")
    log()
    v = to_vibe(res)
    log(f"What the user would see: **{v['percent']}% · {v['emoji']} {v['tag']}**: \"{v['line']}\" "
        f"Highlights: {', '.join(v['highlights'])}")
    log()
    assert ok_all and res.total == 17.5


# ------------------------------------------------------------ E. score distribution
def check_distribution() -> None:
    log("## E. Score distribution across all 11,664 pada pairs")
    profiles = all_profiles()
    totals = [ashtakoota(g, b).total for g in profiles for b in profiles]
    bands = {"28–36 Written in the stars": 0, "21–27.5 Beautiful vibe": 0,
             "18–20.5 Sparks with potential": 0, "<18 Unexpected pair": 0}
    for s in totals:
        key = list(bands)[0 if s >= 28 else 1 if s >= 21 else 2 if s >= 18 else 3]
        bands[key] += 1
    log(f"- Mean **{statistics.mean(totals):.1f}/36**, min {min(totals)}, max {max(totals)}")
    for k, v in bands.items():
        log(f"- {k}: {v/len(totals)*100:.1f}%")
    log()


if __name__ == "__main__":
    check_ephemeris()
    check_kootas_vs_kalagana()
    check_vs_pyjhora(Path(sys.argv[1]) if len(sys.argv) > 1 else None)
    check_published_example()
    check_distribution()
    out = Path(__file__).with_name("results.md")
    out.write_text("\n".join(report) + "\n", encoding="utf-8")
    print(f"\nReport written to {out}")
