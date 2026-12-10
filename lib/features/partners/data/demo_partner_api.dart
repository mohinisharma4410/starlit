import '../../itinerary/domain/day_out_models.dart';
import '../../planner/data/demo_dates_repository.dart';
import '../../planner/domain/date_plan.dart';
import '../../planner/domain/venue.dart';
import '../../shop/data/shop_data.dart';
import '../domain/partner_models.dart';
import 'partner_api.dart';

/// The partner backend without a server (demo mode): every sample venue is a
/// partner with a ₹500 deposit, payments happen on a test sheet in the app,
/// and "the venue scans your QR" is a button. Same rules as backend/.
class DemoPartnerApi implements PartnerApi {
  DemoPartnerApi({
    required this.dates,
    required this.orders,
    required this.myUid,
    required this.venues,
    required this.activities,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const depositPaise = 50000;

  final DemoDatesRepository dates;
  final DemoOrdersRepository orders;
  final String Function() myUid;
  final Future<List<Venue>> Function() venues;
  final Future<List<Activity>> Function() activities;
  final DateTime Function() _clock;
  var _next = 1;

  @override
  bool get inAppTestPayments => true;

  @override
  Future<bool> isPartnerVenue(String venueId) async => true;

  Future<DatePlan> _date(String dateId) async {
    final d = await dates.watchDate(dateId).first;
    if (d == null || !d.users.contains(myUid())) throw const PartnerFailure("That date isn't available.");
    return d;
  }

  @override
  Future<TableBooking> reserveTable(String dateId) async {
    final d = await _date(dateId);
    if (d.tableBooking?.isLive ?? false) return d.tableBooking!;
    if (!d.isConfirmed(_clock())) throw const PartnerFailure("Reserve a table once you've both said yes.");
    final b = TableBooking(id: 'demo-booking-${_next++}', status: 'held', depositPaise: depositPaise);
    dates.setTableBooking(dateId, b);
    return b;
  }

  /// The test payment sheet's "Pay" (what the webhook does on the server).
  Future<void> completeTestDeposit(String dateId) async {
    final d = await _date(dateId);
    final b = d.tableBooking;
    if (b == null || b.status != 'held') return;
    dates.setTableBooking(dateId, b.copyWith(status: 'confirmed', qrUrl: 'starlit-demo://checkin/${b.id}', clearPayUrl: true));
  }

  /// Demo stand-in for the venue scanning the QR code at the table.
  Future<void> venueScansQr(String dateId) async {
    final d = await _date(dateId);
    final b = d.tableBooking;
    if (b == null || b.status != 'confirmed') return;
    dates.setTableBooking(dateId, b.copyWith(status: 'checked_in'));
    dates.checkedInAtVenue(dateId);
  }

  @override
  Future<TableBooking> cancelTable(String bookingId) async {
    for (final d in await dates.watchMyDates(myUid()).first) {
      final b = d.tableBooking;
      if (b == null || b.id != bookingId) continue;
      if (!b.canCancel) throw const PartnerFailure("This booking can't be cancelled any more.");
      final out = b.copyWith(status: 'cancelled', refundPaise: refundOnCancel(b, d.slot, _clock()), clearPayUrl: true);
      dates.setTableBooking(d.id, out);
      return out;
    }
    throw const PartnerFailure("That booking isn't available.");
  }

  @override
  Future<GiftPayment> payForSurprise(String dateId) async {
    final order = orders.orderOf(myUid(), dateId);
    if (order == null || !order.isActive) throw const PartnerFailure("There's no surprise to pay for.");
    if (order.payment?.isPaid ?? false) return order.payment!;
    final p = GiftPayment(status: 'pending', amountPaise: order.total * 100);
    orders.setPayment(myUid(), dateId, p);
    return p;
  }

  /// The test payment sheet's "Pay" for a surprise.
  Future<void> completeTestGiftPayment(String dateId) async {
    final order = orders.orderOf(myUid(), dateId);
    final p = order?.payment;
    if (p == null || p.isPaid) return;
    orders.setPayment(myUid(), dateId, GiftPayment(status: 'paid', amountPaise: p.amountPaise));
  }

  @override
  Future<List<PlaceResult>> searchPlaces(String query, {double? lat, double? lon}) async {
    final q = query.trim().toLowerCase();
    if (q.length < 2) throw const PartnerFailure('Type at least 2 letters.');
    bool hit(String name, String area) => name.toLowerCase().contains(q) || area.toLowerCase().contains(q);
    return [
      for (final v in await venues())
        if (hit(v.name, v.area)) PlaceResult(name: v.name, address: '${v.area}, Bengaluru', lat: v.lat, lon: v.lon),
      for (final a in await activities())
        if (hit(a.name, a.area)) PlaceResult(name: a.name, address: '${a.area}, Bengaluru', lat: a.lat, lon: a.lon),
    ].take(8).toList();
  }
}
