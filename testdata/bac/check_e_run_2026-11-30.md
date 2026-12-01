# Check E (time) and onboarding weight validation, 2026-11-30

Command: `./scripts/run_check_e.sh` (no Gemini or Firebase credentials)
Commit under test: 11b806d
Result: PASS, exit 0. 10 tests (8 in CheckETests: E1 to E7; 2 in ProfileInputTests), 0 failures.

```
Test Suite 'CheckETests' passed at 2026-11-30 20:43:28.704.
	 Executed 8 tests, with 0 failures (0 unexpected) in 0.003 (0.004) seconds
Test Suite 'ProfileInputTests' passed at 2026-11-30 20:43:28.705.
	 Executed 2 tests, with 0 failures (0 unexpected) in 0.001 (0.001) seconds
Test Suite 'NightKitPackageTests.xctest' passed at 2026-11-30 20:43:28.705.
	 Executed 10 tests, with 0 failures (0 unexpected) in 0.004 (0.005) seconds
Test Suite 'All tests' passed at 2026-11-30 20:43:28.705.
	 Executed 10 tests, with 0 failures (0 unexpected) in 0.004 (0.007) seconds
✔ Test run with 0 tests in 0 suites passed after 0.001 seconds.
```

Before implementing (commit 4b9f36d, stub): 8 tests, 20 assertion failures; E1 passed by coincidence
(the stub never ends a night). Weight-validation stub (commit before 1f4f76b's successor): 2 tests,
6 failures; the reject test passed by coincidence.
