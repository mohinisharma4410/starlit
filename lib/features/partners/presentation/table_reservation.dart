import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../planner/domain/date_plan.dart';
import '../../shop/domain/shop_models.dart';
import '../application/partner_providers.dart';
import '../data/demo_partner_api.dart';
import '../data/partner_api.dart';
import '../domain/partner_models.dart';

/// Pay: a Razorpay page in the browser (status comes back by itself through
/// Firestore), or the in-app test sheet in demo mode.
Future<void> openPayment(
  BuildContext context, {
  required String what,
  required int amountPaise,
  String? payUrl,
  required Future<void> Function() onTestPay,
}) async {
  if (payUrl != null) {
    final ok = await launchUrl(Uri.parse(payUrl), mode: LaunchMode.externalApplication);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? 'Finish paying in your browser. This updates by itself.' : "Couldn't open the payment page."),
    ));
    return;
  }
  final pay = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Chip(label: Text('TEST MODE · no real money')),
            const SizedBox(height: 8),
            Text(paiseToRupees(amountPaise), style: Theme.of(context).textTheme.headlineMedium),
            Text(what, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('test-pay'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text('Pay ${paiseToRupees(amountPaise)}'),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          ],
        ),
      ),
    ),
  );
  if (pay == true) await onTestPay();
}

Future<void> showCheckInQr(BuildContext context, DatePlan d, TableBooking b, PartnerApi api) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Your table at ${d.venueName}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              color: Colors.white,
              child: QrImageView(key: const Key('checkin-qr'), data: b.qrUrl ?? b.id, size: 220),
            ),
            const SizedBox(height: 12),
            const Text(
              'Show this at the venue. When they scan it you\'re checked in, and it counts as both of you saying you met.',
              textAlign: TextAlign.center,
            ),
            if (api is DemoPartnerApi) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('demo-venue-scan'),
                onPressed: () async {
                  Navigator.of(context).pop();
                  await api.venueScansQr(d.id);
                },
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Demo: the venue scans it'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The table part of a date card: reserve, pay the deposit, show the QR, cancel.
class TableReservation extends ConsumerStatefulWidget {
  const TableReservation({super.key, required this.date});

  final DatePlan date;

  @override
  ConsumerState<TableReservation> createState() => _TableReservationState();
}

