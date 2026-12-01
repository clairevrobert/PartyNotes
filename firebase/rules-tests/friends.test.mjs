// Stretch 1 rules tests: usernames, friends, invites, night summaries.
// Expected outcomes come from docs/CONTRACTS.md section 3, "Stretch 1: usernames, friends,
// invites, night summaries" (tests S1-1 .. S1-26 in that list), NOT from the rules under test.
// [S1-n] in a test title is the contract's test number. Where a test also covers a line of the
// access table or behavior list, the comment says which.
//
// Time: the emulator uses the real clock and it cannot be pinned. Boundaries use 2 s inside
// (allow) and 1 s beyond (deny). No sleeping.
import { describe, it, before, after, beforeEach } from 'node:test';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import {
  doc, collection, getDoc, getDocs, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp,
  query, where,
} from 'firebase/firestore';
import {
  SEC, HOUR, DAY, ts, ALICE, BOB, CAROL, DAVE, C1, C2, makeEnv, seed, seedCircle, seedMirror,
  seedSource, seedSourceDrink,
} from './helpers.mjs';

let env;
before(async () => { env = await makeEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

let clients = {};
beforeEach(() => { clients = {}; });
const as = (uid) => (clients[uid] ??= env.authenticatedContext(uid).firestore());
const anon = () => (clients['(anon)'] ??= env.unauthenticatedContext().firestore());

const pairId = (a, b) => [a, b].sort().join('_');
const young = () => Date.now() - HOUR;
const LABELS = ['sober', 'buzzed', 'tipsy', 'drunk', 'veryDrunk', 'blackoutRisk', 'dangerous'];

// ---- seeding helpers (rules disabled) ------------------------------------------------------
const seedUser = (uid, username = uid) =>
  seed(env, (db) => setDoc(doc(db, 'users', uid), { username, displayName: uid, createdAt: ts(Date.now()) }));
const seedName = (name, uid) =>
  seed(env, (db) => setDoc(doc(db, 'usernames', name), { uid, createdAt: ts(Date.now()) }));
const seedRequest = (from, to) =>
  seed(env, (db) => setDoc(doc(db, 'users', to, 'friendRequests', from), { fromUid: from, createdAt: ts(Date.now()) }));
const seedFriends = (a, b) =>
  seed(env, (db) => setDoc(doc(db, 'friendships', pairId(a, b)), { uids: [a, b].sort(), createdAt: ts(Date.now()) }));
const seedHistory = (uid, nightId = 'n1', over = {}) =>
  seed(env, (db) => setDoc(doc(db, 'users', uid, 'history', nightId),
    { startedAt: ts(Date.now() - 3 * HOUR), endedAt: ts(Date.now() - HOUR), peakLabel: 'tipsy', ...over }));
const seedInvite = (to, c, from) =>
  seed(env, (db) => setDoc(doc(db, 'users', to, 'invites', c), { fromUid: from, createdAt: ts(Date.now()) }));
// A finished source night (endedAt set) and a running one.
const endedNight = (uid, id = 'n1') => seedSource(env, uid, id, Date.now() - 3 * HOUR, { endedAt: ts(Date.now() - HOUR), endReason: 'button' });
const runningNight = (uid, id = 'n2') => seedSource(env, uid, id, Date.now() - 2 * HOUR);

// ---- write helpers (what the app sends) ----------------------------------------------------
// Claim a username and set it on the profile in one batch.
function claim(uid, name, { registryUid = uid, createdAt = serverTimestamp(), release = null } = {}) {
  const db = as(uid);
  const b = writeBatch(db);
  if (release) b.delete(doc(db, 'usernames', release));
  b.set(doc(db, 'usernames', name), { uid: registryUid, createdAt });
  b.set(doc(db, 'users', uid), { username: name, displayName: uid, createdAt: ts(Date.now()) });
  return b.commit();
}
const sendRequest = (from, to, over = {}) =>
  setDoc(doc(as(from), 'users', to, 'friendRequests', from), { fromUid: from, createdAt: serverTimestamp(), ...over });
function accept(me, other, { id = pairId(me, other), uids = [me, other].sort(), extraDeletes = [] } = {}) {
  const db = as(me);
  const b = writeBatch(db);
  b.set(doc(db, 'friendships', id), { uids, createdAt: serverTimestamp() });
  b.delete(doc(db, 'users', me, 'friendRequests', other));
  for (const [owner, from] of extraDeletes) b.delete(doc(db, 'users', owner, 'friendRequests', from));
  return b.commit();
}
const writeHistory = (uid, as_, nightId = 'n1', over = {}) =>
  setDoc(doc(as(as_), 'users', uid, 'history', nightId),
    { startedAt: ts(Date.now() - 3 * HOUR), endedAt: ts(Date.now() - HOUR), peakLabel: 'tipsy', ...over });
const invite = (to, c, as_, over = {}) =>
  setDoc(doc(as(as_), 'users', to, 'invites', c), { fromUid: as_, createdAt: serverTimestamp(), ...over });

describe('usernames registry', () => {
  it('[S1-1] a user can claim a username together with users/{uid}.username in one batch', async () => {
    await assertSucceeds(claim(ALICE, 'alice'));
    const reg = await getDoc(doc(as(ALICE), 'usernames', 'alice'));
    if (!reg.exists() || reg.data().uid !== ALICE) throw new Error('registry document missing or wrong uid');
  });

  it('[S1-2] a second user cannot claim a name that already exists', async () => {
    await seedUser(BOB, 'taken');
    await seedName('taken', BOB);
    await assertFails(claim(ALICE, 'taken'));
    await assertSucceeds(claim(ALICE, 'free_name')); // nearest allow: a different name
  });

  it('[S1-3] a registry document with someone else\'s uid is rejected', async () => {
    await assertFails(claim(BOB, 'zed', { registryUid: ALICE }));
    await assertSucceeds(claim(BOB, 'zed')); // nearest allow: own uid
  });

  it('[S1-3] a standalone registry document with someone else\'s uid is rejected, even when my profile already names it', async () => {
    await seedUser(BOB, 'zed'); // BOB\'s profile already says zed, so only the registry uid check can stop this
    await assertFails(setDoc(doc(as(BOB), 'usernames', 'zed'), { uid: ALICE, createdAt: serverTimestamp() }));
    await assertSucceeds(setDoc(doc(as(BOB), 'usernames', 'zed'), { uid: BOB, createdAt: serverTimestamp() }));
  });

  it('[S1-4] a registry document without the matching users/{uid}.username, and a username without a registry document, are rejected', async () => {
    await seedUser(ALICE, 'old_name');
    // registry alone
    await assertFails(setDoc(doc(as(ALICE), 'usernames', 'solo'), { uid: ALICE, createdAt: serverTimestamp() }));
    // username alone (no registry document for it)
    await assertFails(setDoc(doc(as(ALICE), 'users', ALICE), { username: 'ghost', displayName: 'a', createdAt: ts(Date.now()) }));
    await assertFails(updateDoc(doc(as(ALICE), 'users', ALICE), { username: 'ghost' }));
    // registry for one name, profile pointing at another
    const b = writeBatch(as(ALICE));
    b.set(doc(as(ALICE), 'usernames', 'one'), { uid: ALICE, createdAt: serverTimestamp() });
    b.set(doc(as(ALICE), 'users', ALICE), { username: 'two', displayName: 'a', createdAt: ts(Date.now()) });
    await assertFails(b.commit());
    // another person's registry document does not count for my username
    await seedName('bobs', BOB);
    await assertFails(updateDoc(doc(as(ALICE), 'users', ALICE), { username: 'bobs' }));
  });

  it('[S1-5] a name with uppercase, under 3 or over 20 characters, or other characters is rejected (3 and 20 allowed)', async () => {
    for (const bad of ['Alice', 'ab', 'a'.repeat(21), 'al ice', 'al-ice', 'al.ice', 'ali@ce']) {
      await assertFails(claim(CAROL, bad));
    }
    await assertSucceeds(claim(ALICE, 'abc'));
    await assertSucceeds(claim(BOB, 'a'.repeat(20)));
    await assertSucceeds(claim(DAVE, 'a_1')); // digits and underscore allowed
  });

  it('[S1-6] exact get works for a signed-in user; a list, a query and a signed-out get fail', async () => {
    await seedName('alice', ALICE);
    await assertSucceeds(getDoc(doc(as(BOB), 'usernames', 'alice')));
    await assertSucceeds(getDoc(doc(as(ALICE), 'usernames', 'alice')));
    await assertFails(getDocs(collection(as(BOB), 'usernames')));
    await assertFails(getDocs(query(collection(as(BOB), 'usernames'), where('uid', '==', ALICE))));
    await assertFails(getDoc(doc(anon(), 'usernames', 'alice')));
  });

  it('[S1-7] the owner can delete a registry document; another user cannot; nobody can update one', async () => {
    await seedName('alice', ALICE);
    await assertFails(deleteDoc(doc(as(BOB), 'usernames', 'alice')));
    await assertFails(updateDoc(doc(as(ALICE), 'usernames', 'alice'), { uid: ALICE }));
    await assertFails(updateDoc(doc(as(BOB), 'usernames', 'alice'), { uid: BOB }));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'usernames', 'alice')));
  });

  it('[S1-8] renaming in one batch works and frees the old name; taking someone else\'s name in that batch fails', async () => {
    await seedUser(ALICE, 'alice'); await seedName('alice', ALICE);
    await seedUser(BOB, 'bobby'); await seedName('bobby', BOB);
    await assertFails(claim(ALICE, 'bobby', { release: 'alice' })); // deny first: name is BOB's
    await assertSucceeds(claim(ALICE, 'alicia', { release: 'alice' }));
    await assertSucceeds(claim(CAROL, 'alice')); // the old name is free now
  });

  it('[S1-9] a registry createdAt other than the server time is rejected', async () => {
    await assertFails(claim(ALICE, 'alice', { createdAt: ts(Date.now() - DAY) }));
    await assertFails(claim(ALICE, 'alice', { createdAt: ts(Date.now() + DAY) }));
    await assertSucceeds(claim(ALICE, 'alice'));
  });

  it('[S1-10] get users/{uid} works for a signed-in user; listing or querying users fails', async () => {
    await seedUser(ALICE, 'alice'); await seedUser(BOB, 'bob');
    await assertSucceeds(getDoc(doc(as(CAROL), 'users', ALICE)));
    await assertFails(getDocs(collection(as(CAROL), 'users')));
    await assertFails(getDocs(query(collection(as(CAROL), 'users'), where('username', '==', 'alice'))));
    await assertFails(getDoc(doc(anon(), 'users', ALICE)));
  });
});

