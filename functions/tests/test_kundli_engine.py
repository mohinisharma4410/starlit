"""Run from functions/:  python -m pytest -q"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from kundli_engine import MoonProfile, ashtakoota, compute_kundli, match, to_vibe  # noqa: E402

SPAN = 360 / 27


def nak(n: int, pada: int) -> MoonProfile:
    """Profile at the middle of a given nakshatra (0-based) and pada (1..4)."""
    return MoonProfile.from_longitude(n * SPAN + (pada - 0.5) * SPAN / 4)


def test_published_astrotalk_example():
    res = ashtakoota(groom=nak(13, 1), bride=nak(21, 3))  # Chitra groom, Shravana bride
    assert {k.key: k.score for k in res.kootas} == {
        "varna": 1, "vashya": 0.5, "tara": 3, "yoni": 1, "maitri": 4, "gana": 0, "bhakoot": 0, "nadi": 8}
    assert res.total == 17.5


def test_same_nakshatra_same_pada():
    res = ashtakoota(nak(3, 2), nak(3, 2))  # Rohini + Rohini
    scores = {k.key: k.score for k in res.kootas}
    assert scores["nadi"] == 0           # same nadi -> Nadi dosha
    assert scores["yoni"] == 4 and scores["gana"] == 6 and scores["bhakoot"] == 7 and scores["tara"] == 3


def test_max_scores_and_range():
    for g in range(27):
        for b in range(27):
            res = ashtakoota(nak(g, 1), nak(b, 4))
            assert 0 <= res.total <= 36
            for k in res.kootas:
                assert 0 <= k.score <= k.max


def test_from_longitude_boundaries():
    p = MoonProfile.from_longitude(0.0)
    assert (p.rashi, p.nakshatra, p.pada) == (0, 0, 1)
    p = MoonProfile.from_longitude(359.9999)
    assert (p.rashi, p.nakshatra, p.pada) == (11, 26, 4)
    p = MoonProfile.from_longitude(30.0)
    assert (p.rashi, p.nakshatra, p.pada) == (1, 2, 2)  # Krittika pada 2 starts Vrishabha


def test_vashya_half_sign_split():
    dhanu_first, dhanu_second = MoonProfile.from_longitude(254.0), MoonProfile.from_longitude(256.0)
    makara_first, makara_second = MoonProfile.from_longitude(284.0), MoonProfile.from_longitude(286.0)
    mithuna = MoonProfile.from_longitude(65.0)  # Nara
    v = lambda g, b: {k.key: k.score for k in ashtakoota(g, b).kootas}["vashya"]  # noqa: E731
    assert v(dhanu_first, mithuna) == 2.0     # Nara + Nara
    assert v(dhanu_second, mithuna) == 1.0    # Chatushpada groom, Nara bride
    assert v(makara_first, mithuna) == 1.0    # Chatushpada groom, Nara bride
    assert v(makara_second, mithuna) == 0.5   # Jalachara groom, Nara bride


def test_orientation():
    a, b = nak(0, 1), nak(9, 1)  # Ashwini (Deva) / Magha (Rakshasa): gana is asymmetric
    assert match(a, b, "man", "woman").total == ashtakoota(a, b).total
    assert match(a, b, "woman", "man").total == ashtakoota(b, a).total
    avg = match(a, b, "woman", "woman").total
    assert avg == (ashtakoota(a, b).total + ashtakoota(b, a).total) / 2


def test_vibe_bands():
    res = ashtakoota(nak(13, 1), nak(21, 3))
    v = to_vibe(res)
    assert v["percent"] == 49 and v["tag"] == "Unexpected pair"
    assert len(v["breakdown"]) == 8 and "guna" not in str(v).lower()


def test_compute_kundli_known_chart():
    # 14 Mar 1995, 10:30 IST, Delhi -> Moon in Karka, Ashlesha (cross-checked with kalagana)
    k = compute_kundli(1995, 3, 14, 10, 30, "Asia/Kolkata", 28.6139, 77.2090)
    assert k.moon.rashi == 3 and k.moon.nakshatra == 8
    assert not k.birth_time_approx


def test_unknown_birth_time_uses_noon_and_flags():
    k = compute_kundli(1998, 7, 1, None, None, "Asia/Kolkata", 19.076, 72.8777)
    assert k.birth_time_approx
    assert k.to_dict()["birthTimeApprox"] is True
