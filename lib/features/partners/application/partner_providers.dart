import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/backend_config.dart';
import '../../auth/application/auth_providers.dart';
import '../../itinerary/application/itinerary_providers.dart';
import '../../planner/application/planner_providers.dart';
import '../../planner/data/demo_dates_repository.dart';
import '../../shop/application/shop_providers.dart';
import '../../shop/data/shop_data.dart';
import '../data/demo_partner_api.dart';
import '../data/partner_api.dart';

/// The partner backend, or null when there isn't one (Firebase without
/// STARLIT_API): then table bookings, payments and place search are hidden.
final partnerApiProvider = Provider<PartnerApi?>((ref) {
  if (ref.watch(firebaseReadyProvider)) {
    if (partnerApiUrl.isEmpty) return null;
    return HttpPartnerApi(
      baseUrl: partnerApiUrl,
      isPartner: (id) async => (await ref.read(venueRepositoryProvider).byId(id))?.partner ?? false,
    );
  }
  final dates = ref.watch(datesRepositoryProvider);
  final orders = ref.watch(ordersRepositoryProvider);
  if (dates is! DemoDatesRepository || orders is! DemoOrdersRepository) return null;
  return DemoPartnerApi(
    dates: dates,
    orders: orders,
    myUid: () => ref.read(authStateProvider).valueOrNull?.uid ?? 'me',
    venues: () => ref.read(venuesProvider.future),
    activities: () => ref.read(activitiesProvider.future),
  );
});

final isPartnerVenueProvider = FutureProvider.autoDispose.family<bool, String>((ref, venueId) async {
  final api = ref.watch(partnerApiProvider);
  return api == null ? false : api.isPartnerVenue(venueId);
});
