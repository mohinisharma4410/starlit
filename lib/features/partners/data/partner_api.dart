import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../domain/partner_models.dart';

/// The partner backend (backend/ in this repo). Booking and payment status
/// then arrives through Firestore, written by the backend's webhooks.
abstract class PartnerApi {
  /// True when payments happen on a page in the app (demo mode) rather than
  /// a payment link in the browser.
  bool get inAppTestPayments;

  /// Whether [venueId] takes bookings through Starlit.
  Future<bool> isPartnerVenue(String venueId);

  /// Reserve the table for a confirmed date (its venue and time). Throws [PartnerFailure].
  Future<TableBooking> reserveTable(String dateId);

  Future<TableBooking> cancelTable(String bookingId);

  /// Start paying for my surprise for [dateId]. Throws [PartnerFailure].
  Future<GiftPayment> payForSurprise(String dateId);

  /// Places to add to a Day Out. Throws [PartnerFailure].
  Future<List<PlaceResult>> searchPlaces(String query, {double? lat, double? lon});
}

class HttpPartnerApi implements PartnerApi {
  HttpPartnerApi({required this.baseUrl, required this.isPartner, http.Client? client, Future<String?> Function()? idToken})
      : _http = client ?? http.Client(),
        _idToken = idToken ?? (() async => FirebaseAuth.instance.currentUser?.getIdToken());

  final String baseUrl;

  /// From the venue's Firestore doc (`partner: true`, set by the backend).
  final Future<bool> Function(String venueId) isPartner;
  final http.Client _http;
  final Future<String?> Function() _idToken;

  @override
  bool get inAppTestPayments => false;

  @override
  Future<bool> isPartnerVenue(String venueId) => isPartner(venueId);

  Future<Map<String, dynamic>> _call(String method, String path, {Object? body, Map<String, String>? query}) async {
    final token = await _idToken();
    if (token == null) throw const PartnerFailure('Please sign in again.');
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final headers = {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
    final http.Response r;
    try {
      r = method == 'GET'
          ? await _http.get(uri, headers: headers)
          : await _http.post(uri, headers: headers, body: jsonEncode(body ?? const {}));
    } catch (_) {
      throw const PartnerFailure("Couldn't reach Starlit. Check your connection and try again.");
    }
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const PartnerFailure('Something went wrong. Please try again.');
    }
    final map = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    if (r.statusCode >= 400) {
      throw PartnerFailure(map['message'] as String? ?? 'Something went wrong. Please try again.');
    }
    return map;
  }

  TableBooking _booking(Map<String, dynamic> m) =>
      TableBooking.fromMap(m) ?? (throw const PartnerFailure('Something went wrong. Please try again.'));

  @override
  Future<TableBooking> reserveTable(String dateId) async => _booking(await _call('POST', '/v1/bookings', body: {'dateId': dateId}));

  @override
  Future<TableBooking> cancelTable(String bookingId) async => _booking(await _call('POST', '/v1/bookings/$bookingId/cancel'));

  @override
  Future<GiftPayment> payForSurprise(String dateId) async {
    final m = await _call('POST', '/v1/gift-payments', body: {'dateId': dateId});
    return GiftPayment.fromMap(m) ?? (throw const PartnerFailure('Something went wrong. Please try again.'));
  }

  @override
  Future<List<PlaceResult>> searchPlaces(String query, {double? lat, double? lon}) async {
    final m = await _call('GET', '/v1/places/search', query: {
      'q': query,
      if (lat != null) 'lat': '$lat',
      if (lon != null) 'lon': '$lon',
    });
    final list = m['places'];
    return list is List<Object?> ? list.map(PlaceResult.fromMap).whereType<PlaceResult>().toList() : const [];
  }
}