class _TableReservationState extends ConsumerState<TableReservation> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } on PartnerFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pay(PartnerApi api, TableBooking b) => openPayment(
        context,
        what: 'Table deposit at ${widget.date.venueName}. It comes off your bill.',
        amountPaise: b.depositPaise,
        payUrl: b.payUrl,
        onTestPay: () async {
          if (api is DemoPartnerApi) await api.completeTestDeposit(widget.date.id);
        },
      );

  Future<void> _reserve(PartnerApi api) => _run(() async {
        final b = await api.reserveTable(widget.date.id);
        if (b.status == 'held' && b.depositPaise > 0 && mounted) await _pay(api, b);
      });

  Future<void> _cancel(PartnerApi api, TableBooking b) async {
    final refund = refundOnCancel(b, widget.date.slot, DateTime.now());
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel the table?'),
        content: Text(b.status == 'held'
            ? 'Nothing has been paid yet.'
            : (refund > 0 ? '${paiseToRupees(refund)} comes back to you.' : 'It\'s too close to the time for a refund.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
          FilledButton(
            key: const Key('confirm-cancel-table'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel table'),
          ),
        ],
      ),
    );
    if (ok == true) await _run(() async => api.cancelTable(b.id));
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(partnerApiProvider);
    if (api == null) return const SizedBox.shrink();
    final d = widget.date;
    final b = d.tableBooking;
    final now = DateTime.now();
    final theme = Theme.of(context);
    final partner = ref.watch(isPartnerVenueProvider(d.venueId)).valueOrNull ?? false;

    Widget line(String text, {Key? key}) =>
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(text, key: key, style: theme.textTheme.bodySmall));

    if (b != null && b.isLive) {
      switch (b.status) {
        case 'held':
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line('Table held for you. Pay the ${paiseToRupees(b.depositPaise)} deposit to confirm it (it comes off your bill).'),
              Wrap(spacing: 8, children: [
                FilledButton(
                  key: const Key('pay-deposit'),
                  onPressed: _busy ? null : () => _pay(api, b),
                  child: Text('Pay ${paiseToRupees(b.depositPaise)}'),
                ),
                TextButton(onPressed: _busy ? null : () => _cancel(api, b), child: const Text('Not now')),
              ]),
            ],
          );
        case 'requested':
          return line('Deposit paid. Waiting for ${d.venueName} to confirm your table.', key: const Key('table-requested'));
        case 'checked_in':
          return line('Checked in at ${d.venueName} ✓', key: const Key('table-checked-in'));
        default: // confirmed
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  key: const Key('table-reserved'),
                  avatar: const Icon(Icons.event_seat_rounded, size: 18, color: AppColors.forest),
                  label: Text('Table reserved${b.depositPaise > 0 ? ' · ${paiseToRupees(b.depositPaise)} paid' : ''}'),
                ),
                OutlinedButton.icon(
                  key: const Key('show-qr'),
                  onPressed: () => showCheckInQr(context, d, b, api),
                  icon: const Icon(Icons.qr_code_rounded, size: 18),
                  label: const Text('Check-in QR'),
                ),
                TextButton(
                  key: const Key('cancel-table'),
                  onPressed: _busy || !d.isUpcoming(now) ? null : () => _cancel(api, b),
                  child: const Text('Cancel table'),
                ),
              ],
            ),
          );
      }
    }

    final ended = b == null
        ? null
        : switch (b.status) {
            'declined' => '${d.venueName} couldn\'t take the booking${b.refundPaise > 0 ? ' · ${paiseToRupees(b.refundPaise)} refunded' : ''}.',
            'cancelled' => 'Table cancelled${b.refundPaise > 0 ? ' · ${paiseToRupees(b.refundPaise)} refunded' : ''}.',
            'expired' => 'The table hold ran out before the deposit was paid.',
            _ => null,
          };
    if (!partner || !d.isConfirmed(now)) return ended == null ? const SizedBox.shrink() : line(ended);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ended != null) line(ended),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton.tonalIcon(
            key: const Key('reserve-table'),
            onPressed: _busy ? null : () => _reserve(api),
            icon: const Icon(Icons.table_restaurant_rounded, size: 18),
            label: Text(_busy ? 'Reserving…' : 'Reserve a table'),
          ),
        ),
      ],
    );
  }
}

/// "Pay ₹1,649" for a surprise, or "Paid ✓".
class SurprisePayButton extends ConsumerStatefulWidget {
  const SurprisePayButton({super.key, required this.date, required this.surprise, required this.me});

  final DatePlan date;
  final Surprise surprise;
  final String me;

  @override
  ConsumerState<SurprisePayButton> createState() => _SurprisePayButtonState();
}

class _SurprisePayButtonState extends ConsumerState<SurprisePayButton> {
  bool _busy = false;

  Future<void> _pay(PartnerApi api) async {
    setState(() => _busy = true);
    try {
      final p = await api.payForSurprise(widget.date.id);
      if (!mounted || p.isPaid) return;
      await openPayment(
        context,
        what: 'Flowers & chocolates for your date with ${widget.date.otherName(widget.me)}',
        amountPaise: p.amountPaise,
        payUrl: p.payUrl,
        onTestPay: () async {
          if (api is DemoPartnerApi) await api.completeTestGiftPayment(widget.date.id);
        },
      );
    } on PartnerFailure catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(partnerApiProvider);
    if (api == null) return const SizedBox.shrink();
    final payment = widget.surprise.payment;
    if (payment?.isPaid ?? false) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Paid ✓', key: const Key('surprise-paid'), style: Theme.of(context).textTheme.labelLarge),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('pay-surprise'),
        onPressed: _busy ? null : () => _pay(api),
        icon: const Icon(Icons.payments_outlined, size: 18),
        label: Text('Pay ${paiseToRupees(widget.surprise.total * 100)}'),
      ),
    );
  }
}
