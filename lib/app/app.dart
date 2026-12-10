import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/application/auth_providers.dart';
import '../features/notifications/notifications_providers.dart';
import '../features/notifications/notifications_service.dart' show dayOutPrefix;
import 'router.dart';
import 'theme/app_theme.dart';

class StarlitApp extends ConsumerWidget {
  const StarlitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    // Register this device for push once someone is signed in.
    ref.listen(authStateProvider, (prev, next) {
      final user = next.valueOrNull;
      if (user != null && user.uid != prev?.valueOrNull?.uid) {
        ref.read(notificationsProvider).register(user.uid);
      }
    });

    // Tapping a notification opens that chat, or the Day Out plan
    // (the router's guards still apply).
    ref.listen(openedChatProvider, (prev, next) {
      final opened = next.valueOrNull;
      if (opened == null) return;
      if (opened.startsWith(dayOutPrefix)) {
        router.go(Routes.dayOutPlan(opened.substring(dayOutPrefix.length)));
      } else {
        router.go(Routes.chat(opened));
      }
    });

    return MaterialApp.router(
      title: 'Starlit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
