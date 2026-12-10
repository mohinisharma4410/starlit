/// Choices offered during profile building. Stored by [ChoiceOption.id], so
/// labels can be reworded (or translated) without migrating data.
class ChoiceOption {
  const ChoiceOption(this.id, this.label, [this.emoji]);
  final String id;
  final String label;
  final String? emoji;

  String get display => emoji == null ? label : '$emoji  $label';
}

String labelFor(List<ChoiceOption> options, String? id) =>
    options.where((o) => o.id == id).map((o) => o.label).firstOrNull ?? '';

abstract final class ProfileOptions {
  static const genders = [
    ChoiceOption('man', 'Man'),
    ChoiceOption('woman', 'Woman'),
    ChoiceOption('nonbinary', 'Non-binary'),
  ];

  static const interestedIn = [
    ChoiceOption('men', 'Men'),
    ChoiceOption('women', 'Women'),
    ChoiceOption('everyone', 'Everyone'),
  ];

  static const diets = [
    ChoiceOption('veg', 'Vegetarian', '🥦'),
    ChoiceOption('egg', 'Eggetarian', '🥚'),
    ChoiceOption('nonveg', 'Non-vegetarian', '🍗'),
    ChoiceOption('vegan', 'Vegan', '🌱'),
    ChoiceOption('jain', 'Jain', '🙏'),
  ];

  static const cuisines = [
    ChoiceOption('north_indian', 'North Indian', '🍛'),
    ChoiceOption('south_indian', 'South Indian', '🥥'),
    ChoiceOption('street_food', 'Street food', '🌯'),
    ChoiceOption('mughlai', 'Mughlai', '🍢'),
    ChoiceOption('chinese', 'Chinese', '🥡'),
    ChoiceOption('italian', 'Italian', '🍝'),
    ChoiceOption('continental', 'Continental', '🥗'),
    ChoiceOption('japanese', 'Japanese', '🍣'),
    ChoiceOption('thai', 'Thai', '🍜'),
    ChoiceOption('mexican', 'Mexican', '🌮'),
    ChoiceOption('cafe_bakery', 'Cafe & bakery', '🥐'),
    ChoiceOption('healthy', 'Healthy bowls', '🥑'),
  ];

  static const drinks = [
    ChoiceOption('coffee', 'Coffee', '☕'),
    ChoiceOption('chai', 'Chai', '🫖'),
    ChoiceOption('both', 'Both, obviously', '🤝'),
  ];

  static const sweetTooth = [
    ChoiceOption('low', 'Not really'),
    ChoiceOption('some', 'A little'),
    ChoiceOption('high', 'Big time', '🍰'),
  ];

  static const allergies = [
    ChoiceOption('nuts', 'Nuts'),
    ChoiceOption('dairy', 'Dairy'),
    ChoiceOption('gluten', 'Gluten'),
    ChoiceOption('seafood', 'Seafood'),
    ChoiceOption('soy', 'Soy'),
    ChoiceOption('egg', 'Egg'),
  ];

  static const budgets = [
    ChoiceOption('lt1000', 'Under ₹1,000'),
    ChoiceOption('1000_2500', '₹1,000 – 2,500'),
    ChoiceOption('2500_5000', '₹2,500 – 5,000'),
    ChoiceOption('gt5000', '₹5,000+'),
  ];

  static const vibes = [
    ChoiceOption('cosy', 'Cosy cafe', '🕯️'),
    ChoiceOption('rooftop', 'Rooftop', '🌇'),
    ChoiceOption('live_music', 'Live music', '🎶'),
    ChoiceOption('quiet', 'Quiet & calm', '🍃'),
    ChoiceOption('outdoorsy', 'Outdoorsy', '🌳'),
    ChoiceOption('fine_dining', 'Fine dining', '🍷'),
    ChoiceOption('games', 'Fun & games', '🎳'),
  ];

  static const times = [
    ChoiceOption('brunch', 'Brunch'),
    ChoiceOption('afternoon', 'Afternoon'),
    ChoiceOption('evening', 'Evening'),
    ChoiceOption('late', 'Late night'),
  ];

  static const flowers = [
    ChoiceOption('roses', 'Roses', '🌹'),
    ChoiceOption('lilies', 'Lilies', '🪷'),
    ChoiceOption('sunflowers', 'Sunflowers', '🌻'),
    ChoiceOption('tulips', 'Tulips', '🌷'),
    ChoiceOption('orchids', 'Orchids', '🌸'),
    ChoiceOption('gerberas', 'Gerberas', '🌼'),
    ChoiceOption('mixed', 'Mixed bouquet', '💐'),
    ChoiceOption('none', 'Not a flowers person'),
  ];

  static const chocolates = [
    ChoiceOption('dark', 'Dark', '🍫'),
    ChoiceOption('milk', 'Milk'),
    ChoiceOption('white', 'White'),
    ChoiceOption('hazelnut', 'Hazelnut'),
    ChoiceOption('caramel', 'Caramel'),
    ChoiceOption('fruit_nut', 'Fruit & nut'),
    ChoiceOption('truffles', 'Truffles'),
    ChoiceOption('none', 'Not into chocolate'),
  ];

  static const hobbies = [
    ChoiceOption('reading', 'Reading', '📚'),
    ChoiceOption('music', 'Music', '🎧'),
    ChoiceOption('travel', 'Travel', '✈️'),
    ChoiceOption('fitness', 'Fitness', '💪'),
    ChoiceOption('movies', 'Movies', '🎬'),
    ChoiceOption('cooking', 'Cooking', '🍳'),
    ChoiceOption('art', 'Art', '🎨'),
    ChoiceOption('gaming', 'Gaming', '🎮'),
    ChoiceOption('photography', 'Photography', '📷'),
    ChoiceOption('dancing', 'Dancing', '💃'),
    ChoiceOption('trekking', 'Trekking', '🥾'),
    ChoiceOption('cricket', 'Cricket', '🏏'),
  ];
}
