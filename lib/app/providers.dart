import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True once Firebase.initializeApp succeeded. Overridden in main.dart.
final firebaseReadyProvider = Provider<bool>((ref) => false);
