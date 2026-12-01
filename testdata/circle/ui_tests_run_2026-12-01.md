# App UI tests on an isolated emulator (Phase 2 and Phase 4), plus Phase 3 tests

Date: 2026-12-01
Command: `PN_SIM_DESTINATION="platform=iOS Simulator,id=3535E140-1248-4DF5-BD4A-9279BA57BE91" scripts/run_ui_tests.sh` (Auth 9599, Firestore 8580, rules firebase/phase4.rules; the emulator on 9099 and 8080 untouched)
- PartyFlowUITests testCreatePartyShareNightLogDrinkEndAndCheckIn  passed (39.257 seconds).
- SingleUserFlowUITests testOnboardLogDrinkAndLabelFalls  passed (69.428 seconds).
- TEST SUCCEEDED, exit 0

Phase 3: `./scripts/run_analysis_tests.sh`: 81 Swift tests and 21 node tests, 0 failures.
Phase 1 and 2: BACKit 16 tests and NightKit 63 tests (1 skipped without the emulator), 0 failures. Check C passes.