describe('friend requests and friendships', () => {
  it('[S1-11] a user can send a request; both people can read it; a third person cannot', async () => {
    await assertSucceeds(sendRequest(ALICE, BOB));
    await assertSucceeds(getDoc(doc(as(BOB), 'users', BOB, 'friendRequests', ALICE)));
    await assertSucceeds(getDoc(doc(as(ALICE), 'users', BOB, 'friendRequests', ALICE)));
    await assertSucceeds(getDocs(collection(as(BOB), 'users', BOB, 'friendRequests')));
    await assertFails(getDoc(doc(as(CAROL), 'users', BOB, 'friendRequests', ALICE)));
    await assertFails(getDocs(collection(as(CAROL), 'users', BOB, 'friendRequests')));
  });

  it('[S1-12] a forged fromUid, a request to yourself, and a request in another person\'s name are rejected', async () => {
    await assertFails(sendRequest(ALICE, BOB, { fromUid: CAROL }));
    await assertFails(setDoc(doc(as(ALICE), 'users', BOB, 'friendRequests', CAROL), { fromUid: CAROL, createdAt: serverTimestamp() }));
    // The request id is the sender's identity (the recipient reads it): ALICE cannot file one under CAROL's id,
    // even with her own uid in the data.
    await assertFails(setDoc(doc(as(ALICE), 'users', BOB, 'friendRequests', CAROL), { fromUid: ALICE, createdAt: serverTimestamp() }));
    await assertFails(sendRequest(ALICE, ALICE));
    await assertFails(setDoc(doc(as(ALICE), 'users', CAROL, 'friendRequests', BOB), { fromUid: BOB, createdAt: serverTimestamp() }));
    await assertSucceeds(sendRequest(ALICE, CAROL)); // nearest allow
  });

  it('[S1-13] the recipient can accept: friendship created and request deleted in one batch', async () => {
    await seedRequest(ALICE, BOB);
    await assertSucceeds(accept(BOB, ALICE));
    const f = await getDoc(doc(as(ALICE), 'friendships', pairId(ALICE, BOB)));
    if (!f.exists()) throw new Error('friendship missing');
    const r = await getDoc(doc(as(BOB), 'users', BOB, 'friendRequests', ALICE));
    if (r.exists()) throw new Error('request should be deleted');
  });

  it('[S1-14] the sender, a third person, a wrong pairId or uids, and no request all fail to create a friendship', async () => {
    await seedRequest(ALICE, BOB);
    await assertFails(accept(ALICE, BOB));                         // the sender
    await assertFails(setDoc(doc(as(CAROL), 'friendships', pairId(ALICE, BOB)), { uids: [ALICE, BOB], createdAt: serverTimestamp() })); // third person
    await assertFails(accept(BOB, ALICE, { id: 'bob_alice' }));    // wrong pairId (not sorted)
    await assertFails(accept(BOB, ALICE, { id: 'alice_carol' }));  // pairId that is not mine
    await assertFails(accept(BOB, ALICE, { uids: [ALICE, CAROL] })); // uids do not match the id
    await assertFails(accept(BOB, ALICE, { uids: [ALICE, BOB, CAROL] }));
    await assertFails(accept(BOB, CAROL));                         // no request from CAROL
    // CAROL holds a request from ALICE; she still cannot make ALICE and BOB friends.
    await seedRequest(ALICE, CAROL);
    await assertFails(setDoc(doc(as(CAROL), 'friendships', pairId(ALICE, BOB)), { uids: [ALICE, BOB], createdAt: serverTimestamp() }));
    await assertSucceeds(accept(BOB, ALICE));                      // nearest allow
  });

  it('[S1-15] both friends can read the friendship and query array-contains me; a third person cannot', async () => {
    await seedFriends(ALICE, BOB);
    const id = pairId(ALICE, BOB);
    await assertSucceeds(getDoc(doc(as(ALICE), 'friendships', id)));
    await assertSucceeds(getDoc(doc(as(BOB), 'friendships', id)));
    await assertSucceeds(getDocs(query(collection(as(ALICE), 'friendships'), where('uids', 'array-contains', ALICE))));
    await assertSucceeds(getDocs(query(collection(as(BOB), 'friendships'), where('uids', 'array-contains', BOB))));
    await assertSucceeds(getDocs(query(collection(as(CAROL), 'friendships'), where('uids', 'array-contains', CAROL)))); // empty, allowed
    await assertFails(getDoc(doc(as(CAROL), 'friendships', id)));
    await assertFails(getDocs(query(collection(as(CAROL), 'friendships'), where('uids', 'array-contains', ALICE))));
    await assertFails(getDocs(collection(as(CAROL), 'friendships')));
  });

  it('[S1-16] either friend can unfriend; a third person cannot; nobody can update a friendship', async () => {
    await seedFriends(ALICE, BOB);
    const id = pairId(ALICE, BOB);
    await assertFails(deleteDoc(doc(as(CAROL), 'friendships', id)));
    await assertFails(updateDoc(doc(as(ALICE), 'friendships', id), { createdAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(as(BOB), 'friendships', id), { uids: [BOB, CAROL] }));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'friendships', id)));
    await seedFriends(ALICE, BOB);
    await assertSucceeds(deleteDoc(doc(as(BOB), 'friendships', id)));
  });

  it('[S1-17] decline (recipient) and cancel (sender) work; a third person cannot delete', async () => {
    await seedRequest(ALICE, BOB);
    await assertFails(deleteDoc(doc(as(CAROL), 'users', BOB, 'friendRequests', ALICE)));
    await assertSucceeds(deleteDoc(doc(as(BOB), 'users', BOB, 'friendRequests', ALICE)));
    await seedRequest(ALICE, BOB);
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'users', BOB, 'friendRequests', ALICE)));
    await seedRequest(ALICE, BOB);
    await assertFails(updateDoc(doc(as(ALICE), 'users', BOB, 'friendRequests', ALICE), { createdAt: serverTimestamp() })); // no updates
  });

  it('[S1-18] a request to someone who is already a friend is rejected, in either direction', async () => {
    await seedFriends(ALICE, BOB);
    await assertFails(sendRequest(ALICE, BOB));
    await assertFails(sendRequest(BOB, ALICE));
    await assertSucceeds(sendRequest(ALICE, CAROL)); // nearest allow: not a friend
  });

  it('[S1-19] crossing requests end as one friendship', async () => {
    await seedRequest(ALICE, BOB);
    await assertSucceeds(sendRequest(BOB, ALICE)); // allowed: not yet friends
    // BOB accepts and clears both requests in one batch (the app does this on a crossing).
    await assertSucceeds(accept(BOB, ALICE, { extraDeletes: [[ALICE, BOB]] }));
    for (const [owner, from] of [[BOB, ALICE], [ALICE, BOB]]) {
      const r = await getDoc(doc(as(owner), 'users', owner, 'friendRequests', from));
      if (r.exists()) throw new Error(`request ${from}->${owner} should be gone`);
    }
    await assertFails(accept(ALICE, BOB)); // a second friendship document cannot be made or changed
  });
});

