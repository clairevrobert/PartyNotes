// Firestore rules tests for checks C (rules half) and F.
// Expected outcomes come from docs/CONTRACTS.md section 3 ("Access rules" table, "Behavior
// rules", and the 13 numbered tests) and from Claire's Phase 5 answers (docs/DECISIONS.md).
// They are NOT derived from the rules under test. [C1]..[C13] = contract test numbers.
//
// Time: the emulator uses the real clock for request.time and it cannot be pinned. Boundary
// cases use fixed offsets from the real clock: ALLOW cases sit 2 s inside a limit and DENY
// cases 1 s beyond it. No sleeping. Each test reads the clock once, right before its writes.
import { describe, it, before, after, beforeEach } from 'node:test';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import {
  doc, collection, getDoc, getDocs, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp,
} from 'firebase/firestore';
import {
  SEC, MIN, HOUR, DAY, ts, ALICE, BOB, CAROL, DAVE, C1, C2, makeEnv, seedCircle, seedMirror,
  seedMirrorDrink, seedSource, seedSourceDrink, seed, mirrorNight, mirrorDrink, sourceNight, sourceDrink,
} from './helpers.mjs';

let env;
before(async () => { env = await makeEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

// One client per user per test: a batch must use refs from the same Firestore instance.
let clients = {};
beforeEach(() => { clients = {}; });
const as = (uid) => (clients[uid] ??= env.authenticatedContext(uid).firestore());
const anon = () => (clients['(anon)'] ??= env.unauthenticatedContext().firestore());
const mNight = (db, c = C1, n = 'n1') => doc(db, 'circles', c, 'nights', n);
const mDrink = (db, c = C1, n = 'n1', d = 'd1') => doc(db, 'circles', c, 'nights', n, 'drinks', d);
const sNight = (db, uid, n = 'n1') => doc(db, 'users', uid, 'nights', n);
const sDrink = (db, uid, n = 'n1', d = 'd1') => doc(db, 'users', uid, 'nights', n, 'drinks', d);
const young = () => Date.now() - HOUR; // a circle created one hour ago

describe('users/{uid} and private/profile', () => {
  it('[C1] only the owner can read or write users/{uid}/private/profile, including circle members', async () => {
    await seedCircle(env, C1, { createdAt: young() });
    const profile = { weightLbs: 180, sex: 'male', updatedAt: ts(Date.now()) };
    await assertSucceeds(setDoc(doc(as(ALICE), 'users', ALICE, 'private', 'profile'), profile));
    await assertSucceeds(getDoc(doc(as(ALICE), 'users', ALICE, 'private', 'profile')));
    for (const other of [BOB, CAROL]) { // BOB shares a circle with ALICE, CAROL does not
      await assertFails(getDoc(doc(as(other), 'users', ALICE, 'private', 'profile')));
      await assertFails(getDocs(collection(as(other), 'users', ALICE, 'private')));
      await assertFails(setDoc(doc(as(other), 'users', ALICE, 'private', 'profile'), profile));
      await assertFails(updateDoc(doc(as(other), 'users', ALICE, 'private', 'profile'), { weightLbs: 1 }));
      await assertFails(deleteDoc(doc(as(other), 'users', ALICE, 'private', 'profile')));
    }
    await assertFails(getDoc(doc(anon(), 'users', ALICE, 'private', 'profile')));
  });

  it('users/{uid} public profile: any signed-in user reads, only the owner writes', async () => {
    const pub = { username: 'alice', displayName: 'Alice', createdAt: ts(Date.now()) };
    // Stretch 1 contract: a username needs a registry document owned by the writer.
    await seed(env, (db) => setDoc(doc(db, 'usernames', 'alice'), { uid: ALICE, createdAt: ts(Date.now()) }));
    await assertSucceeds(setDoc(doc(as(ALICE), 'users', ALICE), pub));
    await assertSucceeds(getDoc(doc(as(CAROL), 'users', ALICE)));
    await assertFails(getDoc(doc(anon(), 'users', ALICE)));
    await assertFails(setDoc(doc(as(CAROL), 'users', ALICE), pub));
    await assertFails(updateDoc(doc(as(BOB), 'users', ALICE), { displayName: 'x' }));
    await assertFails(deleteDoc(doc(as(BOB), 'users', ALICE)));
  });

  it('users/{uid} allowlist (Claire 2f): weight, sex, email and other keys cannot be put in the public profile', async () => {
    const base = { displayName: 'Alice', createdAt: ts(Date.now()) };
    // Stretch 1 contract: a username needs a registry document owned by the writer.
    await seed(env, (db) => setDoc(doc(db, 'usernames', 'alice'), { uid: ALICE, createdAt: ts(Date.now()) }));
    await assertSucceeds(setDoc(doc(as(ALICE), 'users', ALICE), base)); // what the app writes today
    await assertSucceeds(setDoc(doc(as(ALICE), 'users', ALICE), { ...base, username: 'alice' }));
    for (const extra of [{ weightLbs: 180 }, { sex: 'male' }, { email: 'a@example.com' }, { bio: 'x' }]) {
      await assertFails(setDoc(doc(as(ALICE), 'users', ALICE), { ...base, ...extra }));
    }
  });
});

describe('source documents users/{uid}/nights/**', () => {
  it('[C2] only the owner can read or write the source night and its drinks, not even circle members', async () => {
    await seedCircle(env, C1, { createdAt: young() });
    const t = Date.now();
    await seedSource(env, ALICE, 'n1', t - 2 * HOUR, { circleIds: [C1] });
    await seedSourceDrink(env, ALICE, 'n1', 'd1', t - HOUR);
    await assertSucceeds(getDoc(sNight(as(ALICE), ALICE)));
    await assertSucceeds(getDoc(sDrink(as(ALICE), ALICE)));
    await assertSucceeds(getDocs(collection(as(ALICE), 'users', ALICE, 'nights')));
    for (const other of [BOB, CAROL]) {
      await assertFails(getDoc(sNight(as(other), ALICE)));
      await assertFails(getDoc(sDrink(as(other), ALICE)));
      await assertFails(getDocs(collection(as(other), 'users', ALICE, 'nights')));
      await assertFails(getDocs(collection(as(other), 'users', ALICE, 'nights', 'n1', 'drinks')));
      await assertFails(updateDoc(sNight(as(other), ALICE), { lastActivityAt: ts(t) }));
      await assertFails(setDoc(sNight(as(other), ALICE, 'n2'), sourceNight(t - HOUR)));
      await assertFails(setDoc(sDrink(as(other), ALICE, 'n1', 'd2'), sourceDrink(t - MIN)));
      await assertFails(deleteDoc(sDrink(as(other), ALICE)));
    }
    await assertFails(getDoc(sNight(anon(), ALICE)));
  });
});

describe('circles, members, removed', () => {
  it('circles/{id}: only members read; any signed-in user may create as creatorUid; nobody updates or deletes', async () => {
    await seedCircle(env, C1, { createdAt: young() });
    await assertSucceeds(getDoc(doc(as(BOB), 'circles', C1)));
    await assertFails(getDoc(doc(as(CAROL), 'circles', C1)));
    await assertFails(getDoc(doc(anon(), 'circles', C1)));
    // create (circle and creator's member doc in one batch, like CircleRules.create)
    const b = writeBatch(as(CAROL));
    b.set(doc(as(CAROL), 'circles', C2), { creatorUid: CAROL, createdAt: serverTimestamp(), name: 'Carol’s Party Circle' });
    b.set(doc(as(CAROL), 'circles', C2, 'members', CAROL), { displayName: 'Carol', joinedAt: serverTimestamp() });
    await assertSucceeds(b.commit());
    // wrong creator, and a backdated createdAt (would dodge the 3-day and 12 h checks)
    await assertFails(setDoc(doc(as(BOB), 'circles', 'CCCCCCCC'), { creatorUid: CAROL, createdAt: serverTimestamp(), name: 'Party' }));
    await assertFails(setDoc(doc(as(BOB), 'circles', 'DDDDDDDD'), { creatorUid: BOB, createdAt: ts(Date.now() - 2 * DAY), name: 'Party' }));
    await assertFails(setDoc(doc(anon(), 'circles', 'EEEEEEEE'), { creatorUid: BOB, createdAt: serverTimestamp(), name: 'Party' }));
    // no updates (not even by the creator), no deletes
    await assertFails(updateDoc(doc(as(ALICE), 'circles', C1), { creatorUid: BOB }));
    await assertFails(updateDoc(doc(as(BOB), 'circles', C1), { creatorUid: BOB }));
    await assertFails(deleteDoc(doc(as(ALICE), 'circles', C1)));
  });

  it('members: members read the list, non-members do not', async () => {
    await seedCircle(env, C1, { createdAt: young() });
    await assertSucceeds(getDocs(collection(as(BOB), 'circles', C1, 'members')));
    await assertFails(getDocs(collection(as(CAROL), 'circles', C1, 'members')));
    await assertFails(getDoc(doc(as(CAROL), 'circles', C1, 'members', ALICE)));
  });

  it('[C8] joining is denied once the circle is more than 3 days old (3 days + 1 s denied, 3 days - 2 s allowed)', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { members: [ALICE], createdAt: t - 3 * DAY - SEC });
    await seedCircle(env, C2, { members: [ALICE], createdAt: t - 3 * DAY + 2 * SEC });
    const join = (c, uid) => setDoc(doc(as(uid), 'circles', c, 'members', uid), { displayName: uid, joinedAt: serverTimestamp() });
    await assertFails(join(C1, BOB));
    await assertSucceeds(join(C2, BOB));
  });

  it('join: only for yourself, and only into a circle that exists', async () => {
    await seedCircle(env, C1, { members: [ALICE], createdAt: young() });
    const mem = (c, uid, as_) => setDoc(doc(as(as_), 'circles', c, 'members', uid), { displayName: 'x', joinedAt: serverTimestamp() });
    await assertSucceeds(mem(C1, BOB, BOB));
    await assertFails(mem(C1, CAROL, BOB)); // BOB cannot add CAROL
    await assertFails(mem('ZZZZZZZZ', CAROL, CAROL)); // no such circle
    await assertFails(setDoc(doc(anon(), 'circles', C1, 'members', 'x'), { displayName: 'x', joinedAt: serverTimestamp() }));
  });

  it('leave: a member can delete their own members doc, but not edit it or delete someone else\'s', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB, CAROL], createdAt: young() });
    await assertFails(updateDoc(doc(as(BOB), 'circles', C1, 'members', BOB), { displayName: 'new' }));
    await assertSucceeds(deleteDoc(doc(as(BOB), 'circles', C1, 'members', BOB)));
  });

  it('[C5] a removed member loses read access and cannot rejoin', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB, DAVE], createdAt: young() });
    await seedMirror(env, C1, 'n1', ALICE, t - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - HOUR);
    await assertSucceeds(getDoc(mNight(as(DAVE)))); // before removal
    await assertSucceeds(getDoc(mDrink(as(DAVE))));
    const remove = writeBatch(as(ALICE)); // the creator's removal batch (CircleRules.remove)
    remove.delete(doc(as(ALICE), 'circles', C1, 'members', DAVE));
    remove.set(doc(as(ALICE), 'circles', C1, 'removed', DAVE), { removedAt: serverTimestamp() });
    await assertSucceeds(remove.commit());
    await assertFails(getDoc(mNight(as(DAVE))));
    await assertFails(getDoc(mDrink(as(DAVE))));
    await assertFails(getDocs(collection(as(DAVE), 'circles', C1, 'nights')));
    await assertFails(getDocs(collection(as(DAVE), 'circles', C1, 'nights', 'n1', 'drinks')));
    await assertFails(getDoc(doc(as(DAVE), 'circles', C1)));
    await assertFails(setDoc(doc(as(DAVE), 'circles', C1, 'members', DAVE), { displayName: 'Dave', joinedAt: serverTimestamp() }));
    await assertSucceeds(getDoc(mNight(as(BOB)))); // the others are unaffected
  });

  it('[C6] only the creator can remove a member (delete members/{uid}, create removed/{uid})', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB, CAROL], createdAt: young() });
    const removeDoc = (uid) => setDoc(doc(as(uid), 'circles', C1, 'removed', CAROL), { removedAt: serverTimestamp() });
    await assertFails(deleteDoc(doc(as(BOB), 'circles', C1, 'members', CAROL))); // a member, not the creator
    await assertFails(removeDoc(BOB));
    await assertFails(removeDoc(CAROL)); // cannot "remove" yourself via the removed list either
    await assertFails(deleteDoc(doc(as(DAVE), 'circles', C1, 'members', CAROL))); // outsider
    await assertFails(setDoc(doc(anon(), 'circles', C1, 'removed', CAROL), { removedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'circles', C1, 'members', CAROL)));
    await assertSucceeds(removeDoc(ALICE));
  });

  it('removed/{uid}: only the creator reads it', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB], removed: [DAVE], createdAt: young() });
    await assertSucceeds(getDoc(doc(as(ALICE), 'circles', C1, 'removed', DAVE)));
    await assertFails(getDoc(doc(as(BOB), 'circles', C1, 'removed', DAVE)));
    await assertFails(getDoc(doc(as(DAVE), 'circles', C1, 'removed', DAVE)));
  });
});

