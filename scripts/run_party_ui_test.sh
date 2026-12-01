#!/usr/bin/env bash
# Phase 4 single-device UI test (party create, share, drink, End the Night, check-in).
# Starts its own emulator (Auth 9599, Firestore 8580, rules firebase/firestore.rules), so a
# running emulator on 9099 and 8080 is untouched. No Gemini or Firebase credentials.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fb="$root/firebase/node_modules/.bin/firebase"
dest="${PN_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"
# The app talks to the emulator under its own project id (read from the plist, not printed).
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
"$fb" emulators:exec --only auth,firestore --project "$project" \
  "cd '$root/ios' && xcodebuild test -project PartyNotes.xcodeproj -scheme PartyNotes -destination '$dest' -parallel-testing-enabled NO -only-testing:PartyNotesUITests/PartyFlowUITests"
