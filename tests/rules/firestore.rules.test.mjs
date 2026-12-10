// Firestore security rules tests (Firebase emulator).
//   cd tests/rules && npm install && npm test
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';

import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  addDoc, collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where,
} from 'firebase/firestore';

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-starlit',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(async () => env?.cleanup());
beforeEach(async () => env.clearFirestore());

const as = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).firestore();
const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

const profile = {
  name: 'Asha', gender: 'woman', interestedIn: ['men'], bio: '', photos: [], age: 27,
  foodPrefs: {}, datePrefs: {}, littleThings: {}, maxDistanceKm: 25, ageMin: 24, ageMax: 32,
  onboardingStep: 0, onboardingComplete: false,
};

describe('users/{uid}', () => {
  test('owner can create and update a valid profile', async () => {
    await assertSucceeds(setDoc(doc(as('asha'), 'users/asha'), profile));
    await assertSucceeds(updateDoc(doc(as('asha'), 'users/asha'), { bio: 'Hello' }));
  });

  test('signed-in users can read profiles; signed-out cannot', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha'), profile));
    await assertSucceeds(getDoc(doc(as('rohan'), 'users/asha')));
    await assertFails(getDoc(doc(as(null), 'users/asha')));
  });

  test('nobody can write someone else\'s profile', async () => {
    await assertFails(setDoc(doc(as('rohan'), 'users/asha'), profile));
  });

  test('clients cannot set kundliReady, on create or update', async () => {
    await assertFails(setDoc(doc(as('asha'), 'users/asha'), { ...profile, kundliReady: true }));
    await seed((db) => setDoc(doc(db, 'users/asha'), { ...profile, kundliReady: false }));
    await assertFails(updateDoc(doc(as('asha'), 'users/asha'), { kundliReady: true }));
    // ...but other fields can change while the server-set field is present
    await assertSucceeds(updateDoc(doc(as('asha'), 'users/asha'), { bio: 'Still me' }));
  });

  test('validation: unknown fields, under-18, long bio, too many photos', async () => {
    const ref = doc(as('asha'), 'users/asha');
    await assertFails(setDoc(ref, { ...profile, isAdmin: true }));
    await assertFails(setDoc(ref, { ...profile, age: 17 }));
    await assertFails(setDoc(ref, { ...profile, bio: 'x'.repeat(301) }));
    await assertFails(setDoc(ref, { ...profile, photos: ['1', '2', '3', '4', '5', '6', '7'] }));
    await assertFails(setDoc(ref, { ...profile, gender: 'robot' }));
  });

  test('profiles cannot be deleted from the client', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha'), profile));
    await assertFails(deleteDoc(doc(as('asha'), 'users/asha')));
  });
});

describe('users/{uid}/private/*', () => {
  const birth = { year: 1998, month: 5, day: 20, hour: 6, minute: 45, timeUnknown: false, place: {} };

  test('birth details: encrypted by the server, nobody reads or writes them from the app (Phase 9)', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha/private/birth'), { v: 1, ct: 'x', nonce: 'y', bdayTag: 'z' }));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/birth'), birth));
    await assertFails(getDoc(doc(as('asha'), 'users/asha/private/birth')));
    await assertFails(getDoc(doc(as('rohan'), 'users/asha/private/birth')));
  });

  test('stars summary: owner can read, nobody can write', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha/private/stars'), { moonSign: 'Cancer' }));
    await assertSucceeds(getDoc(doc(as('asha'), 'users/asha/private/stars')));
    await assertFails(getDoc(doc(as('rohan'), 'users/asha/private/stars')));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/stars'), { moonSign: 'Leo' }));
  });

  test('kundli internals: nobody, not even the owner', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha/private/kundli'), { nakshatra: 8 }));
    await assertFails(getDoc(doc(as('asha'), 'users/asha/private/kundli')));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/kundli'), { nakshatra: 1 }));
  });
});

