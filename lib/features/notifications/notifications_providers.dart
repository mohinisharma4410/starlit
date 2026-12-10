import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../auth/application/auth_providers.dart';
import 'notifications_service.dart';

final notificationsProvider = Provider<NotificationsService>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebaseNotificationsService() : NoopNotificationsService();
});

/// Chat ids from tapped push notifications.
final openedChatProvider = StreamProvider<String>((ref) => ref.watch(notificationsProvider).openedPairIds());

/// Signs out cleanly: removes this device's push token first (that needs the
/// user's auth), then signs out.
final signOutProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final user = ref.read(authStateProvider).valueOrNull;
    if (user != null) await ref.read(notificationsProvider).unregister(user.uid);
    await ref.read(authRepositoryProvider).signOut();
  };
});
