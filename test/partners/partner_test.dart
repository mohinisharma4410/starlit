import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/itinerary/data/activity_repository.dart';
import 'package:starlit/features/matches/data/demo_pairs.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/partners/data/demo_partner_api.dart';
import 'package:starlit/features/partners/data/partner_api.dart';
import 'package:starlit/features/partners/domain/partner_models.dart';
import 'package:starlit/features/planner/data/demo_dates_repository.dart';
import 'package:starlit/features/planner/data/venue_repository.dart';
import 'package:starlit/features/planner/domain/venue_scoring.dart';
import 'package:starlit/features/shop/data/shop_data.dart';
import 'package:starlit/features/shop/domain/shop_models.dart';

final venues = parseVenues(File(sampleVenuesAsset).readAsStringSync());
final activities = parseActivities(File(sampleActivitiesAsset).readAsStringSync());
final shop = parseShop(File(sampleShopAsset).readAsStringSync());

void main() {
  group('money and rules', () {
    test('rupees from paise, Indian style', () {
      expect(paiseToRupees(50000), '₹500');
      expect(paiseToRupees(164900), '₹1,649');
      expect(paiseToRupees(10000000), '₹1,00,000');
      expect(paiseToRupees(1250), '₹12.50');
    });

    test('cancellation refunds (same rule as the backend)', () {
      final slot = DateTime.utc(2026, 12, 12, 14);
      const b = TableBooking(id: 'b', status: 'confirmed', depositPaise: 50000);
      expect(refundOnCancel(b, slot, slot.subtract(const Duration(hours: 30))), 50000);
      expect(refundOnCancel(b, slot, slot.subtract(const Duration(hours: 5))), 25000);
      expect(refundOnCancel(b, slot, slot.subtract(const Duration(minutes: 30))), 0);
      expect(refundOnCancel(b.copyWith(status: 'requested'), slot, slot), 50000, reason: 'venue never confirmed');
      expect(refundOnCancel(b.copyWith(status: 'held'), slot, slot), 0, reason: 'nothing was paid');
    });

    test('reading what the backend writes', () {
      final b = TableBooking.fromMap({'id': 'b1', 'status': 'held', 'depositPaise': 50000, 'payUrl': 'https://rzp.io/x'})!;
      expect((b.status, b.depositPaise, b.payUrl, b.isLive), ('held', 50000, 'https://rzp.io/x', true));
      expect(TableBooking.fromMap({'status': 'held'}), isNull);
      expect(GiftPayment.fromMap({'status': 'paid', 'amountPaise': 74900})!.isPaid, isTrue);
      expect(PlaceResult.fromMap({'name': 'X', 'lat': 1, 'lon': 2})!.lat, 1.0);
      expect(PlaceResult.fromMap({'name': 'No location'}), isNull);
    });
  });

  group('HTTP client', () {
    test('sends the Firebase token and reads bookings, errors and places', () async {
      final seen = <http.Request>[];
      final api = HttpPartnerApi(
        baseUrl: 'https://api.example',
        isPartner: (_) async => true,
        idToken: () async => 'tok',
        client: MockClient((r) async {
          seen.add(r);
          if (r.url.path == '/v1/bookings') {
            expect(jsonDecode(r.body), {'dateId': 'd1'});
            return http.Response(jsonEncode({'id': 'b1', 'status': 'held', 'depositPaise': 50000, 'payUrl': 'https://p'}), 200);
          }
          if (r.url.path == '/v1/gift-payments') {
            return http.Response(jsonEncode({'error': 'not-found', 'message': "There's no surprise to pay for."}), 404);
          }
          if (r.url.path == '/v1/places/search') {
            expect(r.url.queryParameters, {'q': 'lalbagh', 'lat': '12.9', 'lon': '77.5'});
            return http.Response(
                jsonEncode({
                  'places': [
                    {'name': 'Lalbagh', 'address': 'Mavalli', 'lat': 12.95, 'lon': 77.58},
                    {'name': 'No location'},
                  ],
                }),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }
          return http.Response('{}', 500);
        }),
      );
      final b = await api.reserveTable('d1');
      expect((b.id, b.payUrl), ('b1', 'https://p'));
      expect(seen.first.headers['Authorization'], 'Bearer tok');
      await expectLater(
        () => api.payForSurprise('d1'),
        throwsA(isA<PartnerFailure>().having((e) => e.message, 'message', "There's no surprise to pay for.")),
      );
      final places = await api.searchPlaces('lalbagh', lat: 12.9, lon: 77.5);
      expect(places.map((p) => p.name), ['Lalbagh']);
    });

    test('signed out', () async {
      final api = HttpPartnerApi(baseUrl: 'https://x', isPartner: (_) async => true, idToken: () async => null,
          client: MockClient((_) async => http.Response('{}', 200)));
      await expectLater(() => api.reserveTable('d1'), throwsA(isA<PartnerFailure>()));
    });
  });

  group('demo partner backend', () {
    late DemoPairs pairs;
    late DemoDatesRepository dates;
    late DemoOrdersRepository orders;
    late DemoPartnerApi api;
    final venue = venues.firstWhere((v) => v.closedOn.isEmpty);

    setUp(() {
      pairs = DemoPairs()
        ..add(const MatchPair(id: 'demo_m5', otherUid: 'm5', otherName: 'Karan', otherPhoto: null, percent: 72, tag: null));
      final chat = DemoChatRepository(pairs, replyDelay: null);
      dates = DemoDatesRepository(
        chat: chat,
        venueById: (id) async => id == venue.id ? venue : null,
        myUid: () => 'me',
        autoAcceptDelay: const Duration(milliseconds: 10),
      );
      orders = DemoOrdersRepository(
        myUid: () => 'me',
        dateById: (id) => dates.watchDate(id).first,
        recipientOf: (_) async => const GiftRecipient(),
        catalogue: () async => shop,
      );
      api = DemoPartnerApi(
        dates: dates,
        orders: orders,
        myUid: () => 'me',
        venues: () async => venues,
        activities: () async => activities,
      );
    });

    Future<String> confirmedDate() async {
      final now = DateTime.now();
      final slot = bookableDays(venue, now).skip(2).expand((d) => slotsForDay(venue, d, now)).first;
      final id = await dates.propose(pairId: 'demo_m5', venueId: venue.id, slot: slot);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return id;
    }

    test('reserve, pay the deposit, check in: the first date counts as met', () async {
      final id = await confirmedDate();
      var b = await api.reserveTable(id);
      expect((b.status, b.depositPaise), ('held', 50000));
      expect((await api.reserveTable(id)).id, b.id, reason: 'one table per date');

      await api.completeTestDeposit(id);
      var d = (await dates.watchDate(id).first)!;
      b = d.tableBooking!;
      expect(b.status, 'confirmed');
      expect(b.qrUrl, isNotNull);

      await api.venueScansQr(id);
      d = (await dates.watchDate(id).first)!;
      expect(d.tableBooking!.status, 'checked_in');
      expect(d.status, 'completed');
      expect(pairs.byId('demo_m5')!.dayOutUnlocked, isTrue);
      expect(pairs.byId('demo_m5')!.lastMessage, contains('Checked in at the venue'));
    });

    test('cancelling well ahead refunds the deposit', () async {
      final id = await confirmedDate();
      final b = await api.reserveTable(id);
      await api.completeTestDeposit(id);
      final out = await api.cancelTable(b.id);
      expect((out.status, out.refundPaise), ('cancelled', 50000));
      expect((await api.reserveTable(id)).status, 'held', reason: 'can reserve again');
    });

    test('pay for a surprise; then it can\'t be changed', () async {
      final id = await confirmedDate();
      await expectLater(() => api.payForSurprise(id), throwsA(isA<PartnerFailure>()));
      final item = shop.first;
      await orders.place(id, {item.id: 1});
      final p = await api.payForSurprise(id);
      expect((p.status, p.amountPaise), ('pending', item.price * 100));
      await api.completeTestGiftPayment(id);
      expect(orders.orderOf('me', id)!.payment!.isPaid, isTrue);
      await expectLater(() => orders.place(id, {item.id: 2}), throwsA(isA<ShopFailure>()));
    });

    test('place search over the samples', () async {
      final found = await api.searchPlaces('indiranagar');
      expect(found, isNotEmpty);
      expect(found.length, lessThanOrEqualTo(8));
      await expectLater(() => api.searchPlaces('x'), throwsA(isA<PartnerFailure>()));
    });
  });
}
