# Stretch 1 rules tests, red run (before any rules were written)

Command: `./scripts/run_rules_tests.sh`  (files: firestore, friends, storage, seed)
Date: 2026-12-01
Rules under test: firebase/firestore.rules at origin/main (Phase 5), unchanged.

Result: 68 tests, 44 pass, 24 fail (exit 1).
- The 42 existing tests: all pass.
- friends.test.mjs, 26 tests (S1-1 to S1-26): 24 fail, 2 pass.
- Every failure is "PERMISSION_DENIED: No matching allow statements" thrown by an assertSucceeds,
  i.e. an allow the rules do not give yet. No syntax, reference or setup errors.
- The 2 that pass: S1-22 (a friend cannot read private data; true today because nothing grants it,
  and `get users/{uid}` already works) and S1-26 (a removed person cannot join; existing rule).
- Caveat: inside the failing tests the deny assertions pass vacuously until rules exist. The
  mutation check after the rules are written proves each deny can fail.
