import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_colors.dart';
import '../../../shared/widgets/decor.dart';
import '../application/auth_providers.dart';
import '../data/demo_auth_repository.dart';
import '../domain/auth_repository.dart';

class _Country {
  const _Country(this.code, this.flag, this.digits);
  final String code;
  final String flag;
  final int digits; // expected local number length (0 = any 6–12)
}

const _countries = [
  _Country('+91', '🇮🇳', 10),
  _Country('+1', '🇺🇸', 10),
  _Country('+44', '🇬🇧', 0),
  _Country('+971', '🇦🇪', 0),
  _Country('+65', '🇸🇬', 8),
  _Country('+61', '🇦🇺', 0),
];

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  _Country _country = _countries.first;
  OtpRequest? _request;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _e164 => '${_country.code}${_phone.text.replaceAll(RegExp(r'\D'), '')}';

  bool get _phoneValid {
    final n = _phone.text.replaceAll(RegExp(r'\D'), '').length;
    return _country.digits == 0 ? (n >= 6 && n <= 12) : n == _country.digits;
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthFailure catch (e) {
      if (e.message != 'cancelled' && mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode({bool resend = false}) => _run(() async {
        final req = await ref.read(authRepositoryProvider).sendOtp(
              _e164,
              resendToken: resend ? _request?.resendToken : null,
            );
        if (!mounted || req.autoVerified) return; // router moves on by itself
        setState(() => _request = req);
        _startResendTimer();
      });

  Future<void> _verify() => _run(() => ref.read(authRepositoryProvider).verifyOtp(_request!, _code.text));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final demo = !ref.watch(firebaseReadyProvider);

    return Scaffold(
      body: StarlitBackdrop(
        seed: 11,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Gap.page, 28, Gap.page, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Brand(),
                    const SizedBox(height: 28),
                    SoftCard(
                      padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (demo)
                            Container(
                              margin: const EdgeInsets.only(bottom: 18),
                              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                              decoration: BoxDecoration(
                                color: AppColors.sageMist,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(Icons.science_outlined, size: 18, color: AppColors.forest),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Demo mode: any number works, and the code is ${DemoAuthRepository.demoOtp}. '
                                      'Tap "Try the demo account" for one that already has matches, chats, dates and a Day Out.',
                                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.ink),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (_request == null) ..._phoneStep(theme) else ..._codeStep(theme),
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                _error!,
                                key: const Key('login-error'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('or', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        backgroundColor: AppColors.paper.withValues(alpha: 0.7),
                      ),
                      onPressed: _busy ? null : () => _run(ref.read(authRepositoryProvider).signInWithGoogle),
                      icon: const Icon(Icons.g_mobiledata_rounded, size: 30),
                      label: const Text('Continue with Google'),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('18+ only. By continuing you agree to our',
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        TextButton(
                          key: const Key('login-terms'),
                          onPressed: () => context.push('/legal/terms'),
                          child: const Text('Terms'),
                        ),
                        Text('and', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        TextButton(
                          key: const Key('login-privacy'),
                          onPressed: () => context.push('/legal/privacy'),
                          child: const Text('Privacy policy'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _phoneStep(ThemeData theme) => [
        Text('Your phone number', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text("We'll text you a 6-digit code. No passwords to remember.",
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownMenu<_Country>(
              width: 116,
              initialSelection: _country,
              dropdownMenuEntries: [
                for (final c in _countries) DropdownMenuEntry(value: c, label: '${c.flag} ${c.code}'),
              ],
              onSelected: (c) => setState(() => _country = c ?? _country),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const Key('phone-field'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
                style: theme.textTheme.titleMedium?.copyWith(letterSpacing: 1.2),
                decoration: const InputDecoration(hintText: '98765 43210'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _phoneValid && !_busy ? _sendCode() : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('send-code'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: _phoneValid && !_busy ? () => _sendCode() : null,
          child: _busy ? const _Spinner() : const Text('Send code'),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          key: const Key('use-demo-account'),
          onPressed: _busy ? null : _useDemoAccount,
          icon: const Icon(Icons.auto_awesome_outlined, size: 18),
          label: const Text('Try the demo account (+91 99999 00001)'),
        ),
      ];

  /// Fills in the demo account's number and sends the code. In demo mode the
  /// account is set up in the app; with Firebase, run
  /// tools/seed/seed_demo_accounts.py and add the number as a test number.
  void _useDemoAccount() {
    setState(() {
      _country = _countries.firstWhere((c) => c.code == '+91', orElse: () => _countries.first);
      _phone.text = DemoAuthRepository.showcasePhone.substring(3);
    });
    _sendCode();
  }

  bool get _isDemoAccount =>
      _e164 == DemoAuthRepository.showcasePhone || _e164 == '+919999900002';

  List<Widget> _codeStep(ThemeData theme) => [
        Text('Enter the code', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Sent to $_e164', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        if (_isDemoAccount)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('fill-demo-code'),
              onPressed: _busy
                  ? null
                  : () {
                      setState(() => _code.text = DemoAuthRepository.demoOtp);
                      _verify();
                    },
              child: const Text('Demo account: use code 123456'),
            ),
          ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('otp-field'),
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          style: theme.textTheme.headlineMedium?.copyWith(letterSpacing: 14),
          decoration: const InputDecoration(hintText: '••••••'),
          onChanged: (v) {
            setState(() {});
            if (v.length == 6 && !_busy) _verify();
          },
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('verify-code'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: _code.text.length == 6 && !_busy ? _verify : null,
          child: _busy ? const _Spinner() : const Text('Verify'),
        ),
        const SizedBox(height: 8),
        // Wrap, not Row: on narrow phones the two buttons don't fit side by side.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                        _request = null;
                        _code.clear();
                        _error = null;
                      }),
              child: const Text('Change number'),
            ),
            TextButton(
              onPressed: _resendIn > 0 || _busy ? null : () => _sendCode(resend: true),
              child: Text(_resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend code'),
            ),
          ],
        ),
      ];
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5));
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [AppColors.paper, Color(0x00FFFDF9)]),
          ),
          child: const StarEmblem(size: 92),
        ),
        const SizedBox(height: 6),
        Text('Starlit', style: theme.textTheme.displayMedium),
        const SizedBox(height: 8),
        Text(
          'Matches written in the stars.\nDates planned for you.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            PillTag(text: 'Kundli-matched', icon: Icons.auto_awesome_rounded, dense: true),
            PillTag(text: 'Dates planned', icon: Icons.local_cafe_rounded, background: AppColors.sageMist, dense: true),
            PillTag(text: 'Verified people', icon: Icons.verified_rounded, background: AppColors.blush, dense: true),
          ],
        ),
      ],
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: StarlitBackdrop(seed: 11, child: Center(child: _Brand())),
      );
}
