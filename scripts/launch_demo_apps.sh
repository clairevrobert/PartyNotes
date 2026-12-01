#!/usr/bin/env bash
# Builds the app and launches it as Alice on one simulator and Bob on another, both pointed
# at the demo emulator (scripts/run_demo_emulator.sh must be running).
# Each launch signs out first, so every run is two brand-new anonymous users.
# Override the simulators with ALICE_SIM and BOB_SIM (device ids from `xcrun simctl list`).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
alice="${ALICE_SIM:-3535E140-1248-4DF5-BD4A-9279BA57BE91}"   # iPhone 17
bob="${BOB_SIM:-BC338384-393D-4E2D-8590-55A18EFC191A}"       # iPhone 17 Pro
bundle="com.clairevrobert.PartyNotes"
derived="${TMPDIR:-/tmp}/pn-demo-derived"

nc -z 127.0.0.1 8580 || { echo "Start scripts/run_demo_emulator.sh first (nothing on 8580)."; exit 1; }

for sim in "$alice" "$bob"; do
  xcrun simctl boot "$sim" 2>/dev/null || true
  xcrun simctl bootstatus "$sim" -b >/dev/null
done

xcodebuild build -project "$root/ios/PartyNotes.xcodeproj" -scheme PartyNotes \
  -destination "platform=iOS Simulator,id=$alice" -derivedDataPath "$derived" -quiet
app="$derived/Build/Products/Debug-iphonesimulator/PartyNotes.app"

open -a Simulator
launch() {  # sim, name
  xcrun simctl install "$1" "$app"
  xcrun simctl terminate "$1" "$bundle" 2>/dev/null || true
  xcrun simctl launch "$1" "$bundle" -uiTestFreshUser -displayName "$2" \
    -emulatorAuthPort 9599 -emulatorFirestorePort 8580
}
launch "$alice" Alice
launch "$bob" Bob
echo "Alice is on $alice, Bob is on $bob."
