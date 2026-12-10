"""Ashtakoota reference tables.

Conventions follow the tables most widely published by North Indian
matching portals (OnlineJyotish, Astroyogi, FindYourFate, Astrotalk).
Where sources disagree, the choice is noted next to the table.

Indexing:
  rashi      0..11  (0 = Mesha / Aries)
  nakshatra  0..26  (0 = Ashwini)

Every table here is mirrored 1:1 in
lib/features/kundli/domain/ashtakoota_tables.dart. If you change one, change both
and re-run tools/kundli_spike/generate_fixtures.py.
"""

RASHI_NAMES = (
    "Mesha", "Vrishabha", "Mithuna", "Karka", "Simha", "Kanya",
    "Tula", "Vrischika", "Dhanu", "Makara", "Kumbha", "Meena",
)

NAKSHATRA_NAMES = (
    "Ashwini", "Bharani", "Krittika", "Rohini", "Mrigashira", "Ardra",
    "Punarvasu", "Pushya", "Ashlesha", "Magha", "Purva Phalguni",
    "Uttara Phalguni", "Hasta", "Chitra", "Swati", "Vishakha", "Anuradha",
    "Jyeshtha", "Mula", "Purva Ashadha", "Uttara Ashadha", "Shravana",
    "Dhanishta", "Shatabhisha", "Purva Bhadrapada", "Uttara Bhadrapada",
    "Revati",
)

# ---------------------------------------------------------------- 1. Varna (1)
# Rank: 4 Brahmin (water signs), 3 Kshatriya (fire), 2 Vaishya (earth), 1 Shudra (air).
# Score 1 if groom's rank >= bride's rank.
VARNA_RANK_BY_RASHI = (3, 2, 1, 4, 3, 2, 1, 4, 3, 2, 1, 4)

# --------------------------------------------------------------- 2. Vashya (2)
CHATUSHPADA, NARA, JALACHARA, VANACHARA, KEETA = range(5)
VASHYA_NAMES = ("Chatushpada", "Nara", "Jalachara", "Vanachara", "Keeta")
# Dhanu and Makara are split at 15 degrees, see vashya_group().
VASHYA_BY_RASHI = (
    CHATUSHPADA, CHATUSHPADA, NARA, JALACHARA, VANACHARA, NARA,
    NARA, KEETA, None, None, NARA, JALACHARA,
)
# Rows = bride, columns = groom. Source: OnlineJyotish (matches the
# Astrotalk worked example: Jalachara bride + Nara groom = 0.5).
VASHYA_TABLE = (
    (2.0, 1.0, 1.0, 0.0, 1.0),
    (1.0, 2.0, 0.5, 0.0, 1.0),
    (1.0, 0.5, 2.0, 1.0, 1.0),
    (0.0, 0.0, 1.0, 2.0, 0.0),
    (1.0, 0.0, 1.0, 0.0, 2.0),
)


def vashya_group(rashi: int, degree_in_sign: float) -> int:
    """Vashya group, applying the Dhanu / Makara half-sign split."""
    if rashi == 8:  # Dhanu: first half Nara, second half Chatushpada
        return NARA if degree_in_sign < 15.0 else CHATUSHPADA
    if rashi == 9:  # Makara: first half Chatushpada, second half Jalachara
        return CHATUSHPADA if degree_in_sign < 15.0 else JALACHARA
    return VASHYA_BY_RASHI[rashi]


# ------------------------------------------------------------------ 3. Tara (3)
# Count from one star to the other (inclusive), take remainder mod 9.
# Remainders 3 (Vipat), 5 (Pratyari), 7 (Vadha) are inauspicious -> 0, else 1.5.
# Done in both directions, max 3.
TARA_BAD_REMAINDERS = (3, 5, 7)

