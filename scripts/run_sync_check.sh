#!/usr/bin/env bash
# Check C (sync): a drink logged by Alice appears correctly for Bob, and group totals match.
# Uses its own Local Emulator Suite instance (Auth 9599, Firestore 8580, project
# demo-pn-check-c) in a temp project dir, so a running emulator on 9099/8080 is untouched.
# Rules: firebase/firestore.rules (the real Phase 5 rules). No Gemini or Firebase credentials needed.
# Runs the real NightKit mirror code; the swift test sends its writes to the emulator.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fb="$root/firebase/node_modules/.bin/firebase"
[ -x "$fb" ] || { echo "run 'npm install' in firebase/ first"; exit 2; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$root/firebase/firestore.rules" "$tmp/firestore.rules"
cat > "$tmp/firebase.json" <<'JSON'
{
  "firestore": { "rules": "firestore.rules" },
  "emulators": {
    "auth": { "host": "127.0.0.1", "port": 9599 },
    "firestore": { "host": "127.0.0.1", "port": 8580 },
    "ui": { "enabled": false },
    "singleProjectMode": true
  }
}
JSON
cd "$tmp"
"$fb" emulators:exec --only auth,firestore --project demo-pn-check-c \
  "cd '$root/Packages/NightKit' && swift test --filter CircleSyncCheckTests"
