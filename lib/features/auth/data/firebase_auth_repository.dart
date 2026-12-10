import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../domain/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, GoogleSignIn? google})
      : _auth = auth ?? FirebaseAuth.instance,
        _google = google ?? GoogleSignIn(scopes: const ['email']);

  final FirebaseAuth _auth;
  final GoogleSignIn _google;

  static AppUser? _map(User? u) => u == null
      ? null
      : AppUser(uid: u.uid, phone: u.phoneNumber, email: u.email, displayName: u.displayName);

  @override
  AppUser? get currentUser => _map(_auth.currentUser);

  @override
  Stream<AppUser?> authStateChanges() => _auth.authStateChanges().map(_map);

  @override
  Future<OtpRequest> sendOtp(String phoneE164, {int? resendToken}) {
    final completer = Completer<OtpRequest>();
    _auth
        .verifyPhoneNumber(
          phoneNumber: phoneE164,
          forceResendingToken: resendToken,
          timeout: const Duration(seconds: 60),
          verificationCompleted: (credential) async {
            // Android instant verification / SMS auto-retrieval.
            try {
              await _auth.signInWithCredential(credential);
              if (!completer.isCompleted) {
                completer.complete(const OtpRequest(verificationId: 'auto', autoVerified: true));
              }
            } on FirebaseAuthException catch (e) {
              if (!completer.isCompleted) completer.completeError(_friendly(e));
            }
          },
          verificationFailed: (e) {
            if (!completer.isCompleted) completer.completeError(_friendly(e));
          },
          codeSent: (verificationId, token) {
            if (!completer.isCompleted) {
              completer.complete(OtpRequest(verificationId: verificationId, resendToken: token));
            }
          },
          codeAutoRetrievalTimeout: (_) {},
        )
        .catchError((Object e) {
      if (!completer.isCompleted) {
        completer.completeError(e is FirebaseAuthException ? _friendly(e) : const AuthFailure('Could not send the code.'));
      }
    });
    return completer.future;
  }

  @override
  Future<void> verifyOtp(OtpRequest request, String code) async {
    if (request.autoVerified) return;
    try {
      final credential = PhoneAuthProvider.credential(verificationId: request.verificationId, smsCode: code.trim());
      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      final account = await _google.signIn();
      if (account == null) throw const AuthFailure('cancelled');
      final tokens = await account.authentication;
      final credential = GoogleAuthProvider.credential(idToken: tokens.idToken, accessToken: tokens.accessToken);
      await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw _friendly(e);
    }
  }

  @override
  Future<void> signOut() async {
    await _google.signOut().catchError((Object _) => null);
    await _auth.signOut();
  }

  static AuthFailure _friendly(FirebaseAuthException e) => AuthFailure(switch (e.code) {
        'invalid-phone-number' => 'That phone number doesn\'t look right.',
        'invalid-verification-code' => 'That code didn\'t match. Try again.',
        'session-expired' || 'code-expired' => 'The code expired. Tap resend.',
        'too-many-requests' => 'Too many attempts. Please wait a bit and try again.',
        'network-request-failed' => 'No internet connection.',
        'account-exists-with-different-credential' => 'This email already uses another sign-in method.',
        _ => 'Something went wrong (${e.code}). Please try again.',
      });
}
