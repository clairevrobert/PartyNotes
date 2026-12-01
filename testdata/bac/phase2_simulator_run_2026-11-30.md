# Phase 2 simulator run against the local emulators, 2026-11-30

Setup: Auth + Firestore emulators (project partynotes-1ef77) started from a scratch config OUTSIDE the repo
with open Firestore rules, because firebase/firestore.rules is the Phase 0 deny-all placeholder (real rules are Phase 5).
Device: iPhone 17 simulator, iOS 26.2.
Command: xcodebuild test -project ios/PartyNotes.xcodeproj -scheme PartyNotes -destination 'id=<iPhone 17>' -only-testing:PartyNotesUITests/SingleUserFlowUITests
Commit under test: 77a5b89
Result: PASS (79 s). Flow: 0 lb rejected (Continue disabled) -> 180 lb male accepted -> Log one standard drink ->
"Start tonight?" -> label "Buzzed", time-to-zero shown -> with no input the time-to-zero text shrinks (timer refresh).

Manual check, same build: the app relaunched from Firestore showed the saved night. Drink at 8:50 PM, 14 g, 180 lb male.
At 9:02 PM it showed 0.022% and "About 1 h 29 min to zero". Left open for 75 s with no input it went from
"1 h 17 min" to "1 h 16 min".

Earlier attempts in this session failed for two reasons, see docs/DEBUG_LOG.md. Not covered: the 6-hour end on a
real device clock (check E covers it with an injected clock), Google sign-in (the emulator uses anonymous sign-in).
