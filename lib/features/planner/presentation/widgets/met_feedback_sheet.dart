import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/date_plan.dart';

/// Optional private feedback after "We met". Returns null if dismissed,
/// an empty [MetFeedback] for "Skip".
Future<MetFeedback?> showMetFeedbackSheet(BuildContext context, {required String venueName, required String otherName}) {
  return showModalBottomSheet<MetFeedback>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _MetFeedbackSheet(venueName: venueName, otherName: otherName),
  );
}

class _MetFeedbackSheet extends StatefulWidget {
  const _MetFeedbackSheet({required this.venueName, required this.otherName});
  final String venueName;
  final String otherName;

  @override
  State<_MetFeedbackSheet> createState() => _MetFeedbackSheetState();
}

class _MetFeedbackSheetState extends State<_MetFeedbackSheet> {
  int? _rating;
  bool? _again;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('So glad you met 💕', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'How was ${widget.venueName}? Only Starlit sees this. ${widget.otherName} never will. '
            'It helps us suggest better places.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  key: Key('star-$i'),
                  tooltip: '$i star${i == 1 ? '' : 's'}',
                  onPressed: () => setState(() => _rating = i),
                  icon: Icon(
                    (_rating ?? 0) >= i ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: AppColors.sageDeep,
                    size: 32,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Would you go there again?', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                key: const Key('again-yes'),
                label: const Text('Yes'),
                selected: _again == true,
                onSelected: (on) => setState(() => _again = on ? true : null),
              ),
              ChoiceChip(
                key: const Key('again-no'),
                label: const Text('Not really'),
                selected: _again == false,
                onSelected: (on) => setState(() => _again = on ? false : null),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('feedback-note'),
            controller: _note,
            maxLength: 300,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(hintText: 'Anything else? (optional)'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                key: const Key('feedback-skip'),
                onPressed: () => Navigator.of(context).pop(const MetFeedback()),
                child: const Text('Skip'),
              ),
              const Spacer(),
              FilledButton(
                key: const Key('feedback-send'),
                onPressed: () => Navigator.of(context).pop(
                  MetFeedback(venueRating: _rating, wouldGoAgain: _again, note: _note.text),
                ),
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
