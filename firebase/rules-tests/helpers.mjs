// Shared setup for the Firestore and Storage rules tests (Phase 5, checks C and F).
// Runs only against the Local Emulator Suite. Ports and rules paths come from the
// environment (set by scripts/run_rules_tests.sh); defaults are isolated ports.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Timestamp, doc, setDoc } from 'firebase/firestore';

const here = path.dirname(fileURLToPath(import.meta.url));

export const SEC = 1000, MIN = 60 * SEC, HOUR = 60 * MIN, DAY = 24 * HOUR;
export const ts = (ms) => Timestamp.fromMillis(ms);

export const ALICE = 'alice', BOB = 'bob', CAROL = 'carol', DAVE = 'dave';
export const C1 = 'AAAAAAAA', C2 = 'BBBBBBBB';

export async function makeEnv({ firestore = true, storage = false } = {}) {
  const cfg = { projectId: process.env.PN_RULES_PROJECT || 'demo-pn-rules' };
  if (firestore) {
    cfg.firestore = {
      host: '127.0.0.1',
      port: Number(process.env.PN_FIRESTORE_PORT || 8580),
      rules: readFileSync(process.env.PN_FIRESTORE_RULES || path.join(here, '../firestore.rules'), 'utf8'),
    };
  }
  if (storage) {
    cfg.storage = {
      host: '127.0.0.1',
      port: Number(process.env.PN_STORAGE_PORT || 9599 + 100),
      rules: readFileSync(process.env.PN_STORAGE_RULES || path.join(here, '../storage.rules'), 'utf8'),
    };
  }
  return initializeTestEnvironment(cfg);
}

// Documents are shaped exactly like the ones NightSync in Packages/NightKit writes.
export function nightFields(startedAt, over = {}) {
  return {
    startedAt: ts(startedAt), lastActivityAt: ts(startedAt), endedAt: null, endReason: null,
    checkedInAt: null, snapshot: { bac: 0.04, asOf: ts(startedAt) }, ...over,
  };
}
export const sourceNight = (startedAt, over = {}) => ({ ...nightFields(startedAt), circleIds: [], ...over });
export const mirrorNight = (owner, startedAt, over = {}) => ({ ...nightFields(startedAt), ownerUid: owner, ...over });
export function mirrorDrink(time, over = {}) {
  return { time: ts(time), name: 'Beer', drinkType: 'beer', sizeMl: 355, abvPercent: 5, flag: 'none', ...over };
}
export const sourceDrink = (time, over = {}) =>
  ({ ...mirrorDrink(time), gramsBasis: 'ai', photoPath: null, grams: 14, ...over });

// Seed with rules disabled so tests can create old circles and old nights.
export async function seed(env, fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}
export async function seedCircle(env, id, { creator = ALICE, members = [ALICE, BOB], removed = [], createdAt }) {
  await seed(env, async (db) => {
    await setDoc(doc(db, 'circles', id), { creatorUid: creator, createdAt: ts(createdAt) });
    for (const u of members) await setDoc(doc(db, 'circles', id, 'members', u), { displayName: u, joinedAt: ts(createdAt) });
    for (const u of removed) await setDoc(doc(db, 'circles', id, 'removed', u), { removedAt: ts(createdAt) });
  });
}
export const seedMirror = (env, c, nightId, owner, startedAt, over = {}) =>
  seed(env, (db) => setDoc(doc(db, 'circles', c, 'nights', nightId), mirrorNight(owner, startedAt, over)));
export const seedMirrorDrink = (env, c, nightId, drinkId, time) =>
  seed(env, (db) => setDoc(doc(db, 'circles', c, 'nights', nightId, 'drinks', drinkId), mirrorDrink(time)));
export const seedSource = (env, uid, nightId, startedAt, over = {}) =>
  seed(env, (db) => setDoc(doc(db, 'users', uid, 'nights', nightId), sourceNight(startedAt, over)));
export const seedSourceDrink = (env, uid, nightId, drinkId, time) =>
  seed(env, (db) => setDoc(doc(db, 'users', uid, 'nights', nightId, 'drinks', drinkId), sourceDrink(time)));
