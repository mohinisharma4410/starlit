import 'dart:async';

import '../domain/auth_repository.dart';

/// In-memory auth used until Firebase is configured, and in tests.
/// Any phone number works; the OTP is always [demoOtp]. [showcasePhone] signs
/// in to a ready-made account (matches, chats, dates, Day Out) that
/// [beforeSignIn] sets up.
class DemoAuthRepository implements AuthRepository {
  DemoAuthRepository({AppUser? signedInAs, this.beforeSignIn}) : _current = signedInAs;

  static const demoOtp = '123456';
  static const demoUid = 'demo-user';

  /// The demo account. Same number and code as the Firebase demo account
  /// (tools/seed/seed_demo_accounts.py), so testers need to know only one.
  static const showcasePhone = '+919999900001';
  static const showcaseUid = 'demo_asha';

  /// Runs before the user is signed in, so their data is ready on the first screen.
  final Future<void> Function(AppUser user)? beforeSignIn;

  AppUser? _current;
  final _changes = StreamController<AppUser?>.broadcast();

  @override
  AppUser? get currentUser => _current;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _current;
    yield* _changes.stream;
  }

  void _set(AppUser? user) {
    _current = user;
    _changes.add(user);
  }

  @override
  Future<OtpRequest> sendOtp(String phoneE164, {int? resendToken}) async {
    if (!RegExp(r'^\+\d{8,15}$').hasMatch(phoneE164)) {
      throw const AuthFailure('That phone number doesn\'t look right.');
    }
    return OtpRequest(verificationId: 'demo:$phoneE164');
  }

  @override
  Future<void> verifyOtp(OtpRequest request, String code) async {
    if (code.trim() != demoOtp) {
      throw const AuthFailure('That code didn\'t match. In demo mode it\'s 123456.');
    }
    final phone = request.verificationId.replaceFirst('demo:', '');
    final user = AppUser(uid: phone == showcasePhone ? showcaseUid : demoUid, phone: phone);
    await beforeSignIn?.call(user);
    _set(user);
  }

  @override
  Future<void> signInWithGoogle() async {
    _set(const AppUser(uid: demoUid, email: 'demo@starlit.app', displayName: 'Demo User'));
  }

  @override
  Future<void> signOut() async => _set(null);
}
