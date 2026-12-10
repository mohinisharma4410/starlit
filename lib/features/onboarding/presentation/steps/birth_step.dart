import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/widgets/choice_chips.dart';
import '../../../../shared/widgets/city_picker_field.dart';
import '../../../profile/domain/user_profile.dart';
import '../../domain/onboarding_steps.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String formatTime(int hour, int minute) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';
}

class BirthStep extends StatelessWidget {
  const BirthStep({
    super.key,
    required this.birth,
    required this.onChanged,
    this.consented = true,
    this.onConsent,
  });

  final BirthDetails birth;
  final ValueChanged<BirthDetails> onChanged;

  /// The consent box (onboarding only; edit profile passes no [onConsent]).
  final bool consented;
  final ValueChanged<bool>? onConsent;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final latest = DateTime(now.year - minimumAge, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: birth.date ?? DateTime(now.year - 25, 1, 1),
      firstDate: DateTime(1940),
      lastDate: latest,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: 'Date of birth',
    );
    if (picked != null) onChanged(birth.copyWith(date: DateTime(picked.year, picked.month, picked.day)));
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: birth.hour ?? 12, minute: birth.minute ?? 0),
      helpText: 'Time of birth',
    );
    if (picked != null) onChanged(birth.copyWith(hour: picked.hour, minute: picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PrivacyNote(scheme: scheme, theme: theme),
        const FieldLabel('Date of birth'),
        _PickerTile(
          icon: Icons.cake_outlined,
          text: birth.date == null ? 'Choose date' : formatDate(birth.date!),
          onTap: () => _pickDate(context),
        ),
        const FieldLabel('Time of birth', hint: 'From your birth certificate or family. Closer is better.'),
        _PickerTile(
          icon: Icons.schedule_outlined,
          text: birth.timeUnknown
              ? 'Not sure'
              : (birth.hasTime ? formatTime(birth.hour!, birth.minute!) : 'Choose time'),
          onTap: birth.timeUnknown ? null : () => _pickTime(context),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: birth.timeUnknown,
          title: const Text("I don't know my exact birth time"),
          subtitle: const Text("That's okay. We'll still find your matches."),
          onChanged: (v) => onChanged(birth.copyWith(timeUnknown: v ?? false, clearTime: v ?? false)),
        ),
        const FieldLabel('Place of birth'),
        CityPickerField(
          label: 'Town or city of birth',
          value: birth.place,
          onChanged: (p) => onChanged(birth.copyWith(place: p)),
        ),
        if (onConsent != null) ...[
          const SizedBox(height: 16),
          _ConsentBox(value: consented, onChanged: onConsent!),
        ],
      ],
    );
  }
}

/// DPDP Act consent: specific, informed, and recorded with the document versions.
class _ConsentBox extends StatelessWidget {
  const _ConsentBox({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = TextStyle(color: theme.colorScheme.primary, decoration: TextDecoration.underline);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(key: const Key('consent-box'), value: value, onChanged: (v) => onChanged(v ?? false)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text.rich(
              TextSpan(
                style: theme.textTheme.bodyMedium,
                children: [
                  const TextSpan(text: "I'm 18 or older and agree to the "),
                  TextSpan(
                    text: 'Terms',
                    style: link,
                    recognizer: TapGestureRecognizer()..onTap = () => context.push('/legal/terms'),
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy policy',
                    style: link,
                    recognizer: TapGestureRecognizer()..onTap = () => context.push('/legal/privacy'),
                  ),
                  const TextSpan(
                    text: '. I allow Starlit to store my birth details, encrypted, only to work out my matches. '
                        'I can delete them any time.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({required this.icon, required this.text, required this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          prefixIcon: Icon(icon),
          suffixIcon: const Icon(Icons.expand_more),
          enabled: onTap != null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote({required this.scheme, required this.theme});
  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, size: 20, color: scheme.onPrimaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Private. Only used to work out your match %. Other people never see your birth details.',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
