// Storage rules tests: drinkPhotos/{uid}/{nightId}/{drinkId}.jpg is owner only
// (docs/CONTRACTS.md section 3 "Storage" and the access table row "drinkPhotos/...").
import { describe, it, before, after } from 'node:test';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { ref, uploadBytes, getBytes, deleteObject } from 'firebase/storage';
import { makeEnv, ALICE, BOB } from './helpers.mjs';

let env;
before(async () => { env = await makeEnv({ firestore: false, storage: true }); });
after(async () => { await env.cleanup(); });

const bytes = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);
const as = (uid) => env.authenticatedContext(uid).storage();
const photo = (st, uid = ALICE, n = 'n1', d = 'd1') => ref(st, `drinkPhotos/${uid}/${n}/${d}.jpg`);

describe('drinkPhotos/{uid}/{nightId}/{drinkId}.jpg', () => {
  it('the owner can upload, read and delete their own photo', async () => {
    await assertSucceeds(uploadBytes(photo(as(ALICE)), bytes, { contentType: 'image/jpeg' }));
    await assertSucceeds(getBytes(photo(as(ALICE))));
    await assertSucceeds(deleteObject(photo(as(ALICE))));
  });

  it('nobody else can read, write or delete it: not another user (even a circle member), not signed-out clients', async () => {
    await assertSucceeds(uploadBytes(photo(as(ALICE), ALICE, 'n2', 'd2'), bytes, { contentType: 'image/jpeg' }));
    const anon = env.unauthenticatedContext().storage();
    for (const st of [as(BOB), anon]) {
      await assertFails(getBytes(photo(st, ALICE, 'n2', 'd2')));
      await assertFails(uploadBytes(photo(st, ALICE, 'n2', 'd2'), bytes, { contentType: 'image/jpeg' }));
      await assertFails(uploadBytes(photo(st, ALICE, 'n3', 'd3'), bytes, { contentType: 'image/jpeg' }));
      await assertFails(deleteObject(photo(st, ALICE, 'n2', 'd2')));
    }
  });

  it('every other path is denied, even for a signed-in user', async () => {
    await assertFails(uploadBytes(ref(as(ALICE), 'somewhere/else.jpg'), bytes, { contentType: 'image/jpeg' }));
    await assertFails(uploadBytes(ref(as(ALICE), `posts/${ALICE}/p1.jpg`), bytes, { contentType: 'image/jpeg' }));
  });
});
