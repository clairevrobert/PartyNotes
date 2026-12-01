# Stretch 1b Waves 1 to 3 check results (2026-12-01)

Isolated emulator ports 9599, 8580, 9699 only. UI tests on the iPhone 17 simulator.

| Check | Command | Result |
| --- | --- | --- |
| Rules | ./scripts/run_rules_tests.sh | 84 tests, 84 pass (71 existing + 13 new T-1..T-13) |
| BACKit | ./scripts/run_unit_tests.sh | 16 tests, 0 failures |
| FriendsKit | ./scripts/run_friends_tests.sh | 33 tests, 0 failures |
| TrophyKit | cd ios/TrophyKit && swift test | 36 tests, 0 failures |
| NightKit | cd Packages/NightKit && swift test | 69 tests, 1 skipped (as before), 0 failures |
| AnalysisKit | ./scripts/run_analysis_tests.sh | 81 tests, 0 failures |
| Sync check (check C) | ./scripts/run_sync_check.sh | pass |
| Image eval | ./scripts/run_image_eval.sh | Check B incomplete: no replay files for 20 drinks (waived by Claire) |
| UI tests | PN_SIM_DESTINATION='platform=iOS Simulator,name=iPhone 17' ./scripts/run_ui_tests.sh | 4 tests, 0 failures (SingleUser, Party, Friends, Navigation) |

First UI run: 2 of 4 failed (PartyFlow: my test left a pushed member page; FriendsFlow: a tap on the People tab right
after the tab bar appeared was dropped). See docs/DEBUG_LOG.md.
