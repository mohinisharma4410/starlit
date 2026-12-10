import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/domain/feed_models.dart';
import '../../planner/presentation/widgets/date_card.dart';
import '../../profile/application/profile_providers.dart';
import '../../profile/domain/user_profile.dart';
import '../../safety/domain/safety_models.dart';
import '../../safety/domain/text_check.dart';
import '../../safety/presentation/report_sheet.dart';
import '../../safety/presentation/widgets/verified_badge.dart';
import '../application/chat_providers.dart';
import '../domain/chat_models.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.pairId});
  final String pairId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? get _me => ref.read(authStateProvider).valueOrNull?.uid;

  void _markRead() {
    final me = _me;
    if (me != null && mounted) ref.read(chatRepositoryProvider).markRead(widget.pairId, me);
  }

  Future<void> _send([String? preset]) async {
    final me = _me;
    final text = (preset ?? _text.text).trim();
    if (me == null || text.isEmpty || _sending) return;
    if (preset == null && !await _passesCheck(text)) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatRepositoryProvider).send(widget.pairId, me, text);
      if (preset == null) _text.clear();
    } on ChatFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// A gentle nudge before sending something risky (the server has the final say).
  Future<bool> _passesCheck(String text) async {
    final check = checkText(text);
    final nudge = senderNudge(check);
    if (nudge == null) return true;
    if (check.action == TextAction.hide) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('hurtful-dialog'),
          content: Text(nudge),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Edit message'))],
        ),
      );
      return false;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('nudge-dialog'),
        content: Text(nudge),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Edit')),
          FilledButton(key: const Key('send-anyway'), onPressed: () => Navigator.pop(context, true), child: const Text('Send anyway')),
        ],
      ),
    );
    return go == true;
  }

  Future<void> _safety(MatchPair pair) => showSafetySheet(
        context,
        targetUid: pair.otherUid,
        name: pair.otherName,
        reportContext: ReportContext(screen: 'chat', pairId: pair.id),
      );

  @override
  Widget build(BuildContext context) {
    final pair = ref.watch(pairByIdProvider(widget.pairId));
    final messages = ref.watch(messagesProvider(widget.pairId));
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    final theme = Theme.of(context);

    // New messages arriving while the chat is open count as read.
    ref.listen(pairByIdProvider(widget.pairId), (prev, next) {
      if ((next?.unread ?? 0) > 0) _markRead();
    });

    if (pair == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: ref.watch(pairsProvider).isLoading
              ? const CircularProgressIndicator()
              : const Text("This chat isn't available."),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: theme.brightness == Brightness.dark ? null : AppColors.paper,
        shape: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant)),
        title: Row(
          children: [
            _Face(seed: pair.otherUid, name: pair.otherName, photo: pair.otherPhoto, radius: 19),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(pair.otherName, style: theme.textTheme.titleMedium, overflow: TextOverflow.ellipsis),
                      ),
                      if (pair.otherVerified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 16)],
                    ],
                  ),
                  if (pair.percent != null)
                    Text(
                      pair.tag == null ? '${pair.percent}% match' : '${pair.percent}% match · ${pair.tag}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.rose, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!pair.closed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: FilledButton.tonalIcon(
                key: const Key('plan-a-date'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blush,
                  foregroundColor: AppColors.rose,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: () => context.go('${Routes.plan}?with=${widget.pairId}'),
                icon: const Icon(Icons.local_cafe_rounded, size: 18),
                label: const Text('Plan a date'),
              ),
            ),
          IconButton(
            key: const Key('chat-safety'),
            tooltip: 'Report or block',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _safety(pair),
          ),
        ],
      ),
      body: StarlitBackdrop(
        sparkles: false,
        child: Column(
        children: [
          Expanded(
            child: messages.when<Widget>(
              skipLoadingOnReload: true, // keep the list while older messages load
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => const Center(child: Text("Couldn't load messages.")),
              data: (list) => list.isEmpty && !pair.closed
                  ? _EmptyChat(pair: pair, onPick: _send)
                  : NotificationListener<ScrollNotification>(
                      // The list is reversed: its end is the oldest message. Load older ones near it.
                      onNotification: (n) {
                        final limit = ref.read(messageLimitProvider(widget.pairId));
                        if (n.metrics.extentAfter < 400 && list.length >= limit) {
                          ref.read(messageLimitProvider(widget.pairId).notifier).state = limit + messagePageSize;
                        }
                        return false;
                      },
                      child: _MessageList(messages: list, me: me, otherName: pair.otherName, theirReadAt: pair.theirReadAt),
                    ),
            ),
          ),
          if (pair.closed)
            const _ChatEnded()
          else
            _Composer(controller: _text, sending: _sending, onSend: _send),
        ],
        ),
      ),
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.messages, required this.me, required this.otherName, required this.theirReadAt});
  final List<ChatMessage> messages; // newest first
  final String me;
  final String otherName;
  final DateTime? theirReadAt;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final latestMine = messages.where((m) => m.senderId == me && m.type == 'text').firstOrNull;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final m = messages[i];
        final older = i + 1 < messages.length ? messages[i + 1] : null;
        final at = m.createdAt ?? now;
        final showDay = older == null || !sameDay(older.createdAt ?? now, at);
        final seen = m == latestMine && theirReadAt != null && m.createdAt != null && !theirReadAt!.isBefore(m.createdAt!);
        return Column(
          children: [
            if (showDay) _DaySeparator(label: dayLabel(at, now)),
            if (m.isDateInvite)
              DateCard(dateId: m.dateId!, me: me)
            else if (m.isDateUpdate)
              _SystemNote(text: '${m.senderId == me ? 'You' : otherName}: ${m.text}')
            else if (m.hidden && m.senderId != me)
              const SizedBox.shrink() // moderated: never shown to the other person
            else
              _Bubble(message: m, mine: m.senderId == me, seen: seen && !m.hidden),
          ],
        );
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine, required this.seen});
  final ChatMessage message;
  final bool mine;
  final bool seen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hidden = message.hidden;
    final dark = theme.brightness == Brightness.dark;
    final bg = hidden
        ? scheme.surfaceContainerHighest
        : (mine ? scheme.primary : (dark ? AppColors.nightCard : AppColors.paper));
    final fg = hidden ? scheme.onSurfaceVariant : (mine ? scheme.onPrimary : scheme.onSurface);
    final status = hidden
        ? 'Not delivered: it goes against our community guidelines'
        : message.pending
            ? 'Sending…'
            : clockTime(message.createdAt!);
    final tip = mine ? null : readerTip(message.flags);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(
                  color: bg,
                  gradient: mine && !hidden && !dark
                      ? const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF5C7F59), AppColors.forest],
                        )
                      : null,
                  border: mine || hidden ? null : Border.all(color: scheme.outlineVariant),
                  boxShadow: hidden ? null : [BoxShadow(color: AppColors.shadow(0.06), blurRadius: 10, offset: const Offset(0, 3))],
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(22),
                    topRight: const Radius.circular(22),
                    bottomLeft: Radius.circular(mine ? 22 : 6),
                    bottomRight: Radius.circular(mine ? 6 : 22),
                  ),
                ),
                child: Text(
                  hidden && message.text.isEmpty ? 'Message removed' : message.text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: fg,
                    decoration: hidden ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (tip != null)
                Container(
                  key: const Key('safety-tip'),
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.blush, borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.shield_outlined, size: 14, color: AppColors.rose),
                      const SizedBox(width: 6),
                      Flexible(child: Text(tip, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.ink))),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                child: Text(
                  seen ? '$status · Seen' : status,
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// In place of the message box once someone blocked, reported or left.
class _ChatEnded extends StatelessWidget {
  const _ChatEnded();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        key: const Key('chat-ended'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        color: theme.colorScheme.surfaceContainerHighest,
        child: Text(
          "This chat has ended. You can't send messages or make plans here any more.",
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _SystemNote extends StatelessWidget {
  const _SystemNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark ? AppColors.nightCard : AppColors.paper.withValues(alpha: 0.85),
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(label.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.2)),
        ),
      ),
    );
  }
}

