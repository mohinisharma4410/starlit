import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/onboarding/data/city_search.dart';
import '../../features/profile/domain/user_profile.dart';

/// Tappable field that opens a full-screen city search.
class CityPickerField extends StatelessWidget {
  const CityPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon = Icons.place_outlined,
  });

  final String label;
  final Place? value;
  final ValueChanged<Place> onChanged;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final picked = await Navigator.of(context).push<Place>(
          MaterialPageRoute(fullscreenDialog: true, builder: (_) => CitySearchScreen(title: label)),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
        isEmpty: value == null,
        child: value == null ? null : Text(value!.label, style: theme.textTheme.bodyLarge),
      ),
    );
  }
}

class CitySearchScreen extends ConsumerStatefulWidget {
  const CitySearchScreen({super.key, required this.title});
  final String title;

  @override
  ConsumerState<CitySearchScreen> createState() => _CitySearchScreenState();
}

class _CitySearchScreenState extends ConsumerState<CitySearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final cities = ref.watch(citiesProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search a city or town',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: cities.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Could not load places: $e')),
              data: (all) {
                final results = searchCities(all, _query);
                if (_query.trim().isEmpty) {
                  return _Hint(text: 'Start typing, e.g. "Jaipur" or "Kalka, Himachal"', theme: theme);
                }
                if (results.isEmpty) {
                  return _Hint(text: 'No places found. Try the nearest bigger town.', theme: theme);
                }
                return ListView.separated(
                  itemCount: results.length + 1,
                  separatorBuilder: (context, index) => const Divider(height: 1, indent: 56),
                  itemBuilder: (context, i) {
                    if (i == results.length) {
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(citiesAttribution, style: theme.textTheme.bodySmall),
                      );
                    }
                    final p = results[i];
                    return ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(p.name),
                      subtitle: Text(p.region),
                      onTap: () => Navigator.of(context).pop(p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text, required this.theme});
  final String text;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
}
