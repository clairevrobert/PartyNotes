# Phase 4 party UI test (single device)

Date: 2026-12-01
Command: `PN_SIM_DESTINATION="platform=iOS Simulator,id=3535E140-1248-4DF5-BD4A-9279BA57BE91" scripts/run_party_ui_test.sh` (isolated emulator Auth 9599, Firestore 8580, rules firebase/phase4.rules)
Result: testCreatePartyShareNightLogDrinkEndAndCheckIn]' passed (37.674 seconds)., TEST SUCCEEDED, exit 0

Covers one device (Alice): create party, start night shared with it, log one standard drink, party shows group total 14 g and 1 drink and an Unsure badge, End the night, home-safe check-in, party shows Night ended and Home safe.
Not covered: a second device (Bob). That is check C (scripts/run_sync_check.sh) plus the manual two-simulator demo.

Earlier attempts that did not count: 3 runs failed to launch the UI-test runner (cloned simulator, slow Intel boot); 1 run crashed the app (missing EnvironmentObject, fixed); 1 run failed on two mistakes in the new test itself (label text, ambiguous button).
