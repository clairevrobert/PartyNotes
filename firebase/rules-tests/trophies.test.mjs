// Stretch 1b rules tests: circle names, trophies, invite circle names.
// Expected outcomes come from docs/CONTRACTS.md section 3, "Stretch 1b: circle names, trophies"
// (tests T-1 .. T-13 in that list), NOT from the rules under test. [T-n] in a title is the
// contract's test number. No sleeping; the emulator clock cannot be pinned.
import { describe, it, before, after, beforeEach } from 'node:test';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import {
  doc, collection, getDoc, getDocs, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp,
} from 'firebase/firestore';
import {
  HOUR, ts, ALICE, BOB, CAROL, DAVE, C1, makeEnv, seed, seedCircle, seedSource,
} from './helpers.mjs';

let env;
before(async () => { env = await makeEnv(); });
after(async () => { await env.cleanup(); });
beforeEach(async () => { await env.clearFirestore(); });

let clients = {};
beforeEach(() => { clients = {}; });
const as = (uid) => (clients[uid] ??= env.authenticatedContext(uid).firestore());

const pairId = (a, b) => [a, b].sort().join('_');
const young = () => Date.now() - HOUR;
const TROPHIES = ['untouched_liver', 'hydro_homie', 'buzzing_for_joy', 'goldilocks_zone',
  'heavyweight_champion', 'speedrunner', 'early_checkout', 'cinderella_award', 'last_call_legend'];

const seedFriends = (a, b) =>
  seed(env, (db) => setDoc(doc(db, 'friendships', pairId(a, b)), { uids: [a, b].sort(), createdAt: ts(Date.now()) }));
const seedRequest = (from, to) =>
  seed(env, (db) => setDoc(doc(db, 'users', to, 'friendRequests', from), { fromUid: from, createdAt: ts(Date.now()) }));
const endedNight = (uid, id = 'n1') =>
  seedSource(env, uid, id, Date.now() - 3 * HOUR, { endedAt: ts(Date.now() - HOUR), endReason: 'button' });
const runningNight = (uid, id = 'n2') => seedSource(env, uid, id, Date.now() - 2 * HOUR);
const seedTrophy = (uid, nightId = 'n1', trophyId = 'hydro_homie') =>
  seed(env, (db) => setDoc(doc(db, 'users', uid, 'trophies', `${nightId}_${trophyId}`), { trophyId, nightId, earnedAt: ts(Date.now()) }));

const trophyRef = (db, uid, nightId, trophyId) => doc(db, 'users', uid, 'trophies', `${nightId}_${trophyId}`);
const award = (uid, as_, nightId = 'n1', trophyId = 'hydro_homie', over = {}, id = `${nightId}_${trophyId}`) =>
  setDoc(doc(as(as_), 'users', uid, 'trophies', id), { trophyId, nightId, earnedAt: serverTimestamp(), ...over });

const createCircle = (uid, id, over = {}) =>
  setDoc(doc(as(uid), 'circles', id), { creatorUid: uid, createdAt: serverTimestamp(), ...over });
// The creator's member document in the same batch, as the app does.
function createCircleBatch(uid, id, over = {}) {
  const db = as(uid), b = writeBatch(db);
  b.set(doc(db, 'circles', id), { creatorUid: uid, createdAt: serverTimestamp(), ...over });
  b.set(doc(db, 'circles', id, 'members', uid), { displayName: uid, joinedAt: serverTimestamp() });
  return b.commit();
}

