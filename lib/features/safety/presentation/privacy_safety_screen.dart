import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../../profile/application/profile_providers.dart';
import '../application/safety_providers.dart';
import '../domain/safety_models.dart';
import 'legal_screen.dart';
import 'share_date.dart';

/// Settings → Privacy & safety: verification, trusted contact, blocked people,
/// messages from Starlit, your data (DPDP Act) and the legal documents.
class PrivacySafetyScreen extends ConsumerWidget {
  const PrivacySafetyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final uid = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    final verified = ref.watch(currentProfileProvider).valueOrNull?.verified ?? false;
    final contact = ref.watch(trustedContactProvider).valueOrNull;
    final blocked = ref.watch(blockedProvider).valueOrNull ?? const <BlockedPerson>[];
    final notices = ref.watch(noticesProvider).valueOrNull ?? const <SafetyNotice>[];

    Widget header(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
          child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: AppColors.inkMuted)),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & safety')),
      body: ListView(
        key: const Key('privacy-safety-list'),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          header('Staying safe'),
          ListTile(
            key: const Key('tile-verify'),
            leading: Icon(verified ? Icons.verified_rounded : Icons.verified_outlined, color: AppColors.forest),
            title: Text(verified ? "You're verified" : 'Get verified'),
            subtitle: Text(verified ? 'Your badge shows next to your name.' : 'A quick selfie earns you a badge.'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(Routes.verify),
          ),
          ListTile(
            key: const Key('tile-trusted'),
            leading: const Icon(Icons.people_alt_outlined, color: AppColors.forest),
            title: const Text('Trusted contact'),
            subtitle: Text(contact == null || contact.isEmpty
                ? 'Someone to share your date plans with'
                : '${contact.name.isEmpty ? '' : '${contact.name} · '}${contact.phone}'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => editTrustedContact(context, ref, uid, current: contact),
          ),
          const _SafetyTips(),
          header('Blocked'),
          if (blocked.isEmpty)
            const ListTile(title: Text('Nobody. Anyone you block shows up here.'))
          else
            for (final b in blocked)
              ListTile(
                key: Key('blocked-${b.uid}'),
                leading: const Icon(Icons.block_rounded),
                title: Text(b.name),
                subtitle: Text(b.byMe ? 'Blocked by you' : 'Not available'),
                trailing: b.byMe
                    ? TextButton(
                        key: Key('unblock-${b.uid}'),
                        onPressed: () => _unblock(context, ref, b),
                        child: const Text('Unblock'),
                      )
                    : null,
              ),
          if (notices.isNotEmpty) ...[
            header('Messages from Starlit'),
            for (final n in notices.take(10))
              ListTile(leading: const Icon(Icons.mail_outline_rounded), title: Text(n.text)),
          ],
          header('Your data'),
          ListTile(
            key: const Key('tile-export'),
            leading: const Icon(Icons.download_outlined),
            title: const Text('Download my data'),
            subtitle: const Text('Everything Starlit holds about you'),
            onTap: () => _export(context, ref),
          ),
          ListTile(
            key: const Key('tile-delete-birth'),
            leading: const Icon(Icons.cake_outlined),
            title: const Text('Delete my birth details'),
            subtitle: const Text('Matching pauses until you add them again'),
            onTap: () => _deleteBirth(context, ref),
          ),
          ListTile(
            key: const Key('tile-delete-account'),
            leading: Icon(Icons.delete_forever_outlined, color: theme.colorScheme.error),
            title: Text('Delete my account', style: TextStyle(color: theme.colorScheme.error)),
            subtitle: const Text('Permanently, with your photos, chats and plans'),
            onTap: () => _deleteAccount(context, ref),
          ),
          header('The fine print'),
          for (final doc in LegalDoc.values)
            ListTile(
              key: Key('legal-${doc.name}'),
              title: Text(doc.title),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push(Routes.legal(doc.name)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              'Your birth details are encrypted and never shown to anyone. Matches only see how well your stars align. '
              'Questions or a data request: privacy@starlit.app (our Grievance Officer replies within 7 days).',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _unblock(BuildContext context, WidgetRef ref, BlockedPerson b) async {
    final ok = await _confirm(
      context,
      title: 'Unblock ${b.name}?',
      body: 'You may see each other in the feed again. Your old chat stays closed.',
      action: 'Unblock',
    );
    if (!ok) return;
    await _guard(context, () => ref.read(safetyRepositoryProvider).unblock(b.uid), done: '${b.name} is unblocked.');
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Gathering your data…'), duration: Duration(seconds: 2)));
    try {
      final data = await ref.read(safetyRepositoryProvider).exportMyData();
      if (!context.mounted) return;
      final json = const JsonEncoder.withIndent('  ').convert(data);
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ExportScreen(json: json)));
    } on SafetyFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _deleteBirth(BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      title: 'Delete your birth details?',
      body: "We'll erase your birth date, time and place, and your star chart. "
          "You won't get new matches until you add them again in Edit profile. Your existing chats stay.",
      action: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    await _guard(context, () => ref.read(safetyRepositoryProvider).deleteBirthData(), done: 'Birth details deleted.');
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final typed = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Delete your account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently removes your profile, photos, birth details, messages and plans. '
                'Upcoming dates are cancelled and your matches see "Deleted user". It can\'t be undone.\n\n'
                'Type DELETE to confirm.',
              ),
              TextField(
                key: const Key('delete-confirm'),
                controller: typed,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep my account')),
            FilledButton(
              key: const Key('delete-account'),
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
              onPressed: typed.text.trim() == 'DELETE' ? () => Navigator.pop(context, true) : null,
              child: const Text('Delete forever'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final confirm = typed.text.trim();
    await _guard(context, () async {
      await ref.read(safetyRepositoryProvider).deleteAccount(confirm);
      await ref.read(authRepositoryProvider).signOut();
    }, done: 'Your account has been deleted. Take care ✨');
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-action'),
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<void> _guard(BuildContext context, Future<void> Function() run, {required String done}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await run();
    messenger.showSnackBar(SnackBar(content: Text(done)));
  } on SafetyFailure catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

class _SafetyTips extends StatelessWidget {
  const _SafetyTips();

  @override
  Widget build(BuildContext context) => const ExpansionTile(
        key: Key('safety-tips'),
        leading: Icon(Icons.shield_outlined, color: AppColors.forest),
        title: Text('Dating safely'),
        childrenPadding: EdgeInsets.fromLTRB(20, 0, 20, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• First dates on Starlit are always at public places, never at someone\'s home.'),
          Text('• Share your plan with a friend: tap "Share my date" on any date card.'),
          Text('• Never send money, gift cards or your OTP to someone you haven\'t met.'),
          Text('• Arrange your own ride there and back.'),
          Text('• Trust your gut. You can leave, report or block at any time.'),
          SizedBox(height: 6),
          Text('In an emergency call 112. Women helpline: 181.'),
        ],
      );
}

class _ExportScreen extends StatelessWidget {
  const _ExportScreen({required this.json});
  final String json;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Your data'),
          actions: [
            IconButton(
              key: const Key('copy-export'),
              tooltip: 'Copy',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: json));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied as JSON.')));
                }
              },
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(json, key: const Key('export-json'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
      );
}
