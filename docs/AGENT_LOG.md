## 2026-11-29 Phase 0 foundation (Claude Code, Sonnet 5.5)
- Asked: complete Phase 0 on `phase-0-foundation`: Firebase emulator config, iOS wiring to the Auth emulator, one real Gemini call, note the Blaze question.
- Done: `firebase/` emulator config (Auth 9099, Firestore 8080, Functions 5001, Storage 9199; deny-all rules placeholders; `ping` stub), `FirebaseSetup.swift`, anonymous sign-in. Built and ran on the iPhone 17 simulator; the app showed a signed-in UID against the emulator. Results in `testdata/phase0/`.
- Gemini: model ID `gemini-3.8-flash` confirmed (metadata 200, plain call 200). Search grounding NOT verified: two calls with `google_search` returned 429 quota exceeded. Cause (likely a free-tier limit on grounding) is unconfirmed. Blaze: per Firebase's FAQ (web search, not tested), deploying Functions needs Blaze; the emulator needs no billing.
- Corrected by Claire: wanted separate commits, not one. The brief puts `functions/` under `firebase/`, so I followed the brief, not the top-level `functions/` in the request.
- Incident: `GoogleService-Info.plist` had been committed in the earlier history of the public repo. Claire created a new Firebase iOS app and deleted the old one. History was rewritten with `git filter-branch` (GitHub `main` eb1123b -> 989bf1f) and force-pushed by Claire, because my push was blocked. `.env` was never in history. A fresh clone needs the new plist added by hand.
- Open: grounding unverified; `ping` not called from the app; firebase-tools warns Java 20 will be unsupported (needs 21+).
- Commits: 52f2d5e hygiene, e62381a move to ios/, 4322ed1 iOS wiring, f3e23a7 firebase config, f915602 testdata.

## 2026-11-30 Phase 1 BACKit engine (Claude Code, Sonnet 5.5)
- Asked: build `Packages/BACKit` and `scripts/run_unit_tests.sh` on `phase-1-bac-engine`; tests first (checks A, D), then implement. Hand-checked every row of expected_values.md first (found no conflicts).
- Done: stub API + failing tests (16 tests, 70 failures as expected), then implementation; 16/16 pass, including the two-drink case (0.0252, buzzed). Result saved in `testdata/bac/unit_test_run_2026-11-30.md`.
- Tests hold literals transcribed from expected_values.md (not parsed from the file at run time). Added `.build/` and `.swiftpm/` to the root `.gitignore`.
- Not yet reviewed by Claire; nothing accepted or corrected so far.
- Commits: 1c1d0a3 failing tests, 9e4d20f implementation, 739b5f5 script, plus a testdata/logs commit.
