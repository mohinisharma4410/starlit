import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firestore_convert.dart';
import '../domain/chat_models.dart';

/// Messages are written straight to Firestore (instant, works offline);
/// security rules check membership, sender and length. The
/// on_message_created function then updates the pair summary and pushes.
class FirebaseChatRepository implements ChatRepository {
  FirebaseChatRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _messages(String pairId) =>
      _db.collection('chats').doc(pairId).collection('messages');

  @override
  Stream<List<ChatMessage>> watchMessages(String pairId, {int limit = 100}) => _messages(pairId)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => [for (final d in s.docs) ChatMessage.fromMap(d.id, plainDoc(d.data()))]);

  @override
  Future<void> send(String pairId, String senderId, String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (clean.length > maxMessageLength) {
      throw const ChatFailure('Messages can be up to $maxMessageLength characters.');
    }
    try {
      await _messages(pairId).add({
        'senderId': senderId,
        'text': clean,
        'type': 'text',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw ChatFailure(e.code == 'permission-denied'
          ? "This chat isn't available any more."
          : 'Message not sent. Check your connection.');
    }
  }

  @override
  Future<void> markRead(String pairId, String uid) async {
    try {
      await _db.collection('pairs').doc(pairId).update({
        'unread.$uid': 0,
        'readAt.$uid': FieldValue.serverTimestamp(),
      });
    } on FirebaseException {
      // Not critical: the badge clears next time.
    }
  }
}
