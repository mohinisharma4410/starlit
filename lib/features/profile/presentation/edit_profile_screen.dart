import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/photo_grid.dart';
import '../../onboarding/domain/onboarding_steps.dart';
import '../../onboarding/presentation/steps/basics_step.dart';
import '../../onboarding/presentation/steps/birth_step.dart';
import '../../onboarding/presentation/steps/preference_steps.dart';
import '../application/profile_providers.dart';
import '../domain/profile_repository.dart';
import '../domain/user_profile.dart';

/// List of sections; each opens the same form used during onboarding.
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  static const _sections = {
    OnboardingStep.basics: ('Name, photos & bio', Icons.person_outline_rounded),
    OnboardingStep.birth: ('Birth details', Icons.auto_awesome_outlined),
    OnboardingStep.food: ('Food & taste', Icons.restaurant_outlined),
    OnboardingStep.dateStyle: ('Date style', Icons.local_cafe_outlined),
    OnboardingStep.littleThings: ('Flowers, chocolates & hobbies', Icons.local_florist_outlined),
    OnboardingStep.location: ('City & who I see', Icons.place_outlined),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(
        children: [
          for (final entry in _sections.entries)
            ListTile(
              leading: Icon(entry.value.$2),
              title: Text(entry.value.$1),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditSectionScreen(section: entry.key, title: entry.value.$1),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class EditSectionScreen extends ConsumerStatefulWidget {
  const EditSectionScreen({super.key, required this.section, required this.title});
  final OnboardingStep section;
  final String title;

  @override
  ConsumerState<EditSectionScreen> createState() => _EditSectionScreenState();
}

class _EditSectionScreenState extends ConsumerState<EditSectionScreen> {
  UserProfile? _profile;
  BirthDetails? _birth;
  BirthDetails? _originalBirth;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    final birth = await ref.read(profileRepositoryProvider).getBirth(profile.uid) ?? const BirthDetails();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _birth = birth;
      _originalBirth = birth;
    });
  }

  Future<void> _addPhoto() async {
    final photo = await pickPhoto();
    if (photo == null || _profile == null) return;
    setState(() => _busy = true);
    try {
      final url = await ref.read(profileServiceProvider).uploadPhoto(_profile!.uid, photo.bytes, photo.contentType);
      if (mounted) setState(() => _profile = _profile!.copyWith(photos: [..._profile!.photos, url]));
    } catch (_) {
      if (mounted) setState(() => _error = 'That photo did not upload. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final profile = _profile!;
    final birth = _birth!;
    final problem = validateStep(
      widget.section,
      profile,
      birth,
      minPhotos: ref.read(minPhotosProvider),
      now: DateTime.now(),
    );
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = ref.read(profileServiceProvider);
    try {
      var updated = profile;
      if (widget.section == OnboardingStep.birth && birth != _originalBirth) {
        // Birth details changed: recompute the kundli and the age.
        updated = await service.saveBirth(profile, birth, calculate: true);
      }
      await service.saveProfile(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved')));
      Navigator.of(context).pop();
    } on KundliFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _form() {
    final p = _profile!;
    void setProfile(UserProfile v) => setState(() {
          _profile = v;
          _error = null;
        });
    switch (widget.section) {
      case OnboardingStep.basics:
        return BasicsStep(
          profile: p,
          onChanged: setProfile,
          onAddPhoto: _addPhoto,
          onRemovePhoto: (url) {
            setProfile(p.copyWith(photos: p.photos.where((u) => u != url).toList()));
            ref.read(profileServiceProvider).deletePhoto(url);
          },
          imageFor: ref.read(photoStorageProvider).imageFor,
          minPhotos: ref.read(minPhotosProvider),
          photoBusy: _busy,
        );
      case OnboardingStep.birth:
        return BirthStep(
          birth: _birth!,
          onChanged: (b) => setState(() {
            _birth = b;
            _error = null;
          }),
        );
      case OnboardingStep.food:
        return FoodStep(food: p.food, onChanged: (v) => setProfile(p.copyWith(food: v)));
      case OnboardingStep.dateStyle:
        return DateStyleStep(prefs: p.date, onChanged: (v) => setProfile(p.copyWith(date: v)));
      case OnboardingStep.littleThings:
        return LittleThingsStep(things: p.littleThings, onChanged: (v) => setProfile(p.copyWith(littleThings: v)));
      case OnboardingStep.location:
        return LocationStep(profile: p, onChanged: setProfile);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          TextButton(
            key: const Key('save-section'),
            onPressed: _busy || _profile == null ? null : _save,
            child: const Text('Save'),
          ),
        ],
      ),
      body: _profile == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (widget.section == OnboardingStep.birth)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Changing these recalculates your match % with everyone.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                _form(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
    );
  }
}
