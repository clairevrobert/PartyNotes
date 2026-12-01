// The seed script (firebase/seed.mjs, CONTRACTS section 5) creates Alice, Bob and a third
// non-friend member. Check that its data behaves under the real rules: the seeded weight and
// sex are readable only by their owner, and the seeded circle is readable only by its members.
import { describe, it, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, getDoc, getDocs, collection, query, where } from 'firebase/firestore';
import { makeEnv } from './helpers.mjs';
import { seedDemo } from '../seed.mjs';

let env, uids, circle;
before(async () => {
  env = await makeEnv();
  await env.clearFirestore();
  ({ uids, circle } = await seedDemo({
    authPort: Number(process.env.PN_AUTH_PORT || 9599),
    firestorePort: Number(process.env.PN_FIRESTORE_PORT || 8580),
    project: process.env.PN_RULES_PROJECT || 'demo-pn-rules',
  }));
});
after(async () => { await env.cleanup(); });

describe('seed script (Alice, Bob, Carol)', () => {
  it('creates three distinct accounts and a circle with all three as members', async () => {
    assert.equal(new Set(Object.values(uids)).size, 3);
    const db = env.authenticatedContext(uids.alice).firestore();
    const members = await assertSucceeds(getDocs(collection(db, 'circles', circle, 'members')));
    assert.deepEqual(members.docs.map((d) => d.id).sort(), Object.values(uids).sort());
  });

  it('each seeded weight and sex is readable only by its owner; the public profile has neither', async () => {
    for (const [owner, ownerUid] of Object.entries(uids)) {
      await assertSucceeds(getDoc(doc(env.authenticatedContext(ownerUid).firestore(), 'users', ownerUid, 'private', 'profile')));
      for (const [other, otherUid] of Object.entries(uids)) {
        if (other === owner) continue; // everyone here is in the same circle
        await assertFails(getDoc(doc(env.authenticatedContext(otherUid).firestore(), 'users', ownerUid, 'private', 'profile')));
      }
      await assertFails(getDoc(doc(env.authenticatedContext('stranger').firestore(), 'users', ownerUid, 'private', 'profile')));
      const pub = await assertSucceeds(getDoc(doc(env.authenticatedContext(uids.carol).firestore(), 'users', ownerUid)));
      assert.deepEqual(Object.keys(pub.data()).sort(), ['createdAt', 'displayName', 'username']);
    }
  });

  it('the seeded circle is readable by its members and not by a stranger', async () => {
    await assertSucceeds(getDoc(doc(env.authenticatedContext(uids.carol).firestore(), 'circles', circle)));
    await assertFails(getDoc(doc(env.authenticatedContext('stranger').firestore(), 'circles', circle)));
  });

  it('usernames resolve to the right uid by an exact lookup, and cannot be listed', async () => {
    const carol = env.authenticatedContext(uids.carol).firestore();
    for (const [key, uid] of Object.entries(uids)) {
      const reg = await assertSucceeds(getDoc(doc(carol, 'usernames', key)));
      assert.equal(reg.data().uid, uid);
    }
    await assertFails(getDocs(collection(carol, 'usernames')));
  });

  it('Alice and Bob are friends: each sees the other\'s night summary, Carol sees neither', async () => {
    const as = (u) => env.authenticatedContext(uids[u]).firestore();
    const hist = (owner) => doc(as('carol'), 'users', uids[owner], 'history', 'seed-night');
    for (const [viewer, owner] of [['bob', 'alice'], ['alice', 'bob'], ['alice', 'alice']]) {
      const snap = await assertSucceeds(getDoc(doc(as(viewer), 'users', uids[owner], 'history', 'seed-night')));
      assert.deepEqual(Object.keys(snap.data()).sort(), ['endedAt', 'peakLabel', 'startedAt']);
    }
    await assertFails(getDoc(hist('alice')));
    await assertFails(getDoc(hist('bob')));
    const mine = await assertSucceeds(getDocs(query(collection(as('alice'), 'friendships'), where('uids', 'array-contains', uids.alice))));
    assert.equal(mine.size, 1);
    const carols = await assertSucceeds(getDocs(query(collection(as('carol'), 'friendships'), where('uids', 'array-contains', uids.carol))));
    assert.equal(carols.size, 0);
  });
});