describe('swipes and pairs', () => {
  test('swipes: readable by the swiper, written only by the server', async () => {
    await seed((db) => setDoc(doc(db, 'swipes/asha/outgoing/rohan'), { action: 'like' }));
    await assertSucceeds(getDoc(doc(as('asha'), 'swipes/asha/outgoing/rohan')));
    await assertFails(getDoc(doc(as('rohan'), 'swipes/asha/outgoing/rohan')));
    await assertFails(setDoc(doc(as('asha'), 'swipes/asha/outgoing/kabir'), { action: 'like' }));
  });

  test('pairs: members can read and list their own; others cannot; nobody writes', async () => {
    await seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), { users: ['asha', 'rohan'], createdAt: new Date() }));
    await assertSucceeds(getDoc(doc(as('asha'), 'pairs/asha_rohan')));
    await assertFails(getDoc(doc(as('kabir'), 'pairs/asha_rohan')));
    await assertSucceeds(getDocs(query(collection(as('rohan'), 'pairs'), where('users', 'array-contains', 'rohan'))));
    await assertFails(getDocs(collection(as('rohan'), 'pairs')));
    await assertFails(setDoc(doc(as('asha'), 'pairs/asha_kabir'), { users: ['asha', 'kabir'] }));
  });

  test('blocks: your own list is readable, nobody writes it; anything unknown is closed', async () => {
    await assertSucceeds(getDoc(doc(as('asha'), 'blocks/asha/users/rohan')));
    await assertFails(getDoc(doc(as('rohan'), 'blocks/asha/users/rohan')));
    await assertFails(setDoc(doc(as('asha'), 'blocks/asha/users/rohan'), { by: 'asha' }));
    await assertFails(setDoc(doc(as('asha'), 'anything/else'), { x: 1 }));
  });
});

describe('chat (Phase 3)', () => {
  const pair = { users: ['asha', 'rohan'], unread: { asha: 0, rohan: 2 }, readAt: {}, lastMessageAt: new Date() };
  const msg = (senderId, text = 'Hi!') => ({ senderId, text, type: 'text', createdAt: serverTimestamp() });
  beforeEach(() => seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), pair)));

  test('members can send and read; outsiders cannot', async () => {
    await assertSucceeds(addDoc(collection(as('asha'), 'chats/asha_rohan/messages'), msg('asha')));
    await assertSucceeds(getDocs(collection(as('rohan'), 'chats/asha_rohan/messages')));
    await assertFails(getDocs(collection(as('kabir'), 'chats/asha_rohan/messages')));
    await assertFails(addDoc(collection(as('kabir'), 'chats/asha_rohan/messages'), msg('kabir')));
  });

  test('no impersonation, no empty or huge messages, server time only, extra fields rejected', async () => {
    const msgs = collection(as('asha'), 'chats/asha_rohan/messages');
    await assertFails(addDoc(msgs, msg('rohan')));
    await assertFails(addDoc(msgs, msg('asha', '')));
    await assertFails(addDoc(msgs, msg('asha', 'x'.repeat(1001))));
    await assertSucceeds(addDoc(msgs, msg('asha', 'x'.repeat(1000))));
    await assertFails(addDoc(msgs, { ...msg('asha'), createdAt: new Date('2020-01-01') }));
    await assertFails(addDoc(msgs, { ...msg('asha'), type: 'date_invite' }));
    await assertFails(addDoc(msgs, { ...msg('asha'), pinned: true }));
  });

  test('messages cannot be edited or deleted', async () => {
    await seed((db) => setDoc(doc(db, 'chats/asha_rohan/messages/m1'), { senderId: 'asha', text: 'Hi', type: 'text' }));
    await assertFails(updateDoc(doc(as('asha'), 'chats/asha_rohan/messages/m1'), { text: 'edited' }));
    await assertFails(deleteDoc(doc(as('asha'), 'chats/asha_rohan/messages/m1')));
  });

  test('read receipts: only your own unread=0 and readAt=server time', async () => {
    const ref = doc(as('rohan'), 'pairs/asha_rohan');
    await assertSucceeds(updateDoc(ref, { 'unread.rohan': 0, 'readAt.rohan': serverTimestamp() }));
    await assertFails(updateDoc(ref, { 'unread.asha': 0, 'readAt.asha': serverTimestamp() }));
    await assertFails(updateDoc(ref, { 'unread.rohan': 5, 'readAt.rohan': serverTimestamp() }));
    await assertFails(updateDoc(ref, { 'unread.rohan': 0, 'readAt.rohan': new Date('2030-01-01') }));
    await assertFails(updateDoc(ref, { matchPercent: 100 }));
    await assertFails(updateDoc(doc(as('kabir'), 'pairs/asha_rohan'), { 'unread.kabir': 0, 'readAt.kabir': serverTimestamp() }));
  });

  test('push tokens: owner only, max 20', async () => {
    const ref = doc(as('asha'), 'users/asha/private/fcm');
    await assertSucceeds(setDoc(ref, { tokens: ['t1'], updatedAt: serverTimestamp() }));
    await assertFails(getDoc(doc(as('rohan'), 'users/asha/private/fcm')));
    await assertFails(setDoc(doc(as('rohan'), 'users/asha/private/fcm'), { tokens: ['evil'] }));
    await assertFails(setDoc(ref, { tokens: Array.from({ length: 21 }, (_, i) => `t${i}`) }));
  });
});

