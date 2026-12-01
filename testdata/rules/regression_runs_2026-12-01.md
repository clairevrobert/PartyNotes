# Phase 5 regression runs against the real rules (2026-12-01T09:45Z)

- scripts/run_sync_check.sh (check C, Swift mirror code on isolated emulator): exit 0, 1 test, 0 failures.
- scripts/run_ui_tests.sh on iPhone 17 (3535E140...), isolated emulator, firebase/firestore.rules: 2 tests, 0 failures (Phase 4 party flow 39.6 s, Phase 2 single-user flow 69.4 s). TEST SUCCEEDED.
- scripts/run_unit_tests.sh: exit 0 (BACKit 16 tests, NightKit passes).
- scripts/run_analysis_tests.sh: exit 0 (81 Swift tests; node tests pass).
- scripts/run_image_eval.sh: exit 1, 'No replay file for' all 20 photos. Unchanged since Phase 3 (the live Gemini call returned 503, so no replay files exist). Not caused by Phase 5.
