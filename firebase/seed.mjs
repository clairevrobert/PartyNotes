// Seed script (CONTRACTS section 5): fake accounts Alice, Bob and Carol on the Firebase
// Auth EMULATOR, plus their profiles, their unique usernames (the registry), one party circle
// with all three as members, and a friendship between Alice and Bob with one finished-night
// summary each. Carol is the "third non-friend member": no friends, no shared summaries.
// Used for the demo and by the rules tests.
//
// It only ever talks to 127.0.0.1, so it cannot touch a real Firebase project. It needs no
// credentials. The accounts, weights and sexes below are made up.
//
//   node firebase/seed.mjs                     # Auth 9599, Firestore 8580, project demo-pn-seed
//   PN_AUTH_PORT=9099 PN_FIRESTORE_PORT=8080 PN_PROJECT=<id> node firebase/seed.mjs
//
// Safe to run twice: existing accounts are reused and documents are overwritten.
import { fileURLToPath } from 'node:url';

export const SEED_CIRCLE = 'SEED2345'; // 8 characters from 123456789ABCDEFGHJKLMNPQRSTUVWXYZ
export const SEED_USERS = [
  { key: 'alice', email: 'alice@example.test', displayName: 'Alice', weightLbs: 125, sex: 'female' },
  { key: 'bob', email: 'bob@example.test', displayName: 'Bob', weightLbs: 180, sex: 'male' },
  { key: 'carol', email: 'carol@example.test', displayName: 'Carol', weightLbs: 150, sex: 'female' },
];
const PASSWORD = 'partynotes-demo'; // fake accounts on the emulator only

async function json(res) {
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(`${res.url} -> ${res.status} ${JSON.stringify(body).slice(0, 200)}`);
  return body;
}

async function ensureUser(authBase, u) {
  const post = (path, body) => fetch(`${authBase}/identitytoolkit.googleapis.com/v1/accounts:${path}?key=fake-api-key`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  });
  let res = await post('signUp', { email: u.email, password: PASSWORD, displayName: u.displayName, returnSecureToken: true });
  if (res.status === 400) res = await post('signInWithPassword', { email: u.email, password: PASSWORD, returnSecureToken: true });
  return (await json(res)).localId;
}

const val = (v) => v instanceof Date ? { timestampValue: v.toISOString() }
  : Array.isArray(v) ? { arrayValue: { values: v.map(val) } }
  : typeof v === 'string' ? { stringValue: v } : { doubleValue: v };

export async function seedDemo({
  authPort = Number(process.env.PN_AUTH_PORT || 9599),
  firestorePort = Number(process.env.PN_FIRESTORE_PORT || 8580),
  project = process.env.PN_PROJECT || 'demo-pn-seed',
  now = new Date(),
} = {}) {
  const authBase = `http://127.0.0.1:${authPort}`;
  const fsBase = `http://127.0.0.1:${firestorePort}/v1/projects/${project}/databases/(default)/documents`;
  // "Bearer owner" is the emulator's admin token: it bypasses rules (the emulator only).
  const put = async (path, fields) => json(await fetch(`${fsBase}/${path}`, {
    method: 'PATCH', headers: { 'content-type': 'application/json', authorization: 'Bearer owner' },
    body: JSON.stringify({ fields: Object.fromEntries(Object.entries(fields).map(([k, v]) => [k, val(v)])) }),
  }));

  const uids = {};
  for (const u of SEED_USERS) {
    uids[u.key] = await ensureUser(authBase, u);
    const uid = uids[u.key];
    await put(`users/${uid}`, { username: u.key, displayName: u.displayName, createdAt: now });
    await put(`users/${uid}/private/profile`, { weightLbs: u.weightLbs, sex: u.sex, updatedAt: now });
    await put(`usernames/${u.key}`, { uid, createdAt: now });
  }
  // Alice and Bob are friends (document id = the two uids sorted, joined with "_"). Carol is not.
  const pair = [uids.alice, uids.bob].sort();
  await put(`friendships/${pair.join('_')}`, { uids: pair, createdAt: now });
  // One finished night each, as friends see it: start, end and highest level only.
  const hours = (n) => new Date(now.getTime() + n * 3600 * 1000);
  await put(`users/${uids.alice}/history/seed-night`, { startedAt: hours(-52), endedAt: hours(-47), peakLabel: 'tipsy' });
  await put(`users/${uids.bob}/history/seed-night`, { startedAt: hours(-30), endedAt: hours(-25), peakLabel: 'drunk' });
  await put(`circles/${SEED_CIRCLE}`, { creatorUid: uids.alice, createdAt: now });
  for (const u of SEED_USERS) {
    await put(`circles/${SEED_CIRCLE}/members/${uids[u.key]}`, { displayName: u.displayName, joinedAt: now });
  }
  return { uids, circle: SEED_CIRCLE };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const r = await seedDemo();
  console.log(`Seeded on the emulator: Alice and Bob are friends; circle ${r.circle}, users ${Object.entries(r.uids).map(([k, v]) => `${k}=${v}`).join(' ')}`);
  console.log(`Sign-in (fake): <name>@example.test / ${PASSWORD}`);
}