describe('venues and dates (Phase 4)', () => {
  test('venues: signed-in users can browse; nobody writes from the app', async () => {
    await seed((db) => setDoc(doc(db, 'venues/bean-bloom'), { name: 'Bean & Bloom', city: 'Bengaluru' }));
    await assertSucceeds(getDoc(doc(as('asha'), 'venues/bean-bloom')));
    await assertSucceeds(getDocs(query(collection(as('asha'), 'venues'), where('city', '==', 'Bengaluru'))));
    await assertFails(getDoc(doc(as(null), 'venues/bean-bloom')));
    await assertFails(setDoc(doc(as('asha'), 'venues/fake'), { name: 'Fake' }));
  });

  test('dates: only the two people can read; only the server writes', async () => {
    const date = { pairId: 'asha_rohan', users: ['asha', 'rohan'], status: 'proposed', slot: new Date() };
    await seed((db) => setDoc(doc(db, 'dates/d1'), date));
    await assertSucceeds(getDoc(doc(as('rohan'), 'dates/d1')));
    await assertSucceeds(getDocs(query(collection(as('asha'), 'dates'), where('users', 'array-contains', 'asha'))));
    await assertFails(getDoc(doc(as('kabir'), 'dates/d1')));
    await assertFails(updateDoc(doc(as('rohan'), 'dates/d1'), { status: 'accepted' }));
    await assertFails(setDoc(doc(as('asha'), 'dates/d2'), { ...date, status: 'accepted' }));
  });

  test('app cannot fake a date card in chat', async () => {
    await seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), { users: ['asha', 'rohan'], unread: {}, readAt: {} }));
    await assertFails(addDoc(collection(as('asha'), 'chats/asha_rohan/messages'), {
      senderId: 'asha', text: 'Date invite', type: 'date_invite', dateId: 'd1', createdAt: serverTimestamp(),
    }));
  });
});

describe('flowers & chocolates (Phase 5)', () => {
  test('catalogue: signed-in read only', async () => {
    await seed((db) => setDoc(doc(db, 'shopItems/single-rose'), { name: 'Single rose', price: 249 }));
    await assertSucceeds(getDoc(doc(as('asha'), 'shopItems/single-rose')));
    await assertFails(getDoc(doc(as(null), 'shopItems/single-rose')));
    await assertFails(setDoc(doc(as('asha'), 'shopItems/single-rose'), { name: 'Single rose', price: 1 }));
  });

  test('surprise orders: only the buyer can see them, nobody writes from the app', async () => {
    await seed((db) => setDoc(doc(db, 'users/asha/orders/d1'), { buyer: 'asha', recipient: 'rohan', total: 749 }));
    await assertSucceeds(getDoc(doc(as('asha'), 'users/asha/orders/d1')));
    await assertSucceeds(getDoc(doc(as('asha'), 'users/asha/orders/none-yet')));
    await assertFails(getDoc(doc(as('rohan'), 'users/asha/orders/d1')), 'the recipient must not see the surprise');
    await assertFails(setDoc(doc(as('asha'), 'users/asha/orders/d1'), { total: 1 }));
  });
});