class _EmptyChat extends ConsumerWidget {
  const _EmptyChat({required this.pair, required this.onPick});
  final MatchPair pair;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(currentProfileProvider).valueOrNull;
    final them = ref.watch(otherProfileProvider(pair.otherUid)).valueOrNull;
    final ideas = icebreakers(_shared(me, them), vibeTag: pair.tag);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 16),
        Center(child: _Face(seed: pair.otherUid, name: pair.otherName, photo: pair.otherPhoto, radius: 52, ring: true)),
        const SizedBox(height: 18),
        Text(
          'You matched with ${pair.otherName}',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        if (pair.tag != null) ...[
          const SizedBox(height: 10),
          Center(
            child: PillTag(
              text: '${pair.percent ?? ''}% · ${pair.tag}',
              icon: Icons.auto_awesome_rounded,
              foreground: AppColors.rose,
            ),
          ),
        ],
        const SizedBox(height: 32),
        const Eyebrow('Icebreakers'),
        const SizedBox(height: 4),
        Text('Not sure what to say? Tap one:', style: theme.textTheme.titleSmall),
        const SizedBox(height: 12),
        for (final idea in ideas)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SoftCard(
              radius: 20,
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              onTap: () => onPick(idea),
              child: Row(
                children: [
                  Expanded(child: Text(idea, style: theme.textTheme.bodyLarge)),
                  const SizedBox(width: 8),
                  const Icon(Icons.send_rounded, size: 18, color: AppColors.sageDeep),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static SharedInterests _shared(UserProfile? me, UserProfile? them) {
    if (me == null || them == null) return const SharedInterests();
    List<String> common(List<String> a, List<String> b) => a.where((x) => x != 'none' && b.contains(x)).toList();
    return SharedInterests(
      cuisines: common(me.food.cuisines, them.food.cuisines),
      vibes: common(me.date.vibes, them.date.vibes),
      hobbies: common(me.littleThings.hobbies, them.littleThings.hobbies),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.sending, required this.onSend});
  final TextEditingController controller;
  final bool sending;
  final Future<void> Function([String? preset]) onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? scheme.surface : AppColors.paper,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('message-field'),
                controller: controller,
                minLines: 1,
                maxLines: 5,
                maxLength: maxMessageLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Message',
                  counterText: '',
                  filled: true,
                  fillColor: Theme.of(context).brightness == Brightness.dark ? scheme.surfaceContainerHigh : AppColors.cream,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 6),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => IconButton.filled(
                key: const Key('send-message'),
                tooltip: 'Send',
                onPressed: sending || value.text.trim().isEmpty ? null : () => onSend(),
                icon: const Icon(Icons.send_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Face extends ConsumerWidget {
  const _Face({required this.seed, required this.name, required this.photo, required this.radius, this.ring = false});
  final String seed;
  final String name;
  final String? photo;
  final double radius;
  final bool ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PersonAvatar(
        seed: seed,
        name: name,
        image: photo == null ? null : ref.watch(photoStorageProvider).imageFor(photo!),
        radius: radius,
        ring: ring,
      );
}
