# Phase 3 unit tests (2026-12-01)

Command: `./scripts/run_analysis_tests.sh`
- AnalysisKit (swift test): 81 tests, 0 failures. Parser, servings rules, drafts and corrections, image prep (no GPS/EXIF), replay, check B scorer.
- analyzeDrink function (node --test): 21 tests, 21 pass. Normalizer, handler, replay, key handling.

Regression: `./scripts/run_unit_tests.sh` (BACKit) 16 tests, 0 failures. NightKit 10 tests, 0 failures.
App: `xcodebuild ... -scheme PartyNotes build` for iPhone 17: BUILD SUCCEEDED. The Phase 2 UI test and any photo-flow UI test were NOT run.

Red run before implementation (commit 3a1a9e6 against the skeleton): 66 tests, 117 assertion failures, 16 tests passing vacuously.
