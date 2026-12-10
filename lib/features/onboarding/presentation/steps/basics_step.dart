import 'package:flutter/material.dart';

import '../../../../shared/widgets/choice_chips.dart';
import '../../../../shared/widgets/photo_grid.dart';
import '../../../profile/domain/profile_options.dart';
import '../../../profile/domain/user_profile.dart';

class BasicsStep extends StatefulWidget {
  const BasicsStep({
    super.key,
    required this.profile,
    required this.onChanged,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    required this.imageFor,
    required this.minPhotos,
    this.photoBusy = false,
  });

  final UserProfile profile;
  final ValueChanged<UserProfile> onChanged;
  final VoidCallback onAddPhoto;
  final ValueChanged<String> onRemovePhoto;
  final ImageProvider Function(String url) imageFor;
  final int minPhotos;
  final bool photoBusy;

  @override
  State<BasicsStep> createState() => _BasicsStepState();
}

class _BasicsStepState extends State<BasicsStep> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _bio = TextEditingController(text: widget.profile.bio);

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('name-field'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          maxLength: 30,
          decoration: const InputDecoration(labelText: 'First name', border: OutlineInputBorder()),
          onChanged: (v) => widget.onChanged(p.copyWith(name: v)),
        ),
        const FieldLabel('I am a'),
        SingleChoiceChips(
          options: ProfileOptions.genders,
          selected: p.gender,
          onSelected: (v) => widget.onChanged(p.copyWith(gender: v)),
        ),
        const FieldLabel('I want to meet'),
        SingleChoiceChips(
          options: ProfileOptions.interestedIn,
          selected: p.interestedIn.isEmpty ? null : p.interestedIn.first,
          onSelected: (v) => widget.onChanged(p.copyWith(interestedIn: [v])),
        ),
        FieldLabel(
          'Photos',
          hint: widget.minPhotos > 0
              ? 'Add at least ${widget.minPhotos}. The first one is your main photo.'
              : 'Optional in demo mode. The first one is your main photo.',
        ),
        PhotoGrid(
          photos: p.photos,
          imageFor: widget.imageFor,
          onAdd: widget.onAddPhoto,
          onRemove: widget.onRemovePhoto,
          busy: widget.photoBusy,
        ),
        const FieldLabel('A little about you', hint: 'Optional'),
        TextField(
          controller: _bio,
          maxLines: 3,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Filter coffee loyalist. Weekend trekker. Will judge your playlist.',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => widget.onChanged(p.copyWith(bio: v)),
        ),
      ],
    );
  }
}
