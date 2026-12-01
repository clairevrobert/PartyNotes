#!/usr/bin/env bash
# Phase 4 demo emulator: Auth on 9599 and Firestore on 8580 with firebase/firestore.rules.
# Runs in the foreground until Ctrl-C. Separate from your usual emulator on 9099 and 8080,
# which is not touched. Data is wiped each start. No Gemini or Firebase credentials needed.
# Then run scripts/launch_demo_apps.sh in another terminal.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fb="$root/firebase/node_modules/.bin/firebase"
[ -x "$fb" ] || { echo "run 'npm install' in firebase/ first"; exit 2; }
# The app uses its own project id; read it from the plist (not printed).
project="$(plutil -extract PROJECT_ID raw "$root/ios/PartyNotes/GoogleService-Info.plist")"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cp "$root/firebase/firestore.rules" "$tmp/firestore.rules"
cat > "$tmp/firebase.json" <<'JSON'
{ "firestore": { "rules": "firestore.rules" },
  "emulators": { "auth": { "host": "127.0.0.1", "port": 9599 },
                 "firestore": { "host": "127.0.0.1", "port": 8580 },
                 "ui": { "enabled": false }, "singleProjectMode": true } }
JSON
cd "$tmp"
echo "Demo emulator: Auth 9599, Firestore 8580, rules firebase/firestore.rules. Ctrl-C to stop."
"$fb" emulators:start --only auth,firestore --project "$project"
