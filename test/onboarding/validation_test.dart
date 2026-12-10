import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/onboarding/domain/onboarding_steps.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';

void main() {
  final now = DateTime(2026, 12, 3);
  const place = Place(name: 'Jaipur', region: 'Rajasthan', countryCode: 'IN', lat: 26.9, lon: 75.8, tz: 'Asia/Kolkata');
  const empty = UserProfile(uid: 'u');
  const noBirth = BirthDetails();

  String? check(OnboardingStep s, UserProfile p, [BirthDetails b = noBirth, int minPhotos = 2]) =>
      validateStep(s, p, b, minPhotos: minPhotos, now: now);

  group('ageOn', () {
    test('counts whole years, birthday not yet reached', () {
      expect(ageOn(DateTime(2008, 12, 4), now), 17);
      expect(ageOn(DateTime(2008, 12, 3), now), 18);
      expect(ageOn(DateTime(2000, 2, 29), DateTime(2026, 2, 28)), 25);
    });
  });

  group('basics', () {
    test('needs name, gender, who to meet and photos', () {
      expect(check(OnboardingStep.basics, empty), contains('name'));
      final named = empty.copyWith(name: 'Asha');
      expect(check(OnboardingStep.basics, named), contains('identify'));
      final gendered = named.copyWith(gender: 'woman');
      expect(check(OnboardingStep.basics, gendered), contains('meet'));
      final wants = gendered.copyWith(interestedIn: ['men']);
      expect(check(OnboardingStep.basics, wants), contains('2 photos'));
      expect(check(OnboardingStep.basics, wants, noBirth, 0), isNull);
      expect(check(OnboardingStep.basics, wants.copyWith(photos: ['a', 'b'])), isNull);
    });
  });

  group('birth', () {
    test('requires 18+, a time or "don\'t know", and a place', () {
      expect(check(OnboardingStep.birth, empty), contains('date of birth'));
      final minor = BirthDetails(date: DateTime(2010, 1, 1));
      expect(check(OnboardingStep.birth, empty, minor), contains('18'));
      final adult = BirthDetails(date: DateTime(1998, 5, 20));
      expect(check(OnboardingStep.birth, empty, adult), contains('birth time'));
      final unknownTime = adult.copyWith(timeUnknown: true);
      expect(check(OnboardingStep.birth, empty, unknownTime), contains('born'));
      expect(check(OnboardingStep.birth, empty, unknownTime.copyWith(place: place)), isNull);
      final withTime = adult.copyWith(hour: 6, minute: 45, place: place);
      expect(check(OnboardingStep.birth, empty, withTime), isNull);
    });

    test('ticking "don\'t know" clears a previously chosen time', () {
      final b = BirthDetails(date: DateTime(1998, 5, 20), hour: 6, minute: 45);
      final cleared = b.copyWith(timeUnknown: true, clearTime: true);
      expect(cleared.hasTime, isFalse);
      expect(cleared.copyWith(place: place).toKundliRequest()['hour'], isNull);
    });
  });

  group('preferences', () {
    test('food, date style, little things and location', () {
      expect(check(OnboardingStep.food, empty), contains('diet'));
      expect(
        check(OnboardingStep.food, empty.copyWith(food: const FoodPrefs(diet: 'veg', cuisines: ['italian'], drink: 'chai'))),
        isNull,
      );
      expect(check(OnboardingStep.dateStyle, empty), contains('budget'));
      expect(check(OnboardingStep.dateStyle, empty.copyWith(date: const DatePrefs(budget: 'lt1000', vibes: ['cosy']))),
          isNull);
      expect(check(OnboardingStep.littleThings, empty), contains('flower'));
      expect(
        check(
          OnboardingStep.littleThings,
          empty.copyWith(littleThings: const LittleThings(flowers: ['none'], chocolates: ['dark'], hobbies: ['music'])),
        ),
        isNull,
      );
      expect(check(OnboardingStep.location, empty), contains('city'));
      expect(check(OnboardingStep.location, empty.copyWith(city: place)), isNull);
    });
  });

  test('profile map round-trips and never writes kundliReady', () {
    final p = empty.copyWith(
      name: 'Asha',
      gender: 'woman',
      interestedIn: ['men'],
      age: 27,
      city: place,
      food: const FoodPrefs(diet: 'veg', cuisines: ['italian']),
      onboardingComplete: true,
    );
    final map = p.toMap();
    expect(map.containsKey('kundliReady'), isFalse);
    final back = UserProfile.fromMap('u', map);
    expect(back.name, 'Asha');
    expect(back.city, place);
    expect(back.food.cuisines, ['italian']);
    expect(back.onboardingComplete, isTrue);
  });
}
