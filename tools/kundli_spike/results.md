# Phase 0 — Kundli Engine Verification Results

## A. Moon position: Swiss Ephemeris vs kalagana (independent ephemeris)
- Births compared: **2000** (12 Indian cities, 1960–2007, random times)
- Moon longitude difference: mean **14.3″**, max **22.9″** (a nakshatra pada is 12,000″ wide)
- Nakshatra disagreements: **0/2000**; rashi disagreements: **1/2000**
- Every disagreement was within **11.3″** of a boundary (the Moon crosses that in under a minute, so both answers are defensible)

## B. Koota-by-koota vs kalagana (all 108 × 108 pada pairs = 11,664)
| Koota | Mismatches |
|---|---|
| Varna | 0 |
| Graha Maitri | 0 |
| Bhakoot | 0 |
| Nadi | 0 |

Not compared with kalagana (it documents these as simplified or uses a different convention): Vashya and Yoni (kalagana uses coarse tiers), Gana (kalagana scores it symmetrically), Tara (kalagana also treats Janma tara as malefic).

## C. Table comparison vs PyJHora (read as data only; PyJHora is AGPL, no code reused)
- Nakshatra → Yoni animal mapping identical: **True**
- Yoni 14×14 cells that differ: **2/196**
  - Horse–Deer: ours 3, PyJHora 1 (ours follows FindYourFate / aaps.space: Horse is friendly with Deer)
  - Deer–Horse: ours 3, PyJHora 1 (ours follows FindYourFate / aaps.space: Horse is friendly with Deer)
- Gana table (bride × groom) identical: **True**

## D. Published worked example (Astrotalk Ashtakoot guide)
| Koota | Published | Ours | ✓ |
|---|---|---|---|
| varna | 1 | 1.0 | ✅ |
| vashya | 0.5 | 0.5 | ✅ |
| tara | 3 | 3.0 | ✅ |
| yoni | 1 | 1.0 | ✅ |
| maitri | 4 | 4.0 | ✅ |
| gana | 0 | 0.0 | ✅ |
| bhakoot | 0 | 0.0 | ✅ |
| nadi | 8 | 8.0 | ✅ |
| **Total** | **17.5** | **17.5** | ✅ |

What the user would see: **49% · 🌙 Unexpected pair**: "Opposites can attract." Highlights: Built for the long run, Luck is on your side

## E. Score distribution across all 11,664 pada pairs
- Mean **20.7/36**, min 2.0, max 36.0
- 28–36 Written in the stars: 11.7%
- 21–27.5 Beautiful vibe: 39.4%
- 18–20.5 Sparks with potential: 18.0%
- <18 Unexpected pair: 30.9%