describe('mirrors circles/{id}/nights/** reads', () => {
  it('[C3] a circle member can read another member\'s mirrored night and drinks', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    await seedMirror(env, C1, 'n1', ALICE, t - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - HOUR);
    await assertSucceeds(getDoc(mNight(as(BOB))));
    await assertSucceeds(getDoc(mDrink(as(BOB))));
    await assertSucceeds(getDocs(collection(as(BOB), 'circles', C1, 'nights')));
    await assertSucceeds(getDocs(collection(as(BOB), 'circles', C1, 'nights', 'n1', 'drinks')));
  });

  it('[C4] a signed-in user who is not a member cannot read them', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    await seedMirror(env, C1, 'n1', ALICE, t - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - HOUR);
    await assertFails(getDoc(mNight(as(CAROL))));
    await assertFails(getDoc(mDrink(as(CAROL))));
    await assertFails(getDocs(collection(as(CAROL), 'circles', C1, 'nights')));
    await assertFails(getDocs(collection(as(CAROL), 'circles', C1, 'nights', 'n1', 'drinks')));
    await assertFails(getDoc(mNight(anon())));
  });

  it('[C10] a user in two circles is visible in both; removal from one does not affect the other', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { creator: BOB, members: [BOB, ALICE], createdAt: young() });
    await seedCircle(env, C2, { creator: CAROL, members: [CAROL, ALICE], createdAt: young() });
    for (const c of [C1, C2]) {
      await seedMirror(env, c, 'n1', ALICE, t - 2 * HOUR);
      await seedMirrorDrink(env, c, 'n1', 'd1', t - HOUR);
    }
    await assertSucceeds(getDoc(mNight(as(BOB), C1)));
    await assertSucceeds(getDoc(mNight(as(CAROL), C2)));
    await assertFails(getDoc(mNight(as(BOB), C2))); // BOB is not in C2
    await assertFails(getDoc(mNight(as(CAROL), C1)));
    // BOB (creator of C1) removes ALICE from C1 only
    const remove = writeBatch(as(BOB));
    remove.delete(doc(as(BOB), 'circles', C1, 'members', ALICE));
    remove.set(doc(as(BOB), 'circles', C1, 'removed', ALICE), { removedAt: serverTimestamp() });
    await assertSucceeds(remove.commit());
    await assertFails(getDoc(mNight(as(ALICE), C1))); // ALICE lost C1
    await assertFails(updateDoc(mNight(as(ALICE), C1), { lastActivityAt: ts(Date.now()) }));
    await assertSucceeds(getDoc(mNight(as(CAROL), C2))); // C2 untouched
    await assertSucceeds(getDoc(mDrink(as(CAROL), C2)));
    await assertSucceeds(getDoc(mNight(as(ALICE), C2)));
    await assertSucceeds(updateDoc(mNight(as(ALICE), C2), { lastActivityAt: ts(Date.now()) }));
    await assertSucceeds(getDoc(mNight(as(BOB), C1))); // BOB still sees the C1 mirror
  });
});

