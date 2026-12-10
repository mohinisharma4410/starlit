// Ashtakoota reference tables.
//
// 1:1 mirror of functions/kundli_engine/tables.py. If you change one, change
// both and re-run `python tools/kundli_spike/generate_fixtures.py`; the Dart
// tests compare every value against the Python reference.
//
// Indexing: rashi 0..11 (0 = Mesha), nakshatra 0..26 (0 = Ashwini).

const rashiNamesEnglish = [
  'Aries', 'Taurus', 'Gemini', 'Cancer', 'Leo', 'Virgo',
  'Libra', 'Scorpio', 'Sagittarius', 'Capricorn', 'Aquarius', 'Pisces',
];

const nakshatraNames = [
  'Ashwini', 'Bharani', 'Krittika', 'Rohini', 'Mrigashira', 'Ardra',
  'Punarvasu', 'Pushya', 'Ashlesha', 'Magha', 'Purva Phalguni',
  'Uttara Phalguni', 'Hasta', 'Chitra', 'Swati', 'Vishakha', 'Anuradha',
  'Jyeshtha', 'Mula', 'Purva Ashadha', 'Uttara Ashadha', 'Shravana',
  'Dhanishta', 'Shatabhisha', 'Purva Bhadrapada', 'Uttara Bhadrapada',
  'Revati',
];

// ------------------------------------------------------------- 1. Varna (1)
/// 4 Brahmin (water), 3 Kshatriya (fire), 2 Vaishya (earth), 1 Shudra (air).
const varnaRankByRashi = [3, 2, 1, 4, 3, 2, 1, 4, 3, 2, 1, 4];

// ------------------------------------------------------------ 2. Vashya (2)
const chatushpada = 0, nara = 1, jalachara = 2, vanachara = 3, keeta = 4;

/// -1 = split at 15 degrees (Dhanu, Makara), see [vashyaGroup].
const vashyaByRashi = [
  chatushpada, chatushpada, nara, jalachara, vanachara, nara,
  nara, keeta, -1, -1, nara, jalachara,
];

/// Rows = bride, columns = groom.
const vashyaTable = [
  [2.0, 1.0, 1.0, 0.0, 1.0],
  [1.0, 2.0, 0.5, 0.0, 1.0],
  [1.0, 0.5, 2.0, 1.0, 1.0],
  [0.0, 0.0, 1.0, 2.0, 0.0],
  [1.0, 0.0, 1.0, 0.0, 2.0],
];

int vashyaGroup(int rashi, double degreeInSign) {
  if (rashi == 8) return degreeInSign < 15.0 ? nara : chatushpada; // Dhanu
  if (rashi == 9) return degreeInSign < 15.0 ? chatushpada : jalachara; // Makara
  return vashyaByRashi[rashi];
}

// -------------------------------------------------------------- 3. Tara (3)
/// Remainders (inclusive count mod 9) that are inauspicious: Vipat, Pratyari, Vadha.
const taraBadRemainders = {3, 5, 7};

// -------------------------------------------------------------- 4. Yoni (4)
const yoniNames = [
  'Horse', 'Elephant', 'Sheep', 'Serpent', 'Dog', 'Cat', 'Rat', 'Cow',
  'Buffalo', 'Tiger', 'Deer', 'Monkey', 'Mongoose', 'Lion',
];

const yoniByNakshatra = [
  0, 1, 2, 3, 3, 4, 5, 2, 5, 6, 6, 7, 8, 9, 8, 9, 10, 10, 4, 11, 12, 11, 13, 0,
  13, 7, 1,
];

/// Symmetric. 4 same, 3 friendly, 2 neutral, 1 unfriendly, 0 sworn enemies.
const yoniTable = [
  [4, 2, 2, 3, 2, 2, 2, 1, 0, 1, 3, 3, 2, 1], // Horse
  [2, 4, 3, 3, 2, 2, 2, 2, 3, 1, 2, 3, 2, 0], // Elephant
  [2, 3, 4, 2, 1, 2, 1, 3, 3, 1, 2, 0, 3, 1], // Sheep
  [3, 3, 2, 4, 2, 1, 1, 1, 1, 2, 2, 2, 0, 2], // Serpent
  [2, 2, 1, 2, 4, 2, 1, 2, 2, 1, 0, 2, 1, 1], // Dog
  [2, 2, 2, 1, 2, 4, 0, 2, 2, 1, 3, 3, 2, 1], // Cat
  [2, 2, 1, 1, 1, 0, 4, 2, 2, 2, 2, 2, 1, 2], // Rat
  [1, 2, 3, 1, 2, 2, 2, 4, 3, 0, 3, 2, 2, 1], // Cow
  [0, 3, 3, 1, 2, 2, 2, 3, 4, 1, 2, 2, 2, 1], // Buffalo
  [1, 1, 1, 2, 1, 1, 2, 0, 1, 4, 1, 1, 2, 1], // Tiger
  [3, 2, 2, 2, 0, 3, 2, 3, 2, 1, 4, 2, 2, 1], // Deer
  [3, 3, 0, 2, 2, 3, 2, 2, 2, 1, 2, 4, 3, 2], // Monkey
  [2, 2, 3, 0, 1, 2, 1, 2, 2, 2, 2, 3, 4, 2], // Mongoose
  [1, 0, 1, 2, 1, 1, 2, 1, 1, 1, 1, 2, 2, 4], // Lion
];

// ------------------------------------------------------ 5. Graha Maitri (5)
// Planets: 0 Sun, 1 Moon, 2 Mars, 3 Mercury, 4 Jupiter, 5 Venus, 6 Saturn.
const rashiLord = [2, 5, 3, 1, 0, 3, 5, 2, 4, 6, 6, 4];

/// Natural friendships (Parashara). F friend, N neutral, E enemy, '-' self.
const friendship = [
  ['-', 'F', 'F', 'N', 'F', 'E', 'E'], // Sun
  ['F', '-', 'N', 'F', 'N', 'N', 'N'], // Moon
  ['F', 'F', '-', 'E', 'F', 'N', 'N'], // Mars
  ['F', 'E', 'N', '-', 'N', 'F', 'N'], // Mercury
  ['F', 'F', 'F', 'E', '-', 'E', 'N'], // Jupiter
  ['E', 'E', 'N', 'F', 'N', '-', 'F'], // Venus
  ['E', 'E', 'E', 'F', 'N', 'F', '-'], // Saturn
];

// -------------------------------------------------------------- 6. Gana (6)
const deva = 0, manushya = 1, rakshasa = 2;

const ganaByNakshatra = [
  deva, manushya, rakshasa, manushya, deva, manushya, deva, deva, rakshasa,
  rakshasa, manushya, manushya, deva, rakshasa, deva, rakshasa, deva,
  rakshasa, rakshasa, manushya, manushya, deva, rakshasa, rakshasa,
  manushya, manushya, deva,
];

/// Rows = bride, columns = groom.
const ganaTable = [
  [6, 6, 0],
  [5, 6, 0],
  [1, 0, 6],
];

// ----------------------------------------------------------- 7. Bhakoot (7)
/// Count bride's rashi -> groom's rashi (inclusive). 2/12, 5/9, 6/8 -> 0.
const bhakootBadCounts = {2, 12, 5, 9, 6, 8};

// -------------------------------------------------------------- 8. Nadi (8)
/// 0 Adi, 1 Madhya, 2 Antya.
const nadiByNakshatra = [
  0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0, 0,
  1, 2,
];