describe('first-date check-in (Phase 6)', () => {
  const pair = { users: ['asha', 'rohan'], unread: { asha: 0, rohan: 0 }, readAt: {}, dayOutUnlocked: false };

  test('members cannot unlock Day Out themselves', async () => {
    await seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), pair));
    await assertFails(updateDoc(doc(as('asha'), 'pairs/asha_rohan'), { dayOutUnlocked: true }));
    await assertFails(updateDoc(doc(as('asha'), 'pairs/asha_rohan'), {
      dayOutUnlocked: true, 'unread.asha': 0, 'readAt.asha': serverTimestamp(),
    }), 'cannot sneak it in with a read receipt');
    await assertFails(updateDoc(doc(as('asha'), 'pairs/asha_rohan'), { firstDateId: 'd1' }));
  });

  test('"We met" answers are server-written only', async () => {
    await seed((db) => setDoc(doc(db, 'dates/d1'), {
      pairId: 'asha_rohan', users: ['asha', 'rohan'], status: 'accepted', slot: new Date(), metConfirmations: {},
    }));
    await assertFails(updateDoc(doc(as('asha'), 'dates/d1'), { 'metConfirmations.asha': true }));
    await assertFails(updateDoc(doc(as('asha'), 'dates/d1'), { status: 'completed' }));
  });

  test('private feedback is closed to everyone, including its author', async () => {
    await seed((db) => setDoc(doc(db, 'venueFeedback/d1_asha'), { uid: 'asha', venueRating: 2 }));
    await assertFails(getDoc(doc(as('asha'), 'venueFeedback/d1_asha')));
    await assertFails(getDoc(doc(as('rohan'), 'venueFeedback/d1_asha')), 'the match must never see it');
    await assertFails(setDoc(doc(as('asha'), 'venueFeedback/d1_asha'), { venueRating: 5 }));
  });
});

describe('Day Out plans (Phase 7)', () => {
  const stops = [{ id: 's1', kind: 'activity', name: 'Silver Oak Park', minutes: 60 }];
  const plan = {
    pairId: 'asha_rohan', users: ['asha', 'rohan'], inputs: { date: '2026-12-12', start: '11:00', end: '21:00' },
    stops, bookings: {}, version: 1, lastChange: { by: 'asha', kind: 'generate', summary: 'planned', at: new Date() },
  };
  const edit = (uid, extra = {}) => ({
    stops: [...stops, { id: 'c1', kind: 'custom', name: 'Ice cream', minutes: 30 }],
    version: 2,
    updatedBy: uid,
    updatedAt: serverTimestamp(),
    lastChange: { by: uid, kind: 'edit', summary: 'added Ice cream', at: serverTimestamp() },
    ...extra,
  });
  const ref = (uid) => doc(as(uid), 'dayOuts/asha_rohan');
  const pair = { users: ['asha', 'rohan'], dayOutUnlocked: true };

  test('members can listen before there is a plan', async () => {
    await seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), pair));
    await assertSucceeds(getDoc(ref('asha')));
    await assertFails(getDoc(ref('kabir')));
  });

  test('both people can read and edit the stops; nobody else can', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'pairs/asha_rohan'), pair);
      await setDoc(doc(db, 'dayOuts/asha_rohan'), plan);
    });
    await assertSucceeds(getDoc(ref('rohan')));
    await assertFails(getDoc(ref('kabir')));
    await assertFails(updateDoc(ref('kabir'), edit('kabir')));
    await assertSucceeds(updateDoc(ref('rohan'), edit('rohan')));
  });

  test('edits must bump the version, name the editor and leave bookings and inputs alone', async () => {
    await seed((db) => setDoc(doc(db, 'dayOuts/asha_rohan'), plan));
    await assertFails(updateDoc(ref('rohan'), edit('rohan', { version: 5 })), 'version jumps');
    await assertFails(updateDoc(ref('rohan'), edit('asha')), 'pretending to be Asha');
    await assertFails(updateDoc(ref('rohan'), edit('rohan', {
      lastChange: { by: 'rohan', kind: 'book', summary: 'booked', at: serverTimestamp() },
    })), 'only the server books');
    await assertFails(updateDoc(ref('rohan'), edit('rohan', { 'bookings.s1': { status: 'confirmed' } })));
    await assertFails(updateDoc(ref('rohan'), edit('rohan', { 'inputs.end': '23:00' })));
    await assertFails(updateDoc(ref('rohan'), edit('rohan', { users: ['rohan', 'kabir'] })));
    await assertFails(updateDoc(ref('rohan'), edit('rohan', { stops: new Array(11).fill(stops[0]) })), 'too many');
  });

  test('plans are created and deleted only by the server; activities are read-only', async () => {
    await assertFails(setDoc(ref('asha'), plan));
    await seed((db) => setDoc(doc(db, 'dayOuts/asha_rohan'), plan));
    await assertFails(deleteDoc(ref('asha')));
    await seed((db) => setDoc(doc(db, 'activities/park'), { name: 'Park', cityKey: 'bengaluru' }));
    await assertSucceeds(getDoc(doc(as('asha'), 'activities/park')));
    await assertFails(setDoc(doc(as('asha'), 'activities/park'), { name: 'Mine' }));
  });
});