describe('[C7] only the owner writes their own night, drinks and snapshot, and only while a member', () => {
  it('owner creates, updates (snapshot, end, check-in) and deletes their own mirror night while a member', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    const db = as(BOB);
    await assertSucceeds(setDoc(mNight(db), mirrorNight(BOB, t - HOUR)));
    await assertSucceeds(updateDoc(mNight(db), { snapshot: { bac: 0.071, asOf: ts(t) }, lastActivityAt: ts(t) }));
    await assertSucceeds(updateDoc(mNight(db), { endedAt: ts(t), endReason: 'button', checkedInAt: ts(t) }));
    await assertSucceeds(deleteDoc(mNight(db)));
  });

  it('a different member cannot create, overwrite, edit or delete someone else\'s mirror night', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { members: [ALICE, BOB, CAROL], createdAt: young() });
    await seedMirror(env, C1, 'n1', BOB, t - HOUR);
    const db = as(ALICE); // a member, but not the owner
    await assertFails(updateDoc(mNight(db), { snapshot: { bac: 0, asOf: ts(t) } }));
    await assertFails(setDoc(mNight(db), mirrorNight(ALICE, t - HOUR))); // takeover: claim BOB's nightId with ownerUid=ALICE
    await assertFails(setDoc(mNight(db), mirrorNight(BOB, t - HOUR))); // writing as BOB's night
    await assertFails(deleteDoc(mNight(db)));
    await assertFails(setDoc(mNight(as(BOB)), mirrorNight(CAROL, t - HOUR))); // owner cannot hand the doc to someone else
    await assertFails(setDoc(mNight(as(BOB), C1, 'n9'), mirrorNight(CAROL, t - HOUR))); // or create one as someone else
    await assertSucceeds(updateDoc(mNight(as(BOB)), { lastActivityAt: ts(t) })); // the real owner still can
  });

  it('a non-member cannot create a mirror night, even as themselves; neither can an unauthenticated client', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    await assertFails(setDoc(mNight(as(CAROL)), mirrorNight(CAROL, t - HOUR)));
    await assertFails(setDoc(mNight(anon()), mirrorNight(CAROL, t - HOUR)));
  });

  it('a removed or departed member cannot create or update mirror nights or drinks (rules deny regardless of the app)', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE], removed: [DAVE], createdAt: young() });
    await seedMirror(env, C1, 'n1', DAVE, t - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - HOUR);
    await assertFails(updateDoc(mNight(as(DAVE)), { lastActivityAt: ts(t) }));
    await assertFails(setDoc(mNight(as(DAVE), C1, 'n2'), mirrorNight(DAVE, t - HOUR)));
    await assertFails(setDoc(mDrink(as(DAVE), C1, 'n1', 'd2'), mirrorDrink(t - MIN)));
    await assertFails(updateDoc(mDrink(as(DAVE)), { name: 'edited' }));
  });

  it('owner can delete their own mirror night and drinks after leaving or being removed (Claire 2e); others cannot', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB], removed: [DAVE], createdAt: young() });
    await seedMirror(env, C1, 'n1', DAVE, t - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - HOUR);
    await assertFails(deleteDoc(mDrink(as(BOB)))); // a current member who is not the owner
    await assertFails(deleteDoc(mDrink(as(CAROL))));
    await assertFails(deleteDoc(mNight(as(BOB))));
    await assertSucceeds(deleteDoc(mDrink(as(DAVE))));
    await assertSucceeds(deleteDoc(mNight(as(DAVE))));
    // a member who LEFT (members doc deleted by themselves) may also clean up
    await seedCircle(env, C2, { creator: ALICE, members: [ALICE], createdAt: young() });
    await seedMirror(env, C2, 'n1', BOB, t - 2 * HOUR);
    await assertSucceeds(deleteDoc(mNight(as(BOB), C2)));
  });

  it('owner creates, edits and deletes their own mirror drinks; other members cannot touch them', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { members: [ALICE, BOB, CAROL], createdAt: young() });
    await seedMirror(env, C1, 'n1', BOB, t - 2 * HOUR);
    await assertSucceeds(setDoc(mDrink(as(BOB)), mirrorDrink(t - HOUR)));
    await assertSucceeds(updateDoc(mDrink(as(BOB)), { name: 'Lager', sizeMl: 500 }));
    await assertFails(setDoc(mDrink(as(ALICE), C1, 'n1', 'd2'), mirrorDrink(t - MIN)));
    await assertFails(updateDoc(mDrink(as(ALICE)), { name: 'edited' }));
    await assertFails(deleteDoc(mDrink(as(ALICE))));
    await assertFails(setDoc(mDrink(as(CAROL)), mirrorDrink(t - MIN))); // outsider-style: not even a member
    await assertSucceeds(deleteDoc(mDrink(as(BOB))));
  });

  it('mirror allowlists (Claire 2f): weight, sex, photoPath, grams and unknown keys are rejected', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    const db = as(BOB);
    for (const extra of [{ weightLbs: 180 }, { sex: 'male' }, { circleIds: [C1] }, { email: 'b@example.com' }]) {
      await assertFails(setDoc(mNight(db), mirrorNight(BOB, t - HOUR, extra)));
    }
    await seedMirror(env, C1, 'n1', BOB, t - HOUR);
    await assertFails(updateDoc(mNight(db), { weightLbs: 180 }));
    for (const extra of [{ photoPath: 'drinkPhotos/bob/n1/d1.jpg' }, { grams: 14 }, { gramsBasis: 'ai' }, { weightLbs: 1 }]) {
      await assertFails(setDoc(mDrink(db), mirrorDrink(t - MIN, extra)));
    }
    await assertSucceeds(setDoc(mDrink(db), mirrorDrink(t - MIN))); // exactly the display fields: fine
  });

  it('the source copy and every mirror can be written in ONE atomic batch, in the app\'s order (drink, then night)', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: young() });
    await seedSource(env, BOB, 'n1', t - 2 * HOUR, { circleIds: [C1] });
    await seedMirror(env, C1, 'n1', BOB, t - 2 * HOUR);
    const b = writeBatch(as(BOB)); // NightSync.addDrink
    b.set(sDrink(as(BOB), BOB), sourceDrink(t - MIN));
    b.set(mDrink(as(BOB)), mirrorDrink(t - MIN));
    b.set(sNight(as(BOB), BOB), sourceNight(t - 2 * HOUR, { circleIds: [C1], lastActivityAt: ts(t) }));
    b.set(mNight(as(BOB)), mirrorNight(BOB, t - 2 * HOUR, { lastActivityAt: ts(t) }));
    await assertSucceeds(b.commit());
    // a brand-new night plus its first drink created together
    const first = writeBatch(as(BOB));
    first.set(sNight(as(BOB), BOB, 'n2'), sourceNight(t - 10 * MIN));
    first.set(sDrink(as(BOB), BOB, 'n2'), sourceDrink(t - 5 * MIN));
    await assertSucceeds(first.commit());
  });
});