describe('night summaries (users/{uid}/history/{nightId})', () => {
  it('[S1-20] the owner can create a summary for an ended night, alone or in the end-of-night batch; nobody else can; a running night is rejected', async () => {
    await endedNight(ALICE, 'n1');
    await runningNight(ALICE, 'n2');
    await seedFriends(ALICE, BOB);
    await assertSucceeds(writeHistory(ALICE, ALICE, 'n1'));
    await assertFails(writeHistory(ALICE, BOB, 'n1'));      // even a friend
    await assertFails(writeHistory(ALICE, CAROL, 'n1'));
    await assertFails(writeHistory(ALICE, ALICE, 'n2'));    // night still running
    await assertFails(writeHistory(ALICE, ALICE, 'n9'));    // no such source night
    // ending the night and writing the summary in the same batch
    const b = writeBatch(as(ALICE));
    b.update(doc(as(ALICE), 'users', ALICE, 'nights', 'n2'), { endedAt: ts(Date.now()), endReason: 'button' });
    b.set(doc(as(ALICE), 'users', ALICE, 'history', 'n2'), { startedAt: ts(Date.now() - 2 * HOUR), endedAt: ts(Date.now()), peakLabel: 'buzzed' });
    await assertSucceeds(b.commit());
  });

  it('[S1-21] a friend can read and list a friend\'s summaries; a non-friend, a requester and a former friend cannot', async () => {
    await seedFriends(ALICE, BOB);
    await seedHistory(ALICE);
    await seedRequest(DAVE, ALICE);
    await assertSucceeds(getDoc(doc(as(ALICE), 'users', ALICE, 'history', 'n1')));
    await assertSucceeds(getDoc(doc(as(BOB), 'users', ALICE, 'history', 'n1')));
    await assertSucceeds(getDocs(collection(as(BOB), 'users', ALICE, 'history')));
    await assertFails(getDoc(doc(as(CAROL), 'users', ALICE, 'history', 'n1')));
    await assertFails(getDocs(collection(as(CAROL), 'users', ALICE, 'history')));
    await assertFails(getDoc(doc(as(DAVE), 'users', ALICE, 'history', 'n1')));   // only sent a request
    await assertFails(getDoc(doc(anon(), 'users', ALICE, 'history', 'n1')));
    // unfriend: access ends at once
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'friendships', pairId(ALICE, BOB))));
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'history', 'n1')));
    await assertFails(getDocs(collection(as(BOB), 'users', ALICE, 'history')));
  });

  it('[S1-22] a friend still cannot read the private profile, source nights and drinks, circle mirrors or circles', async () => {
    await seedFriends(ALICE, BOB);
    await seed(env, (db) => setDoc(doc(db, 'users', ALICE, 'private', 'profile'), { weightLbs: 125, sex: 'female', updatedAt: ts(Date.now()) }));
    await seedUser(ALICE);
    await endedNight(ALICE, 'n1');
    await seedSourceDrink(env, ALICE, 'n1', 'd1', Date.now() - 2 * HOUR);
    await seedCircle(env, C1, { members: [ALICE], createdAt: young() }); // BOB is not a member
    await seedMirror(env, C1, 'n1', ALICE, Date.now() - 3 * HOUR);
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'private', 'profile')));
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'nights', 'n1')));
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'nights', 'n1', 'drinks', 'd1')));
    await assertFails(getDocs(collection(as(BOB), 'users', ALICE, 'nights')));
    await assertFails(getDoc(doc(as(BOB), 'circles', C1)));
    await assertFails(getDoc(doc(as(BOB), 'circles', C1, 'nights', 'n1')));
    await assertSucceeds(getDoc(doc(as(BOB), 'users', ALICE))); // public profile only (get)
  });

  it('[S1-23] a summary with any other key, or a peakLabel outside the 7 values, is rejected (all 7 labels allowed)', async () => {
    await endedNight(ALICE, 'n1');
    for (const extra of [{ bac: 0.12 }, { weightLbs: 125 }, { sex: 'female' }, { email: 'a@example.test' },
                         { circleIds: ['AAAAAAAA'] }, { grams: 56 }, { snapshot: { bac: 0.1 } }]) {
      await assertFails(writeHistory(ALICE, ALICE, 'n1', extra));
    }
    for (const bad of ['party', 'Tipsy', 'veryDrunk ', '', 0.1, null]) {
      await assertFails(writeHistory(ALICE, ALICE, 'n1', { peakLabel: bad }));
    }
    for (const label of LABELS) await assertSucceeds(writeHistory(ALICE, ALICE, 'n1', { peakLabel: label }));
  });

  it('[S1-24] only the owner can update or delete a summary', async () => {
    await seedFriends(ALICE, BOB);
    await endedNight(ALICE, 'n1'); // a summary can only be written for an ended night
    await seedHistory(ALICE);
    await assertFails(updateDoc(doc(as(BOB), 'users', ALICE, 'history', 'n1'), { peakLabel: 'sober' }));
    await assertFails(updateDoc(doc(as(CAROL), 'users', ALICE, 'history', 'n1'), { peakLabel: 'sober' }));
    await assertFails(deleteDoc(doc(as(BOB), 'users', ALICE, 'history', 'n1')));
    await assertFails(deleteDoc(doc(as(CAROL), 'users', ALICE, 'history', 'n1')));
    await assertSucceeds(updateDoc(doc(as(ALICE), 'users', ALICE, 'history', 'n1'), { peakLabel: 'drunk' }));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'users', ALICE, 'history', 'n1')));
  });
});

