#!/usr/bin/env bash
# All app UI tests (Phase 2 single-user flow, Phase 4 party flow, Stretch 1 friends flow, Waves 2 and 3 navigation) against an isolated
# emulator (Auth 9599, Firestore 8580, rules firebase/firestore.rules). A running emulator on
# 9099 and 8080 is untouched. No Gemini or Firebase credentials needed.
# Boot the simulator first (xcrun simctl bootstatus <id> -b); set PN_SIM_DESTINATION to pick one.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fb="$root/firebase/node_modules/.bin/firebase"
dest="${PN_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"
project="$(plutil -extract PROJECT_ID raw "$root/ios/PartyNotes/GoogleService-Info.plist")"
# PN_UI_ONLY="FriendsFlowUITests" runs just that class (space-separated list); default is all four.
only=""
for c in ${PN_UI_ONLY:-SingleUserFlowUITests PartyFlowUITests FriendsFlowUITests NavigationUITests}; do only="$only -only-testing:PartyNotesUITests/$c"; done
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cp "$root/firebase/firestore.rules" "$tmp/firestore.rules"
cat > "$tmp/firebase.json" <<'JSON'
{ "firestore": { "rules": "firestore.rules" },
  "emulators": { "auth": { "host": "127.0.0.1", "port": 9599 },
                 "firestore": { "host": "127.0.0.1", "port": 8580 },
                 "ui": { "enabled": false }, "singleProjectMode": true } }
JSON
cd "$tmp"
# TEST_RUNNER_ variables reach the UI test process without the prefix.
export TEST_RUNNER_PN_EMULATOR_AUTH_PORT=9599 TEST_RUNNER_PN_EMULATOR_FIRESTORE_PORT=8580
"$fb" emulators:exec --only auth,firestore --project "$project" \
  "cd '$root/ios' && xcodebuild test -project PartyNotes.xcodeproj -scheme PartyNotes -destination '$dest' -parallel-testing-enabled NO $only"
