import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_info.dart';
import '../application/beta_providers.dart';
import '../domain/beta_models.dart';

/// "Send feedback": what broke, an idea, or something they love. Goes to the
/// admin panel's Beta page with the app build and the screen it came from.
Future<void> showFeedbackSheet(BuildContext context, {String screen = ''}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FeedbackSheet(screen: screen),
    );

class _FeedbackSheet extends ConsumerStatefulWidget {
  const _FeedbackSheet({required this.screen});
  final String screen;

  @override
  ConsumerState<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends ConsumerState<_FeedbackSheet> {
  var _kind = FeedbackKind.bug;
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(betaRepositoryProvider).sendFeedback(_kind, _text.text, screen: widget.screen);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thank you! We read every message. ✨')));
      Navigator.pop(context);
    } on BetaFailure catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tell us anything', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text("You're one of our first members. What you say shapes Starlit.", style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final k in FeedbackKind.values)
                  ChoiceChip(
                    key: Key('feedback-kind-${k.code}'),
                    label: Text('${k.emoji} ${k.label}'),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('feedback-text'),
              controller: _text,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: maxFeedbackLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: _kind == FeedbackKind.bug ? 'What happened, and what did you expect?' : 'Tell us…',
                errorText: _error,
              ),
            ),
            Text('Sent with: version $appVersion ($appBuild), $platformName', style: theme.textTheme.bodySmall),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('send-feedback'),
                onPressed: _busy ? null : _send,
                child: Text(_busy ? 'Sending…' : 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
