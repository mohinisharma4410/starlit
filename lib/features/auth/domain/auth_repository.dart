class AppUser {
  const AppUser({required this.uid, this.phone, this.email, this.displayName});
  final String uid;
  final String? phone;
  final String? email;
  final String? displayName;
}

/// Returned by [AuthRepository.sendOtp]. On Android, Firebase can verify the
/// SMS automatically; then [autoVerified] is true and the user is already in.
class OtpRequest {
  const OtpRequest({required this.verificationId, this.resendToken, this.autoVerified = false});
  final String verificationId;
  final int? resendToken;
  final bool autoVerified;
}

/// A user-facing auth error. [message] is safe to show as-is.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// Emits the current user immediately, then on every change.
  Stream<AppUser?> authStateChanges();

  AppUser? get currentUser;

  /// [phoneE164] like "+919876543210".
  Future<OtpRequest> sendOtp(String phoneE164, {int? resendToken});

  Future<void> verifyOtp(OtpRequest request, String code);

  /// Throws [AuthFailure] with message 'cancelled' if the user backs out.
  Future<void> signInWithGoogle();

  Future<void> signOut();
}
