import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/application/auth_providers.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/beta/application/beta_providers.dart';
import '../features/beta/domain/beta_models.dart';
import '../features/beta/presentation/update_screen.dart';
import '../features/chat/presentation/chat_screen.dart';
import '../features/chat/presentation/chats_screen.dart';
import '../features/itinerary/presentation/day_out_plan_screen.dart';
import '../features/itinerary/presentation/day_out_screen.dart';
import '../features/matches/presentation/matches_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/planner/presentation/planner_screen.dart';
import '../features/planner/presentation/venue_detail_screen.dart';
import '../features/safety/presentation/legal_screen.dart';
import '../features/safety/presentation/privacy_safety_screen.dart';
import '../features/safety/presentation/verify_screen.dart';
import '../features/shop/presentation/surprise_screen.dart';
import '../features/profile/application/profile_providers.dart';
import '../features/profile/domain/user_profile.dart';
import '../features/profile/presentation/edit_profile_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import 'shell/app_shell.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const onboarding = '/onboarding';
  static const update = '/update';
  static const matches = '/matches';
  static const chats = '/chats';
  static const plan = '/plan';
  static const dayOut = '/day-out';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const verify = '/profile/verify';
  static const privacySafety = '/profile/safety';
  static String legal(String doc) => '/legal/$doc';
  static String chat(String pairId) => '/chats/$pairId';
  static String dayOutPlan(String pairId) => '/day-out/$pairId';
}

/// Where should the user be? Pure, so it is unit-tested on its own.
///   signed out            -> /login
///   signed in, no profile -> /onboarding (resumes at the saved step)
///   onboarded             -> the app (and never back to login/onboarding)
///   build too old (Phase 10)  -> /update, whatever else is true
String? appRedirect(
  AsyncValue<AppUser?> auth,
  AsyncValue<UserProfile?> profile,
  String location, {
  bool mustUpdate = false,
}) {
  String? go(String target) => location == target ? null : target;

  if (mustUpdate) return go(Routes.update);
  if (location == Routes.update) return Routes.splash;

  // Terms, privacy policy and guidelines can be read before signing in.
  if (location.startsWith('/legal/')) return null;

  if (auth.isLoading && !auth.hasValue) return go(Routes.splash);
  final user = auth.valueOrNull;
  if (user == null) return go(Routes.login);

  if (profile.isLoading) return go(Routes.splash);
  final onboarded = profile.valueOrNull?.onboardingComplete ?? false;
  if (!onboarded) return go(Routes.onboarding);

  const entryRoutes = {Routes.splash, Routes.login, Routes.onboarding};
  return entryRoutes.contains(location) ? Routes.matches : null;
}

/// Re-runs the redirect whenever auth or the profile changes.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(authStateProvider, (prev, next) => notifyListeners());
    ref.listen(currentProfileProvider, (prev, next) => notifyListeners());
    ref.listen(updateStatusProvider, (prev, next) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final refresh = _RouterRefresh(ref);
  final router = GoRouter(
    navigatorKey: rootKey,
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) => appRedirect(
      ref.read(authStateProvider),
      ref.read(currentProfileProvider),
      state.matchedLocation,
      mustUpdate: ref.read(updateStatusProvider) == UpdateStatus.required,
    ),
    routes: [
      GoRoute(path: Routes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (context, state) => const LoginScreen()),
      GoRoute(path: Routes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: Routes.update, builder: (context, state) => const UpdateRequiredScreen()),
      GoRoute(
        path: '/legal/:doc',
        builder: (context, state) => LegalScreen(
          doc: LegalDoc.values.where((d) => d.name == state.pathParameters['doc']).firstOrNull ?? LegalDoc.privacy,
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.matches, builder: (context, state) => const MatchesScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.chats,
              builder: (context, state) => const ChatsScreen(),
              routes: [
                GoRoute(
                  path: ':pairId',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => ChatScreen(pairId: state.pathParameters['pairId']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.plan,
              builder: (context, state) => const PlannerScreen(),
              routes: [
                GoRoute(
                  path: 'venue/:venueId',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => VenueDetailScreen(
                    venueId: state.pathParameters['venueId']!,
                    pairId: state.uri.queryParameters['with'],
                  ),
                ),
                GoRoute(
                  path: 'date/:dateId/surprise',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => SurpriseScreen(dateId: state.pathParameters['dateId']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.dayOut,
              builder: (context, state) => const DayOutScreen(),
              routes: [
                GoRoute(
                  path: ':pairId',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => DayOutPlanScreen(pairId: state.pathParameters['pairId']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.profile,
              builder: (context, state) => const ProfileScreen(),
              routes: [
                GoRoute(
                  path: 'edit',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => const EditProfileScreen(),
                ),
                GoRoute(
                  path: 'verify',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => const VerifyScreen(),
                ),
                GoRoute(
                  path: 'safety',
                  parentNavigatorKey: rootKey,
                  builder: (context, state) => const PrivacySafetyScreen(),
                ),
              ],
            ),
          ]),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});
