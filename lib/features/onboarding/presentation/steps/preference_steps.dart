import 'package:flutter/material.dart';

import '../../../../shared/widgets/choice_chips.dart';
import '../../../../shared/widgets/city_picker_field.dart';
import '../../../profile/domain/profile_options.dart';
import '../../../profile/domain/user_profile.dart';

class FoodStep extends StatelessWidget {
  const FoodStep({super.key, required this.food, required this.onChanged});
  final FoodPrefs food;
  final ValueChanged<FoodPrefs> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('I eat'),
        SingleChoiceChips(
          options: ProfileOptions.diets,
          selected: food.diet,
          onSelected: (v) => onChanged(food.copyWith(diet: v)),
        ),
        const FieldLabel('Cuisines I love', hint: 'Pick as many as you like'),
        MultiChoiceChips(
          options: ProfileOptions.cuisines,
          selected: food.cuisines,
          onChanged: (v) => onChanged(food.copyWith(cuisines: v)),
        ),
        const FieldLabel('Coffee or chai?'),
        SingleChoiceChips(
          options: ProfileOptions.drinks,
          selected: food.drink,
          onSelected: (v) => onChanged(food.copyWith(drink: v)),
        ),
        const FieldLabel('Sweet tooth?', hint: 'Optional'),
        SingleChoiceChips(
          options: ProfileOptions.sweetTooth,
          selected: food.sweetTooth,
          onSelected: (v) => onChanged(food.copyWith(sweetTooth: v)),
        ),
        const FieldLabel('Allergies', hint: "Optional. We'll never suggest places that can't cater for them."),
        MultiChoiceChips(
          options: ProfileOptions.allergies,
          selected: food.allergies,
          onChanged: (v) => onChanged(food.copyWith(allergies: v)),
        ),
      ],
    );
  }
}

class DateStyleStep extends StatelessWidget {
  const DateStyleStep({super.key, required this.prefs, required this.onChanged});
  final DatePrefs prefs;
  final ValueChanged<DatePrefs> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Budget per date'),
        SingleChoiceChips(
          options: ProfileOptions.budgets,
          selected: prefs.budget,
          onSelected: (v) => onChanged(prefs.copyWith(budget: v)),
        ),
        const FieldLabel('My vibe', hint: 'Pick as many as you like'),
        MultiChoiceChips(
          options: ProfileOptions.vibes,
          selected: prefs.vibes,
          onChanged: (v) => onChanged(prefs.copyWith(vibes: v)),
        ),
        const FieldLabel('Best time for a date', hint: 'Optional'),
        MultiChoiceChips(
          options: ProfileOptions.times,
          selected: prefs.times,
          onChanged: (v) => onChanged(prefs.copyWith(times: v)),
        ),
      ],
    );
  }
}

class LittleThingsStep extends StatelessWidget {
  const LittleThingsStep({super.key, required this.things, required this.onChanged});
  final LittleThings things;
  final ValueChanged<LittleThings> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('Flowers that make me smile'),
        MultiChoiceChips(
          options: ProfileOptions.flowers,
          selected: things.flowers,
          onChanged: (v) => onChanged(things.copyWith(flowers: v)),
        ),
        const FieldLabel('My kind of chocolate'),
        MultiChoiceChips(
          options: ProfileOptions.chocolates,
          selected: things.chocolates,
          onChanged: (v) => onChanged(things.copyWith(chocolates: v)),
        ),
        const FieldLabel('Things I love doing', hint: 'Up to 6'),
        MultiChoiceChips(
          options: ProfileOptions.hobbies,
          selected: things.hobbies,
          max: 6,
          onChanged: (v) => onChanged(things.copyWith(hobbies: v)),
        ),
      ],
    );
  }
}

class LocationStep extends StatelessWidget {
  const LocationStep({super.key, required this.profile, required this.onChanged});
  final UserProfile profile;
  final ValueChanged<UserProfile> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FieldLabel('I live in'),
        CityPickerField(
          label: 'Current city',
          icon: Icons.home_outlined,
          value: p.city,
          onChanged: (c) => onChanged(p.copyWith(city: c)),
        ),
        FieldLabel('Show me people within ${p.maxDistanceKm} km'),
        Slider(
          value: p.maxDistanceKm.toDouble(),
          min: 5,
          max: 100,
          divisions: 19,
          label: '${p.maxDistanceKm} km',
          onChanged: (v) => onChanged(p.copyWith(maxDistanceKm: v.round())),
        ),
        FieldLabel('Aged ${p.ageMin} to ${p.ageMax}'),
        RangeSlider(
          values: RangeValues(p.ageMin.toDouble(), p.ageMax.toDouble()),
          min: 18,
          max: 60,
          divisions: 42,
          labels: RangeLabels('${p.ageMin}', '${p.ageMax}'),
          onChanged: (v) => onChanged(p.copyWith(ageMin: v.start.round(), ageMax: v.end.round())),
        ),
        const SizedBox(height: 8),
        Text(
          'You can change these any time from your profile.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
