import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../application/safety_providers.dart';
import '../domain/safety_models.dart';

/// What the person chose in the safety menu.
enum SafetyAction { report, block }

/// "Report or block" menu used on the feed card, in chat and on date cards.
/// Returns true if they reported or blocked (the caller usually leaves the screen).
Future<bool> showSafetySheet(
  BuildContext context, {
  required String targetUid,
  required String name,
  required ReportContext reportContext,
}) async {
  final action = await showModalBottomSheet<SafetyAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('safety-report'),
            leading: const Icon(Icons.flag_outlined, color: AppColors.rose),
            title: Text('Report $name'),
            subtitle: const Text("They won't know it was you."),
            onTap: () => Navigator.pop(context, SafetyAction.report),
          ),
          ListTile(
            key: const Key('safety-block'),
            leading: const Icon(Icons.block_rounded),
            title: Text('Block $name'),
            subtitle: const Text("You won't see each other again, and the chat ends."),
            onTap: () => Navigator.pop(context, SafetyAction.block),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return false;
  if (action == SafetyAction.block) return _confirmBlock(context, targetUid, name);
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ReportForm(targetUid: targetUid, name: name, reportContext: reportContext),
  );
  return done ?? false;
}

Future<bool> _confirmBlock(BuildContext context, String targetUid, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Block $name?'),
      content: Text(
        "$name won't be able to see you or message you, and any plans you made together are cancelled. "
        "We won't tell them. You can unblock from Privacy & safety, but this chat won't come back.",
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(key: const Key('confirm-block'), onPressed: () => Navigator.pop(context, true), child: const Text('Block')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await container.read(safetyRepositoryProvider).block(targetUid);
    messenger.showSnackBar(SnackBar(content: Text('$name is blocked.')));
    return true;
  } on SafetyFailure catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}

class _ReportForm extends ConsumerStatefulWidget {
  const _ReportForm({required this.targetUid, required this.name, required this.reportContext});
  final String targetUid;
  final String name;
  final ReportContext reportContext;

  @override
  ConsumerState<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends ConsumerState<_ReportForm> {
  ReportReason? _reason;
  bool _block = true;
  bool _busy = false;
  String? _error;
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _error = 'Please choose what happened.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(safetyRepositoryProvider)
          .report(widget.targetUid, reason, details: _details.text, context: widget.reportContext, block: _block);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Thank you for telling us. Our team will look into it, usually within 24 hours.'),
      ));
      Navigator.pop(context, true);
    } on SafetyFailure catch (e) {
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Report ${widget.name}', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text("What happened? Your report is private: ${widget.name} won't know it was you.",
                  style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              RadioGroupFallback(
                value: _reason,
                onChanged: (r) => setState(() => _reason = r),
              ),
              if (_reason == ReportReason.dateBehaviour || _reason == ReportReason.underage)
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.blush, borderRadius: BorderRadius.circular(12)),
                  child: const Text(
                    'If you are in danger right now, call 112 (emergency) or 181 (women helpline). '
                    "We'll review this report first.",
                  ),
                ),
              TextField(
                key: const Key('report-details'),
                controller: _details,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Anything else we should know? (optional)'),
              ),
              SwitchListTile(
                key: const Key('report-block'),
                contentPadding: EdgeInsets.zero,
                value: _block,
                onChanged: (v) => setState(() => _block = v),
                title: Text('Also block ${widget.name}'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                ),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('send-report'),
                  onPressed: _busy ? null : _send,
                  child: Text(_busy ? 'Sending…' : 'Send report'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A simple list of choice tiles (avoids the Radio API churn across Flutter versions).
class RadioGroupFallback extends StatelessWidget {
  const RadioGroupFallback({super.key, required this.value, required this.onChanged});
  final ReportReason? value;
  final ValueChanged<ReportReason> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final r in ReportReason.values)
            ListTile(
              key: Key('reason-${r.code}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                value == r ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: value == r ? AppColors.forest : AppColors.inkMuted,
              ),
              title: Text(r.label),
              onTap: () => onChanged(r),
            ),
        ],
      );
}
