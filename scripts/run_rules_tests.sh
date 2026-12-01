#!/usr/bin/env bash
# Rules tests for checks C (rules half) and F: Firestore rules (CONTRACTS section 3 tests 1-13
# plus extra cases) and Storage rules. Local Emulator Suite only; no Gemini or Firebase
# credentials. Uses its own emulator instance (Auth 9599, Firestore 8580, Storage 9699, project
# demo-pn-rules) in a temp project dir, so an emulator on 9099/8080 is never touched.
# Override the rules under test with PN_FIRESTORE_RULES / PN_STORAGE_RULES (absolute paths);
# defaults are firebase/firestore.rules and firebase/storage.rules.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fb="$root/firebase/node_modules/.bin/firebase"
[ -x "$fb" ] || { echo "run 'npm install' in firebase/ first"; exit 2; }
fs_rules="${PN_FIRESTORE_RULES:-$root/firebase/firestore.rules}"
st_rules="${PN_STORAGE_RULES:-$root/firebase/storage.rules}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cp "$fs_rules" "$tmp/firestore.rules"; cp "$st_rules" "$tmp/storage.rules"
cat > "$tmp/firebase.json" <<'JSON'
{
  "firestore": { "rules": "firestore.rules" },
  "storage": { "rules": "storage.rules" },
  "emulators": {
    "auth": { "host": "127.0.0.1", "port": 9599 },
    "firestore": { "host": "127.0.0.1", "port": 8580 },
    "storage": { "host": "127.0.0.1", "port": 9699 },
    "ui": { "enabled": false },
    "singleProjectMode": true
  }
}
JSON
export PN_AUTH_PORT=9599 PN_FIRESTORE_PORT=8580 PN_STORAGE_PORT=9699 PN_RULES_PROJECT=demo-pn-rules
export PN_FIRESTORE_RULES="$tmp/firestore.rules" PN_STORAGE_RULES="$tmp/storage.rules"
cd "$tmp"
"$fb" emulators:exec --only auth,firestore,storage --project demo-pn-rules \
  "cd '$root/firebase/rules-tests' && node --test --test-concurrency=1 --test-reporter=spec ./firestore.test.mjs ./friends.test.mjs ./trophies.test.mjs ./storage.test.mjs ./seed.test.mjs"