describe('circle invites (users/{uid}/invites/{circleId})', () => {
  it('[S1-25] a member can invite a friend; a non-friend, a non-member and a forged sender cannot; a third person cannot read; no invite once the circle is 3 days old', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE, BOB], createdAt: young() });
    await seedFriends(ALICE, CAROL);     // CAROL is ALICE's friend, not BOB's
    await seedFriends(CAROL, DAVE);      // DAVE is CAROL's friend but not a member of C1
    await assertFails(invite(CAROL, C1, BOB));                       // member, but not CAROL's friend
    await assertFails(invite(CAROL, C1, DAVE));                      // friend, but not a member
    await assertFails(invite(CAROL, C1, ALICE, { fromUid: BOB }));   // forged sender
    await assertFails(invite(DAVE, C1, ALICE));                      // member, but not DAVE's friend
    await assertSucceeds(invite(CAROL, C1, ALICE));
    await assertSucceeds(getDoc(doc(as(CAROL), 'users', CAROL, 'invites', C1)));   // recipient
    await assertSucceeds(getDoc(doc(as(ALICE), 'users', CAROL, 'invites', C1)));   // sender
    await assertFails(getDoc(doc(as(DAVE), 'users', CAROL, 'invites', C1)));       // third person
    await assertFails(getDocs(collection(as(DAVE), 'users', CAROL, 'invites')));
    await assertFails(updateDoc(doc(as(ALICE), 'users', CAROL, 'invites', C1), { createdAt: serverTimestamp() }));
    // deletes: recipient or sender only
    await assertFails(deleteDoc(doc(as(DAVE), 'users', CAROL, 'invites', C1)));
    await assertSucceeds(deleteDoc(doc(as(CAROL), 'users', CAROL, 'invites', C1)));
    await assertSucceeds(invite(CAROL, C1, ALICE));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'users', CAROL, 'invites', C1)));
    // circle age: 3 days + 1 s denied, 3 days - 2 s allowed
    const t = Date.now();
    await seedCircle(env, 'OLDOLD11', { members: [ALICE], createdAt: t - 3 * DAY - SEC });
    await seedCircle(env, C2, { members: [ALICE], createdAt: t - 3 * DAY + 2 * SEC });
    await assertFails(invite(CAROL, 'OLDOLD11', ALICE));
    await assertSucceeds(invite(CAROL, C2, ALICE));
  });

  it('[S1-26] an invited person who was removed from the circle still cannot join; an invited person who was not removed can', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE], removed: [CAROL], createdAt: young() });
    await seedFriends(ALICE, CAROL); await seedFriends(ALICE, DAVE);
    await seedInvite(CAROL, C1, ALICE);
    await seedInvite(DAVE, C1, ALICE);
    const join = (uid) => setDoc(doc(as(uid), 'circles', C1, 'members', uid), { displayName: uid, joinedAt: serverTimestamp() });
    await assertFails(join(CAROL));
    await assertSucceeds(join(DAVE));
  });
});