describe('circle names', () => {
  it('[T-1] a circle can be created with a name of 1 to 40 characters (1 and 40 allowed)', async () => {
    await assertSucceeds(createCircleBatch(ALICE, 'AAAAAAA1', { name: 'x' }));
    await assertSucceeds(createCircleBatch(ALICE, 'AAAAAAA2', { name: 'y'.repeat(40) }));
    await assertSucceeds(createCircleBatch(ALICE, 'AAAAAAA3', { name: 'Claire’s Party Circle' }));
    const snap = await assertSucceeds(getDoc(doc(as(ALICE), 'circles', 'AAAAAAA1')));
    assertEqualValue(snap.data().name, 'x');
  });

  it('[T-2] a missing name, an empty name, a name over 40 characters, a non-string name, a null name and an extra key are rejected', async () => {
    await assertFails(createCircleBatch(ALICE, 'BBBBBB00'));                          // no name at all
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB1', { name: '' }));
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB2', { name: 'z'.repeat(41) }));
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB3', { name: 12345 }));
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB4', { name: null }));
    await assertFails(createCircleBatch(ALICE, 'BBBBBB41', { name: ['x'] }));          // a list has a size() too
    await assertFails(createCircleBatch(ALICE, 'BBBBBB42', { name: { a: 1 } }));       // and so does a map
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB5', { name: 'ok', nickname: 'extra' }));
    await assertFails(createCircleBatch(ALICE, 'BBBBBBB6', { extra: 1 }));
  });

  it('[T-3] a member can read the circle name; a non-member cannot', async () => {
    await createCircleBatch(ALICE, 'CCCCCCC1', { name: 'Fiesta' });
    await seed(env, (db) => setDoc(doc(db, 'circles', 'CCCCCCC1', 'members', BOB), { displayName: BOB, joinedAt: ts(Date.now()) }));
    await assertSucceeds(getDoc(doc(as(ALICE), 'circles', 'CCCCCCC1')));
    await assertSucceeds(getDoc(doc(as(BOB), 'circles', 'CCCCCCC1')));
    await assertFails(getDoc(doc(as(CAROL), 'circles', 'CCCCCCC1')));
  });

  it('[T-4] nobody can update a circle name, including the creator', async () => {
    await createCircleBatch(ALICE, 'DDDDDDD1', { name: 'Fiesta' });
    await assertFails(updateDoc(doc(as(ALICE), 'circles', 'DDDDDDD1'), { name: 'Renamed' }));
    await assertFails(updateDoc(doc(as(BOB), 'circles', 'DDDDDDD1'), { name: 'Renamed' }));
    await assertFails(setDoc(doc(as(ALICE), 'circles', 'DDDDDDD1'), { creatorUid: ALICE, createdAt: serverTimestamp(), name: 'Renamed' }));
  });
});