describe('time limits on drinks and nights', () => {
  // Source drinks are the real "log a drink" moment (Claire 2c); mirrors only get the future
  // bound and the startedAt check, because attach/join copies old drinks into a new mirror.
  async function setup() {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: t - 12 * HOUR }); // created before the night, under 3 days old
    await seedSource(env, BOB, 'n1', t - 7 * HOUR, { circleIds: [C1] }); // night started 7 h ago (moved earlier, ok on create at <= 6 h; seeded here with rules off)
    await seedMirror(env, C1, 'n1', BOB, t - 7 * HOUR);
    return t;
  }

  it('[C9] a drink with time more than 5 minutes in the future is rejected (source and mirror)', async () => {
    const t = await setup();
    await assertSucceeds(setDoc(sDrink(as(BOB), BOB, 'n1', 'ok'), sourceDrink(t + 5 * MIN - 2 * SEC)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'n1', 'bad'), sourceDrink(t + 5 * MIN + SEC)));
    await assertSucceeds(setDoc(mDrink(as(BOB), C1, 'n1', 'ok'), mirrorDrink(t + 5 * MIN - 2 * SEC)));
    await assertFails(setDoc(mDrink(as(BOB), C1, 'n1', 'bad'), mirrorDrink(t + 5 * MIN + SEC)));
    await assertFails(setDoc(mDrink(as(BOB), C1, 'n1', 'bad2'), mirrorDrink(t + HOUR)));
  });

  it('[C12] a source drink with time more than 6 hours in the past is rejected (6 h + 1 s denied, 6 h - 2 s allowed)', async () => {
    const t = await setup();
    await assertSucceeds(setDoc(sDrink(as(BOB), BOB, 'n1', 'ok'), sourceDrink(t - 6 * HOUR + 2 * SEC)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'n1', 'bad'), sourceDrink(t - 6 * HOUR - SEC)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'n1', 'bad2'), sourceDrink(t - 6 * HOUR - 10 * MIN)));
  });

  it('mirror drinks older than 6 h are allowed when copied in (attach/join, Claire 2c) but never before startedAt', async () => {
    const t = await setup(); // mirror night started t - 7 h
    await assertSucceeds(setDoc(mDrink(as(BOB), C1, 'n1', 'old'), mirrorDrink(t - 6 * HOUR - 30 * MIN)));
    await assertSucceeds(setDoc(mDrink(as(BOB), C1, 'n1', 'edge'), mirrorDrink(t - 7 * HOUR + 2 * SEC)));
    await assertFails(setDoc(mDrink(as(BOB), C1, 'n1', 'early'), mirrorDrink(t - 7 * HOUR - SEC)));
  });

  it('editing or deleting an old drink is allowed if its time is unchanged; changing time must meet the limits (source)', async () => {
    const t = await setup();
    await seedSourceDrink(env, BOB, 'n1', 'old', t - 6 * HOUR - 30 * MIN); // logged earlier, now older than 6 h
    await assertSucceeds(updateDoc(sDrink(as(BOB), BOB, 'n1', 'old'), { name: 'Cider', sizeMl: 330 }));
    await assertFails(updateDoc(sDrink(as(BOB), BOB, 'n1', 'old'), { time: ts(t - 6 * HOUR - SEC) }));
    await assertFails(updateDoc(sDrink(as(BOB), BOB, 'n1', 'old'), { time: ts(t + 10 * MIN) }));
    await assertSucceeds(updateDoc(sDrink(as(BOB), BOB, 'n1', 'old'), { time: ts(t - 6 * HOUR + 2 * SEC) }));
    await seedSourceDrink(env, BOB, 'n1', 'old2', t - 6 * HOUR - 30 * MIN);
    await assertSucceeds(deleteDoc(sDrink(as(BOB), BOB, 'n1', 'old2')));
  });

  it('[C13] a drink cannot have time earlier than its night\'s startedAt (source and mirror; startedAt exactly is fine)', async () => {
    const t = Date.now();
    const start = t - 3 * HOUR;
    await seedCircle(env, C1, { createdAt: t - 5 * HOUR });
    await seedSource(env, BOB, 'n1', start, { circleIds: [C1] });
    await seedMirror(env, C1, 'n1', BOB, start);
    await assertSucceeds(setDoc(sDrink(as(BOB), BOB, 'n1', 'on'), sourceDrink(start)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'n1', 'before'), sourceDrink(start - SEC)));
    await assertSucceeds(setDoc(mDrink(as(BOB), C1, 'n1', 'on'), mirrorDrink(start)));
    await assertFails(setDoc(mDrink(as(BOB), C1, 'n1', 'before'), mirrorDrink(start - SEC)));
    // creating the night and a pre-start drink together is also rejected
    const b = writeBatch(as(BOB));
    b.set(sNight(as(BOB), BOB, 'n2'), sourceNight(start));
    b.set(sDrink(as(BOB), BOB, 'n2'), sourceDrink(start - MIN));
    await assertFails(b.commit());
  });

  it('a drink cannot be added to a night that has ended (CONTRACTS "Back-dating"; Claire: source drink create, endedAt must be null)', async () => {
    const t = Date.now();
    await seedSource(env, BOB, 'open', t - 2 * HOUR);
    await seedSource(env, BOB, 'ended', t - 2 * HOUR, { endedAt: ts(t - HOUR), endReason: 'button' });
    await assertSucceeds(setDoc(sDrink(as(BOB), BOB, 'open'), sourceDrink(t - 10 * MIN)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'ended'), sourceDrink(t - 10 * MIN)));
    await assertFails(setDoc(sDrink(as(BOB), BOB, 'ended'), sourceDrink(t - 90 * MIN))); // even inside the night's span
    // creating a night that is already ended, together with a drink, is also rejected
    const b = writeBatch(as(BOB));
    b.set(sNight(as(BOB), BOB, 'n3'), sourceNight(t - 2 * HOUR, { endedAt: ts(t - HOUR), endReason: 'button' }));
    b.set(sDrink(as(BOB), BOB, 'n3'), sourceDrink(t - 90 * MIN));
    await assertFails(b.commit());
    // ending the night does not stop edits or deletes of drinks already logged
    await seedSourceDrink(env, BOB, 'ended', 'old', t - 90 * MIN);
    await assertSucceeds(updateDoc(sDrink(as(BOB), BOB, 'ended', 'old'), { name: 'Cider' }));
    await assertSucceeds(deleteDoc(sDrink(as(BOB), BOB, 'ended', 'old')));
  });

  it('[C13] a night cannot start in the future or more than 6 hours in the past (source night create)', async () => {
    const t = Date.now();
    const create = (id, start) => setDoc(sNight(as(BOB), BOB, id), sourceNight(start));
    await assertSucceeds(create('ok1', t - SEC));
    await assertSucceeds(create('ok2', t - 6 * HOUR + 2 * SEC));
    await assertFails(create('bad1', t + SEC)); // in the future (contract gives starts no allowance)
    await assertFails(create('bad2', t + HOUR));
    await assertFails(create('bad3', t - 6 * HOUR - SEC)); // 6 h + 1 s ago
    await assertFails(create('bad4', t - 7 * HOUR));
    await assertFails(setDoc(sNight(anon(), BOB, 'bad5'), sourceNight(t - MIN)));
  });

  it('[C13] changing startedAt follows the same limits; an unchanged startedAt on an old night stays writable (Claire 2b)', async () => {
    const t = Date.now();
    await seedSource(env, BOB, 'long', t - 8 * HOUR, { circleIds: [] }); // a night running 8 h (activity kept it open)
    const db = as(BOB);
    await assertSucceeds(updateDoc(sNight(db, BOB, 'long'), { lastActivityAt: ts(t), snapshot: { bac: 0.03, asOf: ts(t) } }));
    await assertSucceeds(updateDoc(sNight(db, BOB, 'long'), { endedAt: ts(t), endReason: 'button', checkedInAt: ts(t) }));
    await assertFails(updateDoc(sNight(db, BOB, 'long'), { startedAt: ts(t - 6 * HOUR - SEC) })); // moved, still > 6 h ago
    await assertFails(updateDoc(sNight(db, BOB, 'long'), { startedAt: ts(t + SEC) })); // moved into the future
    await assertSucceeds(updateDoc(sNight(db, BOB, 'long'), { startedAt: ts(t - 6 * HOUR + 2 * SEC) })); // moved within 6 h
  });

  it('AGENT ADDITION (not from the contract): a sub-second rewrite of startedAt or a drink time counts as unchanged, a 2 s move does not', async () => {
    // Why: a Timestamp that round-trips through a Swift Date can change by a microsecond; that
    // must not block every write of a night longer than 6 h. Disclosed to Claire in docs/LIMITATIONS.md.
    const t = Date.now();
    await seedSource(env, BOB, 'long', t - 8 * HOUR);
    await seedSourceDrink(env, BOB, 'long', 'old', t - 7 * HOUR);
    const db = as(BOB);
    await assertSucceeds(updateDoc(sNight(db, BOB, 'long'), { startedAt: ts(t - 8 * HOUR + 1), lastActivityAt: ts(t) }));
    await assertFails(updateDoc(sNight(db, BOB, 'long'), { startedAt: ts(t - 8 * HOUR + 2 * SEC) }));
    await assertSucceeds(updateDoc(sDrink(db, BOB, 'long', 'old'), { time: ts(t - 7 * HOUR + 1) }));
    await assertFails(updateDoc(sDrink(db, BOB, 'long', 'old'), { time: ts(t - 7 * HOUR + 2 * SEC) }));
  });

  it('mirror nights have no 6 h start limit (a long night can be attached) but not the future', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: t - HOUR });
    await assertSucceeds(setDoc(mNight(as(BOB)), mirrorNight(BOB, t - HOUR - 11 * HOUR))); // inside the 12 h window
    await assertFails(setDoc(mNight(as(BOB), C1, 'n2'), mirrorNight(BOB, t + MIN)));
  });
});

