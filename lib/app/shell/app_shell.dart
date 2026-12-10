import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/beta/application/beta_providers.dart';
import '../../features/beta/domain/beta_models.dart';
import '../../features/beta/presentation/update_screen.dart';
import '../../features/chat/application/chat_providers.dart';
import '../../features/itinerary/presentation/unlock_celebration.dart';
import '../../features/matches/application/feed_providers.dart';
import '../router.dart' show Routes;
import '../theme/app_colors.dart';

/// Bottom-tab shell. Each tab keeps its own navigation stack.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _chatsIndex = 1;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.auto_awesome_outlined),
      selectedIcon: Icon(Icons.auto_awesome),
      label: 'Matches',
    ),
    NavigationDestination(
      icon: Icon(Icons.chat_bubble_outline_rounded),
      selectedIcon: Icon(Icons.chat_bubble_rounded),
      label: 'Chats',
    ),
    NavigationDestination(
      icon: Icon(Icons.local_cafe_outlined),
      selectedIcon: Icon(Icons.local_cafe),
      label: 'Plan a Date',
    ),
    NavigationDestination(
      icon: Icon(Icons.map_outlined),
      selectedIcon: Icon(Icons.map),
      label: 'Day Out',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline_rounded),
      selectedIcon: Icon(Icons.person_rounded),
      label: 'Profile',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final unread = ref.watch(unreadTotalProvider);
    ref.listen(pairsProvider, (prev, next) async {
      final fresh = newlyUnlocked(prev?.valueOrNull, next.valueOrNull ?? const []);
      if (fresh.isEmpty || !context.mounted) return;
      final go = await showUnlockCelebration(context, fresh.first);
      // go() (not goBranch) so an open chat on top is closed too.
      if (go && context.mounted) context.go(Routes.dayOut);
    });
    final destinations = [
      for (var i = 0; i < _destinations.length; i++)
        i == _chatsIndex && unread > 0
            ? NavigationDestination(
                icon: Badge(label: Text('$unread'), child: _destinations[i].icon),
                selectedIcon: Badge(label: Text('$unread'), child: _destinations[i].selectedIcon),
                label: _destinations[i].label,
              )
            : _destinations[i],
    ];
    return Scaffold(
      body: Column(
        children: [
          const UpdateBanner(),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              // The banner already took the status-bar space when it's showing.
              removeTop: ref.watch(updateStatusProvider) == UpdateStatus.available &&
                  !ref.watch(updateBannerClosedProvider),
              child: navigationShell,
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
          boxShadow: [BoxShadow(color: AppColors.shadow(0.05), blurRadius: 20, offset: const Offset(0, -4))],
        ),
        child: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        destinations: destinations,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        ),
      ),
    );
  }
}