describe('trophies (users/{uid}/trophies/{nightId_trophyId})', () => {
  it('[T-5] the owner can create a trophy for a night that has ended, alone or in the end-of-night batch', async () => {
    await endedNight(ALICE, 'n1');
    await runningNight(ALICE, 'n2');
    await assertSucceeds(award(ALICE, ALICE, 'n1', 'hydro_homie'));
    for (const t of TROPHIES) if (t !== 'hydro_homie') await assertSucceeds(award(ALICE, ALICE, 'n1', t));   // all 9 ids are allowed
    const db = as(ALICE), b = writeBatch(db);
    b.update(doc(db, 'users', ALICE, 'nights', 'n2'), { endedAt: ts(Date.now()), endReason: 'button' });
    b.set(trophyRef(db, ALICE, 'n2', 'cinderella_award'), { trophyId: 'cinderella_award', nightId: 'n2', earnedAt: serverTimestamp() });
    await assertSucceeds(b.commit());
  });

  it('[T-6] a trophy for a night still running, for a night that does not exist, or written by anyone else is rejected', async () => {
    await endedNight(ALICE, 'n1');
    await runningNight(ALICE, 'n2');
    await seedFriends(ALICE, BOB);
    await assertFails(award(ALICE, ALICE, 'n2'));          // still running
    await assertFails(award(ALICE, ALICE, 'n9'));          // no such night
    await assertFails(award(ALICE, BOB, 'n1'));            // a friend
    await assertFails(award(ALICE, CAROL, 'n1'));          // a stranger
    await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), 'users', ALICE, 'trophies', 'n1_hydro_homie'),
      { trophyId: 'hydro_homie', nightId: 'n1', earnedAt: serverTimestamp() }));
    // Alice cannot use Bob's ended night either: the night must be in HER own nights.
    await endedNight(BOB, 'nb');
    await assertFails(award(ALICE, ALICE, 'nb'));
  });

  it('[T-7] an unknown trophyId, an extra key, a missing key, or a wrong awardId is rejected', async () => {
    await endedNight(ALICE, 'n1');
    await assertFails(award(ALICE, ALICE, 'n1', 'party_animal'));
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', { bac: 0.12 }));       // a BAC number
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', { grams: 40 }));
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', { circleId: C1 }));
    await assertFails(setDoc(doc(as(ALICE), 'users', ALICE, 'trophies', 'n1_hydro_homie'), { trophyId: 'hydro_homie', earnedAt: serverTimestamp() }));
    await assertFails(setDoc(doc(as(ALICE), 'users', ALICE, 'trophies', 'n1_hydro_homie'), { nightId: 'n1', earnedAt: serverTimestamp() }));
    await assertFails(setDoc(doc(as(ALICE), 'users', ALICE, 'trophies', 'n1_hydro_homie'), { trophyId: 'hydro_homie', nightId: 'n1' }));
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', {}, 'whatever'));                      // wrong awardId
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', {}, 'n1_speedrunner'));                // id of another trophy
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', { nightId: 'n7' }));                   // id and nightId disagree
  });

  it('[T-8] an earnedAt other than the server time is rejected', async () => {
    await endedNight(ALICE, 'n1');
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie', { earnedAt: ts(Date.now() - 5 * 24 * HOUR) }));
    await assertFails(award(ALICE, ALICE, 'n1', 'speedrunner', { earnedAt: ts(Date.now() + 5 * 24 * HOUR) }));
    await assertFails(award(ALICE, ALICE, 'n1', 'last_call_legend', { earnedAt: 'yesterday' }));
    await assertSucceeds(award(ALICE, ALICE, 'n1', 'early_checkout'));
  });

  it('[T-9] a second create of the same awardId is rejected, and nobody can update a trophy', async () => {
    await endedNight(ALICE, 'n1');
    await assertSucceeds(award(ALICE, ALICE, 'n1', 'hydro_homie'));
    await assertFails(award(ALICE, ALICE, 'n1', 'hydro_homie'));   // would be an update
    await assertFails(updateDoc(trophyRef(as(ALICE), ALICE, 'n1', 'hydro_homie'), { earnedAt: serverTimestamp() }));
    await seedFriends(ALICE, BOB);
    await assertFails(updateDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie'), { earnedAt: serverTimestamp() }));
  });

  it('[T-10] the owner can read and list trophies; a friend can get and list; a non-friend, a requester and a former friend cannot', async () => {
    await seedFriends(ALICE, BOB);
    await seedTrophy(ALICE);
    await seedRequest(DAVE, ALICE);
    await assertSucceeds(getDoc(trophyRef(as(ALICE), ALICE, 'n1', 'hydro_homie')));
    await assertSucceeds(getDocs(collection(as(ALICE), 'users', ALICE, 'trophies')));
    await assertSucceeds(getDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie')));
    await assertSucceeds(getDocs(collection(as(BOB), 'users', ALICE, 'trophies')));
    await assertFails(getDoc(trophyRef(as(CAROL), ALICE, 'n1', 'hydro_homie')));
    await assertFails(getDocs(collection(as(CAROL), 'users', ALICE, 'trophies')));
    await assertFails(getDoc(trophyRef(as(DAVE), ALICE, 'n1', 'hydro_homie')));     // only sent a request
    await assertFails(getDoc(trophyRef(env.unauthenticatedContext().firestore(), ALICE, 'n1', 'hydro_homie')));
    await assertSucceeds(deleteDoc(doc(as(ALICE), 'friendships', pairId(ALICE, BOB))));   // unfriend
    await assertFails(getDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie')));
    await assertFails(getDocs(collection(as(BOB), 'users', ALICE, 'trophies')));
  });

  it('[T-11] a friend still cannot read the private profile, source nights and drinks, circle mirrors or circles', async () => {
    await seedFriends(ALICE, BOB);
    await seedTrophy(ALICE);
    await endedNight(ALICE, 'n1');
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE], createdAt: young() });
    await seed(env, async (db) => {
      await setDoc(doc(db, 'users', ALICE, 'private', 'profile'), { weightLbs: 150, sex: 'female', updatedAt: ts(Date.now()) });
      await setDoc(doc(db, 'circles', C1, 'nights', 'n1'), { ownerUid: ALICE, startedAt: ts(Date.now() - 3 * HOUR), lastActivityAt: ts(Date.now()), endedAt: null, endReason: null, checkedInAt: null, snapshot: { bac: 0.04, asOf: ts(Date.now()) } });
    });
    await assertSucceeds(getDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie')));   // the one new thing
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'private', 'profile')));
    await assertFails(getDoc(doc(as(BOB), 'users', ALICE, 'nights', 'n1')));
    await assertFails(getDocs(collection(as(BOB), 'users', ALICE, 'nights')));
    await assertFails(getDoc(doc(as(BOB), 'circles', C1)));
    await assertFails(getDoc(doc(as(BOB), 'circles', C1, 'nights', 'n1')));
  });

  it('[T-12] the owner can delete a trophy; a friend and a third person cannot', async () => {
    await seedFriends(ALICE, BOB);
    await seedTrophy(ALICE, 'n1', 'hydro_homie');
    await seedTrophy(ALICE, 'n1', 'speedrunner');
    await assertFails(deleteDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie')));
    await assertFails(deleteDoc(trophyRef(as(CAROL), ALICE, 'n1', 'hydro_homie')));
    await assertSucceeds(deleteDoc(trophyRef(as(ALICE), ALICE, 'n1', 'hydro_homie')));
    const after = await assertSucceeds(getDoc(trophyRef(as(BOB), ALICE, 'n1', 'hydro_homie')));
    if (after.exists()) throw new Error('the trophy should be gone for the friend');
  });
});

