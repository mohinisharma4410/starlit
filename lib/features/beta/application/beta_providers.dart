import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/app_info.dart';
import '../data/demo_beta_repository.dart';
import '../data/firebase_beta_repository.dart';
import '../domain/beta_models.dart';

final betaRepositoryProvider = Provider<BetaRepository>((ref) {
  return ref.watch(firebaseReadyProvider) ? FirebaseBetaRepository() : DemoBetaRepository();
});

final appConfigProvider = StreamProvider<AppConfig>((ref) => ref.watch(betaRepositoryProvider).watchAppConfig());

/// This build against config/app. "current" until the config has loaded.
final updateStatusProvider = Provider<UpdateStatus>((ref) {
  final config = ref.watch(appConfigProvider).valueOrNull;
  return config == null ? UpdateStatus.current : updateStatus(config, appBuild);
});

/// The "new version" banner was closed for this run of the app.
final updateBannerClosedProvider = StateProvider<bool>((ref) => false);