describe('sharing a night into a circle (mirror create)', () => {
  it('[C11] cannot be shared into a circle more than 3 days old (3 days + 1 s denied, 3 days - 2 s allowed)', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: t - 3 * DAY - SEC });
    await seedCircle(env, C2, { createdAt: t - 3 * DAY + 2 * SEC });
    const start = t - HOUR; // the night itself is recent, so only the circle age differs
    await assertFails(setDoc(mNight(as(BOB), C1), mirrorNight(BOB, start)));
    await assertSucceeds(setDoc(mNight(as(BOB), C2), mirrorNight(BOB, start)));
  });

  it('[C11] cannot be shared into a circle created more than 12 hours after the night started (12 h + 1 s denied, 12 h - 2 s allowed)', async () => {
    const t = Date.now();
    const created = t - HOUR;
    await seedCircle(env, C1, { createdAt: created });
    await assertSucceeds(setDoc(mNight(as(BOB), C1, 'ok'), mirrorNight(BOB, created - 12 * HOUR + 2 * SEC)));
    await assertFails(setDoc(mNight(as(BOB), C1, 'bad'), mirrorNight(BOB, created - 12 * HOUR - SEC)));
    await assertFails(setDoc(mNight(as(BOB), C1, 'bad2'), mirrorNight(BOB, created - 20 * HOUR)));
    await assertSucceeds(setDoc(mNight(as(BOB), C1, 'ok2'), mirrorNight(BOB, created + 10 * MIN))); // night began after the circle
  });

  it('after the 3-day cutoff the owner cannot update, end or check in on a mirror, nor add mirror drinks (contract table; documented limit)', async () => {
    const t = Date.now();
    await seedCircle(env, C1, { createdAt: t - 3 * DAY - SEC });
    await seedMirror(env, C1, 'n1', BOB, t - 3 * DAY - 2 * HOUR);
    await seedMirrorDrink(env, C1, 'n1', 'd1', t - 3 * DAY - HOUR);
    await assertFails(updateDoc(mNight(as(BOB)), { endedAt: ts(t), endReason: 'button' }));
    await assertFails(updateDoc(mNight(as(BOB)), { checkedInAt: ts(t) }));
    await assertFails(setDoc(mDrink(as(BOB), C1, 'n1', 'd2'), mirrorDrink(t - MIN)));
    await assertFails(updateDoc(mDrink(as(BOB)), { name: 'x' }));
    await assertSucceeds(getDoc(mNight(as(ALICE)))); // members can still read (CONTRACTS "After a circle ends")
    await assertSucceeds(getDoc(mDrink(as(ALICE))));
    await assertSucceeds(deleteDoc(mDrink(as(BOB)))); // deletes stay allowed (Claire 2e)
  });
});
