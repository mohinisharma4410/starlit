import '../../kundli/domain/moon_profile.dart';

/// Sample people for demo mode (no Firebase). Real feeds come from the
/// get_feed Cloud Function. Moon longitudes are sidereal degrees.
class DemoPerson {
  const DemoPerson({
    required this.id,
    required this.name,
    required this.age,
    required this.city,
    required this.gender,
    required this.bio,
    required this.moonLongitude,
    this.interestedIn = const ['everyone'],
    this.distanceKm = 5,
    this.cuisines = const [],
    this.vibes = const [],
    this.hobbies = const [],
    this.flowers = const [],
    this.chocolates = const [],
    this.likesYouBack = false,
    this.verified = false,
  });

  final String id;
  final String name;
  final int age;
  final String city;
  final String gender;
  final String bio;
  final double moonLongitude;
  final List<String> interestedIn;
  final int distanceKm;
  final List<String> cuisines;
  final List<String> vibes;
  final List<String> hobbies;
  final List<String> flowers;
  final List<String> chocolates;

  /// Demo only: liking this person produces an instant match.
  final bool likesYouBack;

  /// Shows the selfie-verified badge.
  final bool verified;

  MoonProfile get moon => MoonProfile.fromLongitude(moonLongitude);
}

/// Demo mode has no server to compute the user's kundli, so every demo user
/// is scored as if their Moon were here (Cancer, Ashlesha).
const demoMe = DemoPerson(
  id: 'me',
  name: 'Arjun',
  age: 27,
  city: 'Bengaluru',
  gender: 'man',
  bio: 'Filter coffee loyalist. Weekend trekker.',
  moonLongitude: 113.59,
);

