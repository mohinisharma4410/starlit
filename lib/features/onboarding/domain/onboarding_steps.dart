import '../../profile/domain/user_profile.dart';

enum OnboardingStep {
  basics("Let's start with you", "Your name, a few photos and who you'd like to meet."),
  birth('Your stars', "We use your birth details to find people your stars align with. They're never shown to anyone."),
  food('Food & taste', "So we can suggest places you'll both love."),
  dateStyle('Your kind of date', 'Budget, vibe and the time of day you like best.'),
  littleThings('The little things', 'Flowers and chocolates your date can surprise you with.'),
  location('Where are you?', "We'll show you people and places nearby.");

  const OnboardingStep(this.title, this.subtitle);
  final String title;
  final String subtitle;

  bool get isLast => index == OnboardingStep.values.length - 1;
}

const minimumAge = 18;

/// Returns a friendly message if [step] isn't complete, otherwise null.
/// Pure function so it can be unit-tested and reused by "edit profile".
String? validateStep(
  OnboardingStep step,
  UserProfile p,
  BirthDetails b, {
  required int minPhotos,
  required DateTime now,
}) {
  switch (step) {
    case OnboardingStep.basics:
      if (p.name.trim().length < 2) return 'Please add your first name.';
      if (p.gender == null) return 'Please choose how you identify.';
      if (p.interestedIn.isEmpty) return "Let us know who you'd like to meet.";
      if (p.photos.length < minPhotos) return 'Add at least $minPhotos photos.';
      if (p.bio.length > 300) return 'Your bio can be up to 300 characters.';
      return null;
    case OnboardingStep.birth:
      if (b.date == null) return 'Please add your date of birth.';
      if (ageOn(b.date!, now) < minimumAge) return 'Starlit is for people $minimumAge and over.';
      if (!b.timeUnknown && !b.hasTime) return "Add your birth time, or tick \"I don't know\".";
      if (b.place == null) return 'Please choose where you were born.';
      return null;
    case OnboardingStep.food:
      if (p.food.diet == null) return 'Please choose your diet.';
      if (p.food.cuisines.isEmpty) return 'Pick at least one cuisine you love.';
      if (p.food.drink == null) return 'Coffee or chai?';
      return null;
    case OnboardingStep.dateStyle:
      if (p.date.budget == null) return 'Please choose a budget.';
      if (p.date.vibes.isEmpty) return 'Pick at least one vibe.';
      return null;
    case OnboardingStep.littleThings:
      if (p.littleThings.flowers.isEmpty) return 'Pick a flower (or tell us it\'s not your thing).';
      if (p.littleThings.chocolates.isEmpty) return 'Pick a chocolate (or tell us it\'s not your thing).';
      if (p.littleThings.hobbies.isEmpty) return 'Pick at least one hobby.';
      return null;
    case OnboardingStep.location:
      if (p.city == null) return 'Please choose your city.';
      if (p.ageMin < minimumAge || p.ageMin > p.ageMax) return 'Please check the age range.';
      return null;
  }
}
