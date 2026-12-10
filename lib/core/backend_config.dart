/// The partner backend (Phase 8: table bookings, payments, place search).
///
///   flutter run --dart-define=STARLIT_API=https://api.starlit.app
///
/// Empty (the default): with Firebase, those features are hidden; in demo
/// mode they're simulated in the app.
const partnerApiUrl = String.fromEnvironment('STARLIT_API');
