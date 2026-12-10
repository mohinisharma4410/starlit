import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../auth/application/auth_providers.dart';
import '../../matches/application/feed_providers.dart';
import '../../matches/domain/feed_models.dart';
import '../../profile/application/profile_providers.dart';
import '../../safety/presentation/widgets/verified_badge.dart';
import '../domain/chat_models.dart';

/// New matches (no messages yet) as a row of faces, then conversations,
/// most recent first, with unread counts.
class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pairs = ref.watch(pairsProvider).valueOrNull ?? const <MatchPair>[];
    final me = ref.watch(authStateProvider).valueOrNull?.uid ?? '';
    final theme = Theme.of(context);

    if (pairs.isEmpty) {
      return const Scaffold(
        body: StarlitBackdrop(
          seed: 5,
          child: SafeArea(
            child: EmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'No matches yet',
              message: 'When you both like each other, you can chat here.',
            ),
          ),
        ),
      );
    }

    final fresh = pairs.where((p) => !p.hasMessages && !p.closed).toList();
    final talking = pairs.where((p) => p.hasMessages || p.closed).toList();
    void open(MatchPair p) => context.push(Routes.chat(p.id));

    final unreadTotal = talking.fold<int>(0, (n, p) => n + p.unread);
    return Scaffold(
      body: StarlitBackdrop(
        seed: 5,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, 20),
                child: ScreenHeader(
                  eyebrow: unreadTotal > 0 ? '$unreadTotal unread' : 'Your conversations',
                  title: 'Chats',
                ),
              ),
              if (fresh.isNotEmpty) ...[
                _SectionTitle(text: 'New matches', count: fresh.length),
                SizedBox(
                  height: 132, // ringed face + name + % with room for larger text
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: fresh.length,
                    separatorBuilder: (context, index) => const SizedBox(width: 10),
                    itemBuilder: (context, i) => _NewMatch(pair: fresh[i], onTap: () => open(fresh[i])),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (talking.isNotEmpty) ...[
                const _SectionTitle(text: 'Messages'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SoftCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    radius: 24,
                    child: Column(
                      children: [
                        for (var i = 0; i < talking.length; i++) ...[
                          if (i > 0) const Divider(indent: 84, endIndent: 16),
                          _Conversation(pair: talking[i], me: me, onTap: () => open(talking[i])),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (talking.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Tap a new match to say hi 👋',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text, this.count});
  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 10),
      child: Row(
        children: [
          Text(text, style: theme.textTheme.titleLarge?.copyWith(fontSize: 18)),
          if (count != null) ...[
            const SizedBox(width: 8),
            PillTag(text: '$count', background: AppColors.blush, foreground: AppColors.rose, dense: true),
          ],
        ],
      ),
    );
  }
}

class _Avatar extends ConsumerWidget {
  const _Avatar({required this.pair, required this.radius, this.ring = false});
  final MatchPair pair;
  final double radius;
  final bool ring;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PersonAvatar(
        seed: pair.otherUid,
        name: pair.otherName,
        image: pair.otherPhoto == null ? null : ref.watch(photoStorageProvider).imageFor(pair.otherPhoto!),
        radius: radius,
        ring: ring,
      );
}

class _NewMatch extends StatelessWidget {
  const _NewMatch({required this.pair, required this.onTap});
  final MatchPair pair;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      key: ValueKey('new-match-${pair.id}'),
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: SizedBox(
        width: 82,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                _Avatar(pair: pair, radius: 31, ring: true),
                if (pair.otherVerified)
                  const Positioned(
                    right: -2,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.cream, shape: BoxShape.circle),
                      child: Padding(padding: EdgeInsets.all(1.5), child: VerifiedBadge(size: 16)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(pair.otherName, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
            if (pair.percent != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: PillTag(text: '${pair.percent}%', background: AppColors.sageMist, dense: true),
              ),
          ],
        ),
      ),
    );
  }
}

class _Conversation extends StatelessWidget {
  const _Conversation({required this.pair, required this.me, required this.onTap});
  final MatchPair pair;
  final String me;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final unread = pair.unread > 0;
    final mine = pair.lastSenderId == me;
    final at = pair.lastMessageAt;
    return ListTile(
      key: ValueKey('chat-${pair.id}'),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: _Avatar(pair: pair, radius: 26),
      title: Row(
        children: [
          Flexible(
            child: Text(
              pair.otherName,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: unread ? FontWeight.w700 : FontWeight.w600),
            ),
          ),
          if (pair.otherVerified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 15)],
        ],
      ),
      subtitle: Text(
        pair.closed ? 'Chat ended' : '${mine ? 'You: ' : ''}${pair.lastMessage ?? ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: unread ? scheme.onSurface : scheme.onSurfaceVariant,
          fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (at != null) Text(listTime(at, DateTime.now()), style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          if (unread)
            Badge(
              key: ValueKey('unread-${pair.id}'),
              label: Text('${pair.unread}'),
              backgroundColor: AppColors.rose,
            ),
        ],
      ),
    );
  }
}