describe('invite circle name', () => {
  const invite = (to, c, as_, over = {}) =>
    setDoc(doc(as(as_), 'users', to, 'invites', c), { fromUid: as_, createdAt: serverTimestamp(), ...over });

  it('[T-13] an invite with circleName equal to the circle name works; a different name, a name on a circle with no name, or an extra key is rejected; no circleName still works', async () => {
    await seedCircle(env, C1, { creator: ALICE, members: [ALICE], createdAt: young() });
    await seed(env, (db) => setDoc(doc(db, 'circles', C1), { creatorUid: ALICE, createdAt: ts(young()), name: 'Fiesta' }));
    await seedCircle(env, 'NONAME11', { creator: ALICE, members: [ALICE], createdAt: young() });   // an older circle with no name
    await seedFriends(ALICE, CAROL);
    await assertFails(invite(CAROL, C1, ALICE, { circleName: 'Other' }));
    await assertFails(invite(CAROL, C1, ALICE, { circleName: 'fiesta' }));          // case matters
    await assertFails(invite(CAROL, C1, ALICE, { circleName: 12 }));
    await assertFails(invite(CAROL, C1, ALICE, { circleName: 'Fiesta', code: C1 })); // extra key
    await assertFails(invite(CAROL, 'NONAME11', ALICE, { circleName: 'Anything' })); // circle has no name
    await assertSucceeds(invite(CAROL, C1, ALICE, { circleName: 'Fiesta' }));
    await assertSucceeds(deleteDoc(doc(as(CAROL), 'users', CAROL, 'invites', C1)));
    await assertSucceeds(invite(CAROL, C1, ALICE));                                   // unchanged: no circleName
    await assertSucceeds(invite(CAROL, 'NONAME11', ALICE));
  });
});

function assertEqualValue(a, b) { if (a !== b) throw new Error(`expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`); }