# ------------------------------------------------------------------ 4. Yoni (4)
HORSE, ELEPHANT, SHEEP, SERPENT, DOG, CAT, RAT, COW, BUFFALO, TIGER, DEER, MONKEY, MONGOOSE, LION = range(14)
YONI_NAMES = (
    "Horse", "Elephant", "Sheep", "Serpent", "Dog", "Cat", "Rat", "Cow",
    "Buffalo", "Tiger", "Deer", "Monkey", "Mongoose", "Lion",
)
YONI_BY_NAKSHATRA = (
    HORSE, ELEPHANT, SHEEP, SERPENT, SERPENT, DOG, CAT, SHEEP, CAT, RAT, RAT,
    COW, BUFFALO, TIGER, BUFFALO, TIGER, DEER, DEER, DOG, MONKEY, MONGOOSE,
    MONKEY, LION, HORSE, LION, COW, ELEPHANT,
)
# Symmetric 14x14 table. 4 same, 3 friendly, 2 neutral, 1 unfriendly, 0 sworn enemies.
# Horse-Deer = 3 follows FindYourFate / aaps.space ("Horse friendly with serpent, deer, monkey").
YONI_TABLE = (
    #  Hor Ele She Ser Dog Cat Rat Cow Buf Tig Dee Mon Mgs Lio
    (4, 2, 2, 3, 2, 2, 2, 1, 0, 1, 3, 3, 2, 1),  # Horse
    (2, 4, 3, 3, 2, 2, 2, 2, 3, 1, 2, 3, 2, 0),  # Elephant
    (2, 3, 4, 2, 1, 2, 1, 3, 3, 1, 2, 0, 3, 1),  # Sheep
    (3, 3, 2, 4, 2, 1, 1, 1, 1, 2, 2, 2, 0, 2),  # Serpent
    (2, 2, 1, 2, 4, 2, 1, 2, 2, 1, 0, 2, 1, 1),  # Dog
    (2, 2, 2, 1, 2, 4, 0, 2, 2, 1, 3, 3, 2, 1),  # Cat
    (2, 2, 1, 1, 1, 0, 4, 2, 2, 2, 2, 2, 1, 2),  # Rat
    (1, 2, 3, 1, 2, 2, 2, 4, 3, 0, 3, 2, 2, 1),  # Cow
    (0, 3, 3, 1, 2, 2, 2, 3, 4, 1, 2, 2, 2, 1),  # Buffalo
    (1, 1, 1, 2, 1, 1, 2, 0, 1, 4, 1, 1, 2, 1),  # Tiger
    (3, 2, 2, 2, 0, 3, 2, 3, 2, 1, 4, 2, 2, 1),  # Deer
    (3, 3, 0, 2, 2, 3, 2, 2, 2, 1, 2, 4, 3, 2),  # Monkey
    (2, 2, 3, 0, 1, 2, 1, 2, 2, 2, 2, 3, 4, 2),  # Mongoose
    (1, 0, 1, 2, 1, 1, 2, 1, 1, 1, 1, 2, 2, 4),  # Lion
)

# ---------------------------------------------------------- 5. Graha Maitri (5)
SUN, MOON, MARS, MERCURY, JUPITER, VENUS, SATURN = range(7)
PLANET_NAMES = ("Sun", "Moon", "Mars", "Mercury", "Jupiter", "Venus", "Saturn")
RASHI_LORD = (MARS, VENUS, MERCURY, MOON, SUN, MERCURY, VENUS, MARS, JUPITER, SATURN, SATURN, JUPITER)
# Naisargika (natural) friendships, Parashara.
F, N, E = "F", "N", "E"
FRIENDSHIP = {
    SUN:     {MOON: F, MARS: F, MERCURY: N, JUPITER: F, VENUS: E, SATURN: E},
    MOON:    {SUN: F, MARS: N, MERCURY: F, JUPITER: N, VENUS: N, SATURN: N},
    MARS:    {SUN: F, MOON: F, MERCURY: E, JUPITER: F, VENUS: N, SATURN: N},
    MERCURY: {SUN: F, MOON: E, MARS: N, JUPITER: N, VENUS: F, SATURN: N},
    JUPITER: {SUN: F, MOON: F, MARS: F, MERCURY: E, VENUS: E, SATURN: N},
    VENUS:   {SUN: E, MOON: E, MARS: N, MERCURY: F, JUPITER: N, SATURN: F},
    SATURN:  {SUN: E, MOON: E, MARS: E, MERCURY: F, JUPITER: N, VENUS: F},
}
MAITRI_POINTS = {
    frozenset([F]): 5.0, frozenset([F, N]): 4.0, frozenset([N]): 3.0,
    frozenset([F, E]): 1.0, frozenset([N, E]): 0.5, frozenset([E]): 0.0,
}

# ------------------------------------------------------------------ 6. Gana (6)
DEVA, MANUSHYA, RAKSHASA = range(3)
GANA_NAMES = ("Deva", "Manushya", "Rakshasa")
GANA_BY_NAKSHATRA = (
    DEVA, MANUSHYA, RAKSHASA, MANUSHYA, DEVA, MANUSHYA, DEVA, DEVA, RAKSHASA,
    RAKSHASA, MANUSHYA, MANUSHYA, DEVA, RAKSHASA, DEVA, RAKSHASA, DEVA,
    RAKSHASA, RAKSHASA, MANUSHYA, MANUSHYA, DEVA, RAKSHASA, RAKSHASA,
    MANUSHYA, MANUSHYA, DEVA,
)
# Rows = bride, columns = groom. Source: OnlineJyotish / Astroyogi / FindYourFate (all agree).
GANA_TABLE = (
    (6, 6, 0),
    (5, 6, 0),
    (1, 0, 6),
)

# --------------------------------------------------------------- 7. Bhakoot (7)
# Count bride's rashi -> groom's rashi (inclusive). 2/12, 5/9, 6/8 -> 0, else 7.
BHAKOOT_BAD = (2, 12, 5, 9, 6, 8)

# ------------------------------------------------------------------ 8. Nadi (8)
ADI, MADHYA, ANTYA = range(3)
NADI_NAMES = ("Adi", "Madhya", "Antya")
NADI_BY_NAKSHATRA = tuple([ADI, MADHYA, ANTYA, ANTYA, MADHYA, ADI] * 4 + [ADI, MADHYA, ANTYA])
