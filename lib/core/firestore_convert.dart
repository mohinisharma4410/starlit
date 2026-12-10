import 'package:cloud_firestore/cloud_firestore.dart';

/// Replaces Firestore Timestamps with DateTime (recursively), so models stay
/// free of Firestore types and are easy to test.
Object? plainFirestore(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is Map<Object?, Object?>) return v.map((k, x) => MapEntry('$k', plainFirestore(x)));
  if (v is List<Object?>) return v.map(plainFirestore).toList();
  return v;
}

Map<String, dynamic> plainDoc(Map<String, dynamic>? data) =>
    data == null ? <String, dynamic>{} : (plainFirestore(data) as Map<String, Object?>);