describe('trust & safety (Phase 9)', () => {
  const profile = { name: 'Asha', gender: 'woman', onboardingComplete: true };

  test('verified and suspended are server-only', async () => {
    await assertFails(setDoc(doc(as('asha'), 'users/asha'), { ...profile, verified: true }));
    await seed((db) => setDoc(doc(db, 'users/asha'), { ...profile, verified: true, suspended: false }));
    await assertSucceeds(updateDoc(doc(as('asha'), 'users/asha'), { bio: 'Hello' }), 'editing the rest still works');
    await assertFails(updateDoc(doc(as('asha'), 'users/asha'), { verified: false }));
    await assertFails(updateDoc(doc(as('asha'), 'users/asha'), { suspended: true }));
  });

  test('no new messages in a closed chat', async () => {
    await seed((db) => setDoc(doc(db, 'pairs/asha_rohan'), { users: ['asha', 'rohan'], closed: true, unread: {}, readAt: {} }));
    await assertFails(addDoc(collection(as('asha'), 'chats/asha_rohan/messages'),
      { senderId: 'asha', text: 'hi', type: 'text', createdAt: serverTimestamp() }));
  });

  test('consents and trusted contact: owner only, checked shape', async () => {
    await assertSucceeds(setDoc(doc(as('asha'), 'users/asha/private/consents'),
      { terms: '2026-12', privacy: '2026-12', birthData: true, age18: true, at: serverTimestamp() }));
    await assertFails(setDoc(doc(as('rohan'), 'users/asha/private/consents'), { terms: 'x', at: serverTimestamp() }));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/consents'), { terms: 'x', at: new Date(0) }));
    await assertSucceeds(setDoc(doc(as('asha'), 'users/asha/private/safety'), { trustedName: 'Priya', trustedPhone: '+919876543210' }));
    await assertFails(getDoc(doc(as('rohan'), 'users/asha/private/safety')));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/safety'), { trustedName: 'x'.repeat(41) }));
  });

  test('notices and verification status: owner reads, server writes', async () => {
    await seed(async (db) => {
      await setDoc(doc(db, 'users/asha/private/notices'), { items: [] });
      await setDoc(doc(db, 'verifications/asha'), { status: 'pending' });
    });
    await assertSucceeds(getDoc(doc(as('asha'), 'users/asha/private/notices')));
    await assertFails(setDoc(doc(as('asha'), 'users/asha/private/notices'), { items: [] }));
    await assertSucceeds(getDoc(doc(as('asha'), 'verifications/asha')));
    await assertFails(getDoc(doc(as('rohan'), 'verifications/asha')));
    await assertFails(setDoc(doc(as('asha'), 'verifications/asha'), { status: 'approved' }));
  });

  test('reports are closed to the app; safety config is readable', async () => {
    await assertFails(setDoc(doc(as('asha'), 'reports/r1'), { target: 'rohan' }));
    await assertFails(getDoc(doc(as('asha'), 'reports/r1')));
    await assertSucceeds(getDoc(doc(as('asha'), 'config/safety')));
    await assertFails(setDoc(doc(as('asha'), 'config/safety'), { firstDatePartnerOnly: false }));
  });
});

describe('beta (Phase 10)', () => {
  test('anyone can read the app config, nobody writes it', async () => {
    await assertSucceeds(getDoc(doc(as(null), 'config/app')));
    await assertFails(setDoc(doc(as('asha'), 'config/app'), { minBuild: 0 }));
  });

  test('feedback and error reports go through functions only', async () => {
    await assertFails(setDoc(doc(as('asha'), 'feedback/f1'), { text: 'hi' }));
    await assertFails(getDoc(doc(as('asha'), 'clientErrors/e1')));
  });
});
