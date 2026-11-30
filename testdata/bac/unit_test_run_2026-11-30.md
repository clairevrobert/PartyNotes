# BACKit unit tests (checks A and D), 2026-11-30

Command: `./scripts/run_unit_tests.sh` (no Gemini or Firebase credentials)
Commit under test: 9e4d20f (tests unchanged since 1c1d0a3)
Result: PASS, exit 0. 16 tests (15 in CheckATests, 1 in CheckDTests), 0 failures.

```
	 Executed 15 tests, with 0 failures (0 unexpected) in 0.008 (0.011) seconds
	 Executed 1 test, with 0 failures (0 unexpected) in 0.000 (0.000) seconds
	 Executed 16 tests, with 0 failures (0 unexpected) in 0.008 (0.011) seconds
	 Executed 16 tests, with 0 failures (0 unexpected) in 0.008 (0.013) seconds
◇ Test run started.
✔ Test run with 0 tests in 0 suites passed after 0.001 seconds.
```

Before implementing (commit 1c1d0a3, stubs): 16 tests, 70 assertion failures, 2 tests passed by coincidence (zero-returning stub matches expected 0).
The "Test run with 0 tests" line is the Swift Testing runner; the suite uses XCTest.
