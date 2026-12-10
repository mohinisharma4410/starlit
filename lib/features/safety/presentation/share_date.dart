import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../planner/domain/date_plan.dart';
import '../../planner/domain/venue_scoring.dart';
import '../application/safety_providers.dart';
import '../domain/safety_models.dart';

/// Opens [uri] in another app. Overridden in tests.
final launchExternalProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// "Share my date": sends the venue and time to a trusted friend by WhatsApp or SMS.
Future<void> shareMyDate(BuildContext context, WidgetRef ref, DatePlan plan, {required String myUid}) async {
  final repo = ref.read(safetyRepositoryProvider);
  var saved = await repo.getTrustedContact(myUid);
  if (!context.mounted) return;
  if (saved == null || saved.isEmpty) {
    saved = await editTrustedContact(context, ref, myUid, intro: 'Who should know where you are? They only get this one message.');
    if (saved == null || !context.mounted) return;
  }
  final contact = saved;
  final text = shareDateMessage(
    myName: plan.names[myUid] ?? 'me',
    matchName: plan.otherName(myUid),
    venueName: plan.venueName,
    venueArea: plan.venueArea,
    when: formatSlot(plan.slot, utcOffsetMinutes: plan.utcOffsetMinutes),
    mapsUrl: Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${plan.venueName}, ${plan.venueArea}'}).toString(),
  );
  final phone = normalisePhone(contact.phone) ?? contact.phone;
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Share with ${contact.name.isEmpty ? phone : contact.name}',
                style: Theme.of(context).textTheme.titleMedium),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.blush, borderRadius: BorderRadius.circular(12)),
            child: Text(text, key: const Key('share-preview')),
          ),
          ListTile(
            key: const Key('share-whatsapp'),
            leading: const Icon(Icons.chat_outlined),
            title: const Text('WhatsApp'),
            onTap: () => Navigator.pop(context, 'whatsapp'),
          ),
          ListTile(
            key: const Key('share-sms'),
            leading: const Icon(Icons.sms_outlined),
            title: const Text('Text message'),
            onTap: () => Navigator.pop(context, 'sms'),
          ),
          ListTile(
            key: const Key('share-copy'),
            leading: const Icon(Icons.copy_rounded),
            title: const Text('Copy'),
            onTap: () => Navigator.pop(context, 'copy'),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Change contact'),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
        ],
      ),
    ),
  );
  if (how == null || !context.mounted) return;
  if (how == 'edit') {
    await editTrustedContact(context, ref, myUid, current: contact);
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  if (how == 'copy') {
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(const SnackBar(content: Text('Copied. Paste it to anyone you trust.')));
    return;
  }
  final uri = how == 'whatsapp'
      ? Uri.https('wa.me', '/${phone.replaceAll(RegExp(r'\D'), '')}', {'text': text})
      : Uri.parse('sms:$phone?body=${Uri.encodeComponent(text)}'); // %20, not +, for SMS apps
  final ok = await ref.read(launchExternalProvider)(uri);
  if (!ok) messenger.showSnackBar(const SnackBar(content: Text("Couldn't open that app. Try Copy instead.")));
}

/// Name + phone of someone to share dates with. Returns the saved contact.
Future<TrustedContact?> editTrustedContact(
  BuildContext context,
  WidgetRef ref,
  String uid, {
  TrustedContact? current,
  String? intro,
}) async {
  final name = TextEditingController(text: current?.name ?? '');
  final phone = TextEditingController(text: current?.phone ?? '');
  String? error;
  final saved = await showDialog<TrustedContact>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Trusted contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (intro != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(intro)),
            TextField(
              key: const Key('trusted-name'),
              controller: name,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Name'),
              textCapitalization: TextCapitalization.words,
            ),
            TextField(
              key: const Key('trusted-phone'),
              controller: phone,
              maxLength: 16,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: 'Phone', hintText: '98765 43210', errorText: error),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            key: const Key('save-trusted'),
            onPressed: () {
              final p = normalisePhone(phone.text);
              if (p == null) {
                setState(() => error = 'Please enter a valid mobile number.');
                return;
              }
              Navigator.pop(context, TrustedContact(name: name.text.trim(), phone: p));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  // The controllers are left to the garbage collector: the dialog may still be animating out.
  if (saved == null) return null;
  try {
    await ref.read(safetyRepositoryProvider).saveTrustedContact(uid, saved);
    ref.invalidate(trustedContactProvider);
    return saved;
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't save. Please try again.")));
    }
    return null;
  }
}