const demoPeople = [
  // Women interested in men
  DemoPerson(
    id: 'p1', verified: true, name: 'Ananya', age: 26, city: 'Indiranagar', gender: 'woman', interestedIn: ['men'],
    bio: 'Bookstores, rooftop sunsets and very strong chai.', moonLongitude: 90.89, distanceKm: 4,
    cuisines: ['italian', 'cafe_bakery'], vibes: ['rooftop', 'cosy'], hobbies: ['reading', 'music'],
    flowers: ['roses', 'tulips'], chocolates: ['hazelnut', 'truffles'],
    likesYouBack: true,
  ),
  DemoPerson(
    id: 'p2', name: 'Meera', age: 25, city: 'Koramangala', gender: 'woman', interestedIn: ['men'],
    bio: 'Pottery on Sundays. Will judge your cafe choice.', moonLongitude: 108.46, distanceKm: 6,
    cuisines: ['south_indian', 'japanese'], vibes: ['quiet'], hobbies: ['art'],
  ),
  DemoPerson(
    id: 'p3', verified: true, name: 'Ishita', age: 28, city: 'HSR Layout', gender: 'woman', interestedIn: ['men'],
    bio: 'Product designer. Dark chocolate only, no exceptions.', moonLongitude: 4.74, distanceKm: 9,
    cuisines: ['italian', 'thai'], vibes: ['live_music'], hobbies: ['photography', 'travel'],
    flowers: ['orchids'], chocolates: ['dark'],
    likesYouBack: true,
  ),
  DemoPerson(
    id: 'p4', name: 'Kavya', age: 27, city: 'Jayanagar', gender: 'woman', interestedIn: ['men'],
    bio: 'Carnatic music, dosa trails and long walks.', moonLongitude: 167.09, distanceKm: 7,
    cuisines: ['south_indian'], vibes: ['outdoorsy'], hobbies: ['music', 'trekking'],
  ),
  DemoPerson(
    id: 'p5', name: 'Riya', age: 24, city: 'Whitefield', gender: 'woman', interestedIn: ['everyone'],
    bio: 'Board games and brunch. Looking for my player two.', moonLongitude: 213.36, distanceKm: 15,
    cuisines: ['continental'], vibes: ['games'], hobbies: ['gaming'],
  ),
  DemoPerson(
    id: 'p6', verified: true, name: 'Tanvi', age: 29, city: 'Malleshwaram', gender: 'woman', interestedIn: ['men'],
    bio: 'Plant mom. Sunflowers over roses, always.', moonLongitude: 256.97, distanceKm: 8,
    cuisines: ['healthy'], vibes: ['cosy'], hobbies: ['cooking'],
  ),
  DemoPerson(
    id: 'p7', name: 'Sana', age: 26, city: 'Frazer Town', gender: 'woman', interestedIn: ['men'],
    bio: 'Biryani critic and amateur photographer.', moonLongitude: 290.44, distanceKm: 5,
    cuisines: ['mughlai', 'street_food'], vibes: ['live_music'], hobbies: ['photography'],
  ),
  DemoPerson(
    id: 'p8', name: 'Neha', age: 28, city: 'BTM Layout', gender: 'woman', interestedIn: ['men'],
    bio: 'Runs half marathons for the post-race pancakes.', moonLongitude: 350.3, distanceKm: 10,
    cuisines: ['cafe_bakery'], vibes: ['outdoorsy'], hobbies: ['fitness'],
  ),
  // Men interested in women
  DemoPerson(
    id: 'm1', name: 'Rohan', age: 28, city: 'Indiranagar', gender: 'man', interestedIn: ['women'],
    bio: 'Weekend drummer. Weekday spreadsheet wizard.', moonLongitude: 27.3, distanceKm: 3,
    cuisines: ['north_indian', 'italian'], vibes: ['live_music'], hobbies: ['music'],
  ),
  DemoPerson(
    id: 'm2', verified: true, name: 'Kabir', age: 30, city: 'Koramangala', gender: 'man', interestedIn: ['women'],
    bio: 'Will plan the trek, will forget the snacks.', moonLongitude: 61.8, distanceKm: 6,
    cuisines: ['street_food'], vibes: ['outdoorsy'], hobbies: ['trekking'],
  ),
  DemoPerson(
    id: 'm3', name: 'Vivaan', age: 26, city: 'HSR Layout', gender: 'man', interestedIn: ['women'],
    bio: 'Bakes sourdough, talks about it too much.', moonLongitude: 142.2, distanceKm: 8,
    cuisines: ['cafe_bakery', 'continental'], vibes: ['cosy'], hobbies: ['cooking'],
  ),
  DemoPerson(
    id: 'm4', verified: true, name: 'Aditya', age: 29, city: 'Jayanagar', gender: 'man', interestedIn: ['women'],
    bio: 'Chess on Sundays, cricket on every other day.', moonLongitude: 178.5, distanceKm: 4,
    cuisines: ['south_indian'], vibes: ['quiet'], hobbies: ['cricket', 'reading'],
    flowers: ['none'], chocolates: ['caramel'],
    likesYouBack: true,
  ),
  DemoPerson(
    id: 'm5', verified: true, name: 'Karan', age: 27, city: 'Whitefield', gender: 'man', interestedIn: ['women'],
    bio: 'Rooftop playlists and terrible puns.', moonLongitude: 226.9, distanceKm: 12,
    cuisines: ['italian', 'japanese'], vibes: ['rooftop'], hobbies: ['music', 'travel'],
    flowers: ['sunflowers'], chocolates: ['dark'],
    likesYouBack: true,
  ),
  DemoPerson(
    id: 'm6', name: 'Ishaan', age: 31, city: 'Malleshwaram', gender: 'man', interestedIn: ['women'],
    bio: 'Architect. Strong opinions on staircases.', moonLongitude: 248.1, distanceKm: 7,
    cuisines: ['thai'], vibes: ['fine_dining'], hobbies: ['art'],
  ),
  DemoPerson(
    id: 'm7', name: 'Siddharth', age: 25, city: 'Frazer Town', gender: 'man', interestedIn: ['women'],
    bio: 'Amateur photographer, professional chai drinker.', moonLongitude: 301.7, distanceKm: 5,
    cuisines: ['mughlai'], vibes: ['live_music'], hobbies: ['photography'],
  ),
  DemoPerson(
    id: 'm8', name: 'Dev', age: 28, city: 'BTM Layout', gender: 'man', interestedIn: ['everyone'],
    bio: 'Marathon runner who mostly runs late.', moonLongitude: 333.4, distanceKm: 9,
    cuisines: ['healthy'], vibes: ['outdoorsy'], hobbies: ['fitness'],
  ),
];
