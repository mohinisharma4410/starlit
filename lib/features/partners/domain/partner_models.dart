import '../../matches/domain/feed_models.dart' show asStringMap;

/// "₹500" / "₹1,649.50" from paise.
String paiseToRupees(int paise) {
  final r = paise ~/ 100, p = paise % 100;
  final s = r.toString();
  String grouped;
  if (s.length <= 3) {
    grouped = s;
  } else {
    var head = s.substring(0, s.length - 3);
    final tail = s.substring(s.length - 3);
    final groups = <String>[];
    while (head.length > 2) {
      groups.insert(0, head.substring(head.length - 2));
      head = head.substring(0, head.length - 2);
    }
    grouped = [if (head.isNotEmpty) head, ...groups, tail].join(',');
  }
  return '₹$grouped${p == 0 ? '' : '.${p.toString().padLeft(2, '0')}'}';
}

/// A table at a partner venue for a date (backend: bookings).
class TableBooking {
  const TableBooking({
    required this.id,
    required this.status,
    this.depositPaise = 0,
    this.payUrl,
    this.qrUrl,
    this.refundPaise = 0,
    this.venueConfirms = false,
  });

  final String id;

  /// held (deposit due) | requested (venue to confirm) | confirmed | checked_in |
  /// declined | cancelled | expired | no_show
  final String status;
  final int depositPaise;
  final String? payUrl;
  final String? qrUrl;
  final int refundPaise;
  final bool venueConfirms;

  bool get isLive => const ['held', 'requested', 'confirmed', 'checked_in'].contains(status);
  bool get canCancel => const ['held', 'requested', 'confirmed'].contains(status);

  TableBooking copyWith({String? status, String? qrUrl, int? refundPaise, bool clearPayUrl = false}) => TableBooking(
        id: id,
        status: status ?? this.status,
        depositPaise: depositPaise,
        payUrl: clearPayUrl ? null : payUrl,
        qrUrl: qrUrl ?? this.qrUrl,
        refundPaise: refundPaise ?? this.refundPaise,
        venueConfirms: venueConfirms,
      );

  static TableBooking? fromMap(Object? raw) {
    final m = asStringMap(raw);
    final id = m['id'];
    if (id is! String || id.isEmpty) return null;
    return TableBooking(
      id: id,
      status: m['status'] as String? ?? 'held',
      depositPaise: (m['depositPaise'] as num?)?.toInt() ?? 0,
      payUrl: m['payUrl'] as String?,
      qrUrl: m['qrUrl'] as String?,
      refundPaise: (m['refundPaise'] as num?)?.toInt() ?? 0,
      venueConfirms: m['venueConfirms'] == true,
    );
  }
}

/// Payment for a flowers & chocolates surprise (backend: gift payments).
class GiftPayment {
  const GiftPayment({required this.status, required this.amountPaise, this.payUrl, this.refundedPaise = 0});

  final String status; // pending | paid | cancelled | failed
  final int amountPaise;
  final String? payUrl;
  final int refundedPaise;

  bool get isPaid => status == 'paid';

  static GiftPayment? fromMap(Object? raw) {
    final m = asStringMap(raw);
    final status = m['status'];
    if (status is! String) return null;
    return GiftPayment(
      status: status,
      amountPaise: (m['amountPaise'] as num?)?.toInt() ?? 0,
      payUrl: m['payUrl'] as String?,
      refundedPaise: (m['refundedPaise'] as num?)?.toInt() ?? 0,
    );
  }
}

/// A place from search (Google Places with the backend; the samples in demo mode).
class PlaceResult {
  const PlaceResult({required this.name, required this.address, required this.lat, required this.lon, this.placeId});

  final String? placeId;
  final String name;
  final String address;
  final double lat;
  final double lon;

  static PlaceResult? fromMap(Object? raw) {
    final m = asStringMap(raw);
    final lat = m['lat'], lon = m['lon'];
    if (lat is! num || lon is! num) return null;
    return PlaceResult(
      placeId: m['placeId'] as String?,
      name: m['name'] as String? ?? '',
      address: m['address'] as String? ?? '',
      lat: lat.toDouble(),
      lon: lon.toDouble(),
    );
  }
}

class PartnerFailure implements Exception {
  const PartnerFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What a cancellation gives back (same rule as the backend): 24 h or more
/// before the table: everything; 2 h or more: half; later: nothing. Before the
/// venue has confirmed: everything.
int refundOnCancel(TableBooking b, DateTime slot, DateTime now) {
  if (b.status == 'held') return 0;
  if (b.status == 'requested') return b.depositPaise;
  final hours = slot.difference(now).inSeconds / 3600;
  if (hours >= 24) return b.depositPaise;
  if (hours >= 2) return b.depositPaise ~/ 2;
  return 0;
}
