import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:starlit/features/chat/data/demo_chat_repository.dart';
import 'package:starlit/features/chat/domain/chat_models.dart';
import 'package:starlit/features/matches/data/demo_feed_repository.dart';
import 'package:starlit/features/matches/domain/feed_models.dart';
import 'package:starlit/features/planner/domain/venue.dart';
import 'package:starlit/features/profile/data/demo_profile_data.dart';
import 'package:starlit/features/profile/domain/user_profile.dart';
import 'package:starlit/features/safety/data/demo_safety_repository.dart';
import 'package:starlit/features/safety/domain/safety_models.dart';
import 'package:starlit/features/safety/domain/text_check.dart';
import 'package:starlit/features/safety/presentation/legal_screen.dart';

const _me = UserProfile(uid: 'me', name: 'Asha', gender: 'woman', interestedIn: ['men'], kundliReady: true);

void main() {
  group('chat text check (same answers as functions/safety/moderation.py)', () {
    final fx = jsonDecode(File('test/fixtures/text_check_vectors.json').readAsStringSync()) as Map<String, dynamic>;
    final cases = (fx['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

    test('${cases.length} Python vectors', () {
      for (final c in cases) {
        final got = checkText(c['text'] as String);
        expect(got.action.name, c['action'], reason: c['text'] as String);
        expect(got.reasons, (c['reasons'] as List<dynamic>).cast<String>(), reason: c['text'] as String);
      }
    });

    test('nudges for the sender, tips for the reader', () {
      expect(senderNudge(checkText('hey there')), isNull);
      expect(senderNudge(checkText('you b1tch')), contains("won't be delivered"));
      expect(senderNudge(checkText('pay me at asha@ybl')), contains('money'));
      expect(senderNudge(checkText('call 9876543210')), contains('Send anyway'));
      expect(readerTip(const ['upi']), contains('Never send money'));
      expect(readerTip(const ['link']), contains('OTP'));
      expect(readerTip(const []), isNull);
    });
  });

  test('phone numbers and the share-my-date message', () {
    expect(normalisePhone('98765 43210'), '+919876543210');
    expect(normalisePhone('+91-98765-43210'), '+919876543210');
    expect(normalisePhone('919876543210'), '+919876543210');
    expect(normalisePhone('+447700900123'), '+447700900123');
    expect(normalisePhone('12345'), isNull);
    final msg = shareDateMessage(
      myName: 'Asha',
      matchName: 'Karan',
      venueName: 'Bean & Bloom',
      venueArea: 'Indiranagar',
      when: 'Sat 14 Dec, 7:30 PM',
    );
    expect(msg, contains('With: Karan'));
    expect(msg, contains('Where: Bean & Bloom, Indiranagar'));
    expect(msg, endsWith('– Asha'));
  });

  test('first dates: public places only, partner venues when switched on', () {
    Venue v({bool public = true, bool partner = false}) => Venue.fromMap('x', {'name': 'X', 'public': public, 'partner': partner});
    expect(v().public, isTrue);
    expect(Venue.fromMap('y', const {'name': 'Y'}).public, isTrue, reason: 'public unless marked otherwise');
    expect(firstDateAllowed(v(), partnerOnly: false), isTrue);
    expect(firstDateAllowed(v(public: false), partnerOnly: false), isFalse);
    expect(firstDateAllowed(v(), partnerOnly: true), isFalse);
    expect(firstDateAllowed(v(partner: true), partnerOnly: true), isTrue);
  });

  test('server fields: verified, closed, moderation', () {
    final pair = MatchPair.fromMap(
      'a_b',
      const {
        'users': ['a', 'b'],
        'closed': true,
        'people': {
          'b': {'name': 'Ravi', 'verified': true},
        },
      },
      'a',
    );
    expect(pair.closed, isTrue);
    expect(pair.otherVerified, isTrue);
    expect(FeedCandidate.fromMap(const {'uid': 'x', 'verified': true}).verified, isTrue);
    final m = ChatMessage.fromMap('m', const {
      'senderId': 'b',
      'text': '',
      'hidden': true,
      'moderation': {
        'action': 'hide',
        'reasons': ['abuse'],
      },
    });
    expect(m.hidden, isTrue);
    expect(m.flags, ['abuse']);
    expect(UserProfile.fromMap('u', const {'verified': true}).verified, isTrue);
    expect(_me.toMap().containsKey('verified'), isFalse, reason: 'server-owned, never written by the app');
    final v = Verification.fromMap({'status': 'rejected', 'reason': 'blurry', 'reviewedAt': DateTime(2026, 12, 1, 10)});
    expect(v.status, VerificationStatus.rejected);
    expect(v.retryAt, DateTime(2026, 12, 1, 11));
  });

  test('legal documents: simple Markdown blocks', () {
    final blocks = markdownBlocks('# Title\n\nSome **bold**\ntext.\n\n## Part\n- one\n- two\n');
    expect(blocks.map((b) => b.kind), ['h1', 'p', 'h2', 'li', 'li']);
    expect(blocks[1].text, 'Some bold text.');
    for (final doc in LegalDoc.values) {
      final md = File(doc.asset).readAsStringSync();
      expect(markdownBlocks(md).first.kind, 'h1', reason: doc.asset);
    }
  });

  group('demo safety (plays the server)', () {
    late DemoFeedRepository feed;
    late DemoProfileRepository profiles;
    late DemoSafetyRepository safety;
    late DemoChatRepository chat;

    setUp(() {
      feed = DemoFeedRepository();
      profiles = DemoProfileRepository(seed: _me, seedBirth: BirthDetails(date: DateTime(1999, 3, 14)));
      safety = DemoSafetyRepository(uid: 'me', pairs: feed.pairs, profiles: profiles, reviewDelay: null);
      chat = DemoChatRepository(feed.pairs, replyDelay: null);
    });

    test('blocking ends the chat and removes them from the feed', () async {
      expect((await feed.loadFeed(_me)).candidates.map((c) => c.uid), contains('m6'));
      await safety.block('m6');
      expect((await feed.loadFeed(_me)).candidates.map((c) => c.uid), isNot(contains('m6')));

      final pairId = feed.seedMatch('m4');
      await safety.block('m4');
      expect(feed.pairs.byId(pairId)!.closed, isTrue);
      await expectLater(chat.send(pairId, 'me', 'hello?'), throwsA(isA<ChatFailure>()));
      expect((await safety.watchBlocked('me').first).map((b) => b.name), ['Ishaan', 'Aditya']);

      await safety.unblock('m4');
      expect((await safety.watchBlocked('me').first).map((b) => b.uid), ['m6']);
      expect(feed.pairs.byId(pairId)!.closed, isTrue, reason: 'the old chat stays closed');
    });

    test('a report blocks too, unless they choose not to', () async {
      await safety.report('m2', ReportReason.scam, details: 'asked for UPI', block: false);
      expect(safety.reports.single.reason, ReportReason.scam);
      expect(await safety.watchBlocked('me').first, isEmpty);
      await safety.report('m3', ReportReason.harassment, context: const ReportContext(screen: 'feed'));
      expect((await safety.watchBlocked('me').first).map((b) => b.uid), ['m3']);
      expect(safety.reports.last.context, {'screen': 'feed'});
    });

    test('hurtful messages are kept from the other person; risky ones carry a tip', () async {
      final pairId = feed.seedMatch('m4');
      await chat.send(pairId, 'me', 'you b1tch');
      await chat.send(pairId, 'me', 'my upi is asha@ybl');
      final msgs = await chat.watchMessages(pairId).first;
      expect(msgs.last.hidden, isTrue);
      expect(msgs.first.flags, ['upi']);
      expect(feed.pairs.byId(pairId)!.lastMessage, 'my upi is asha@ybl', reason: 'hidden ones never reach the preview');
    });

    test('selfie verification: start, upload, submit, approved', () async {
      final req = await safety.startVerification();
      expect(req.uploadPath, 'verifications/me/${req.requestId}.jpg');
      await expectLater(safety.submitVerification(req.requestId), throwsA(isA<SafetyFailure>()));
      await safety.uploadSelfie(req.uploadPath, Uint8List.fromList([1, 2, 3]));
      await safety.submitVerification(req.requestId);
      expect((await safety.watchVerification('me').first).status, VerificationStatus.pending);
      safety.approve();
      expect((await safety.watchVerification('me').first).status, VerificationStatus.approved);
      expect((await profiles.getProfile('me'))!.verified, isTrue);
      expect((await safety.watchNotices('me').first).first.kind, 'verification');
      await expectLater(safety.startVerification(), throwsA(isA<SafetyFailure>()));
    });

    test('your data: export, delete birth details, delete account', () async {
      feed.seedMatch('m5');
      final out = await safety.exportMyData();
      expect((out['profile'] as Map<String, dynamic>)['name'], 'Asha');
      expect(out['birthDetails'], isNotNull);
      expect(out['matches'], [
        {'with': 'Karan', 'closed': false},
      ]);
      expect(jsonEncode(out), isNotEmpty, reason: 'JSON-ready');

      await safety.deleteBirthData();
      expect(await profiles.getBirth('me'), isNull);
      expect((await profiles.getProfile('me'))!.kundliReady, isFalse);

      await expectLater(safety.deleteAccount('delete'), throwsA(isA<SafetyFailure>()));
      await safety.deleteAccount('DELETE');
      expect(await profiles.getProfile('me'), isNull);
    });

    test('trusted contact needs a real number', () async {
      await expectLater(
        safety.saveTrustedContact('me', const TrustedContact(name: 'Priya', phone: '123')),
        throwsA(isA<SafetyFailure>()),
      );
      await safety.saveTrustedContact('me', const TrustedContact(name: 'Priya', phone: '+919876543210'));
      expect((await safety.getTrustedContact('me'))!.name, 'Priya');
    });
  });
}
