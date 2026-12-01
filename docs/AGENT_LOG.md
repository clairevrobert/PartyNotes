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

## 2026-11-30 Phase 2 single-user app (Claude Code, Sonnet 5.5)
- Asked: Phase 2 on `phase-2-single-user-app`: onboarding, logging, level and time-to-zero display, recompute on open and on a timer, 6-hour rule in a testable type. Stopped first on four ambiguities (photo logging, ended-night display, activity time, check E values).
- Claire decided: manual entry only; ended night keeps decaying; lastActivityAt = time of logging; approved check E rows E1 to E7 as drafted. She also approved writing to docs/ and testdata/ for those (outside the named folders).
- Done: new `Packages/NightKit` (NightTracker with injected Clock, ProfileInput) with failing tests first (4b9f36d, a2239cd), then implementation (1f4f76b, 02b2996). SwiftUI onboarding/log/home on top, Firestore store for users/{uid}/private/profile and nights. 10/10 NightKit tests pass; simulator UI test passes against the emulators.
- Not yet reviewed by Claire; nothing corrected or rejected so far.
- Commits: d9d3c9a, 4b9f36d, 1f4f76b, a2239cd, 02b2996, 313e080, c05fd74, 72d86bb, 11b806d, a51b74e, 77a5b89.

## 2026-11-30 Contract change: containers and servings (Claude Code, Sonnet 5.5)
- Asked: log Claire's decision and update CONTRACTS section 2 for bottles, cans, and packs.
- Done on branch `contracts-containers` (from origin/main): new response fields, "Containers and servings" rules, DECISIONS and SCOPE_LOG entries. No code or tests changed.
- Open: the 200 mL multi-serve threshold is the agent's proposal; Claire has not confirmed it.

## 2026-11-30 Check B photo set moved (Claude Code, Sonnet 5.5)
- Asked: what was uncommitted. Found the 20 Check B photos moved from testdata/drinks to testdata/images/photos, plus a new labels.csv; 13_tarantula renamed to 13_tarantula_shooter.
- Claire approved committing as is. Git recorded 20 renames, so the photo contents are unchanged. labels.csv was not edited or checked by the agent.
- Commit: b38414f.

## 2026-12-01 Phase 3 AI pipeline and replay (Claude Code, Sonnet 5.5)
- Asked: analyzeDrink, parser, unsure-to-14 g, servings rules, image prep, correction, replay, check B, one live call. Stopped first on 3 conflicts; Claire decided: allow ABV 0 (she amended CONTRACTS), unlabeled size/ABV report-only, keep .jpeg. She approved one retry of the live call and then capturing all 20 only if it worked.
- Done: new `ios/AnalysisKit` package (tests first: 3a1a9e6, impl a7e3477), function 2551692, replay b60e77f, app wiring 56a2b97 63c0cd2 2ed70c1 9e8d48b, scorer and scripts b21373d. 81 Swift and 21 node tests pass; app builds.
- NOT done: the live call returned HTTP 503 twice (record in testdata/images/results), so 0 of 20 replay files exist and check B reports NO REPLAY FILE for all. Done-when is unmet.
- Corrected by me, not Claire: one wrong expected value I wrote in a test (6 x 354.88 = 2129.28, not 1064.64). Claire has not yet reviewed any of this.

## 2026-12-01 Phase 4 one circle (Claude Code, Sonnet 5.5)
- Asked: create a party, join by code, creator removes, members see drinks and level labels, End the Night, 6-hour auto-end, home-safe check-in, check C. Phase 3 was merged on main except two commits, so I branched from origin/main and cherry-picked them (45ab93a, dab8bb6). Stopped first on 12 ambiguities; Claire answered all of them.
- Claire decided or corrected: party code alphabet (L and 1 allowed, I out, input uppercased), a circle with no nights stays open as a 3-day lobby, unsure drinks count as one standard drink with an "Unsure" badge, water is shown but not counted. She also edited CONTRACTS section 3 herself.
- Done: circle rules, mirror batches, viewer display in NightKit (tests first: de979c5, 26b8810, impl 491fab9); End the Night and check-in activity (a71c4e8, 221b4cf); temporary rules and check C (ed3b266, 171350c); app plumbing and screens (51b240c, 8dade86, 13159dc, f1c32ce); crash fix and UI test (865f012, 085e2f9).
- Passing: 63 NightKit tests (1 skipped without the emulator), 16 BACKit tests, check C, and the single-device party UI test. NOT run by me: the two-simulator demo (Alice's drink on Bob's phone) and the Phase 2 and 3 UI tests against Claire's emulator.
- Mistakes I made and fixed: a wrong expected value in my own End the Night test (14 g is 0 by 2 h; corrected by hand to 0.0102 at 1 h before commit), and a crash in my party screen.

## 2026-12-01 Phase 4 two-simulator demo scripts (Claude Code, Sonnet 5.5)
- Asked by Claire: scripts for a two-simulator demo. Added scripts/run_demo_emulator.sh (Auth 9599, Firestore 8580, phase4.rules) and scripts/launch_demo_apps.sh (builds, installs, launches Alice on iPhone 17 and Bob on iPhone 17 Pro). Her emulator on 9099 and 8080 was not touched.
- Result: both apps launched. I did not tap through the demo; Claire runs it. "Alice's drink appears on Bob's device" is NOT yet confirmed on devices.
- 2026-12-01 later: Claire ran the two-simulator demo by hand and confirmed it works as described: Alice's drink (with Unsure badge and group total) appeared on Bob's phone, and removal showed Bob "You were removed from this party". Phase 4 done-when is met. I did not observe this myself.
- 2026-12-01 later: re-ran the Phase 2 single-user UI test and the Phase 4 party test on an isolated emulator (scripts/run_ui_tests.sh, Claire chose this over using her emulator). Both pass, so the new batch store did not break Phase 2. Phase 3 tests (81 Swift, 21 node) still pass. The Phase 2 test now reads port flags from TEST_RUNNER_ environment variables; with none set it still uses 9099 and 8080. I also corrected my earlier advice to stop the demo emulator: `pkill -f "emulators:start"` could have matched her emulator.
- 2026-12-01 later: Claire asked to track the shared Xcode scheme (ios/PartyNotes.xcodeproj/xcshareddata/xcschemes/PartyNotes.xcscheme). Before committing I changed its one Run argument from an absolute path under her home folder to `$(SRCROOT)/../testdata/demo_replay` and set it to disabled, so a plain Run is not forced into replay mode. Tick the box in Edit Scheme to turn replay on. Both UI tests pass with it. I could not test the Run action itself headless, so the relative-path expansion is untested.

## 2026-12-01 Phase 5 privacy rules and emulator tests (Claude Code, Sonnet 5.5)
- Asked: real firestore.rules and storage.rules, the 13 contract rules tests, one script, seed script, README and LIMITATIONS wording. Stopped first on 4 groups of questions (base, 8 rules gaps, tooling, Storage); Claire took every recommendation, then added: keep startedAt <= request.time literally and add the ended-night check.
- Tests first: 37 tests, red against deny-all (33 fail) and phase4.rules (15 fail) in 3932049; ended-night test 0d63de9 (38 tests). Rules 7b0f431. Everything passes: 42 tests (31 Firestore contract and extra cases, 3 Storage, 3 seed, the rest are further cases). Check C and both app UI tests (Phase 2 single-user, Phase 4 party) pass on the real rules.
- Proved the tests can fail: 15 loosened-rule mutations, all caught (testdata/rules/mutation_check_2026-12-01.md).
- Also: scripts repointed and phase4.rules deleted (ad4c28a), seed script and tests 9a97651, results dc289ce, README and LIMITATIONS 07e7d13.
- Added by me, not in the contract: 1 s tolerance when deciding whether a time was changed (so a Swift Date round trip cannot block writes). It has its own test labelled AGENT ADDITION; Claire has not reviewed it.
- Not done: two-simulator demo not re-run on the real rules; comments in ios/ and Packages/ still say phase4.rules (left alone); image eval still incomplete from Phase 3. Claire has not yet reviewed any of this.
- Correction to the entry above: the 42 passing tests are 36 Firestore (13 contract items plus nearest-deny and decision cases), 3 Storage and 3 seed tests.
- 2026-12-01 later (Phase 5): Claire saw the demo phones using the normal photo picker. scripts/launch_demo_apps.sh never passed -replayDir, so I made replay the default (PN_REPLAY=0 turns it off) and relaunched both phones; confirmed both processes got the flag. I did not tap through the replay picker myself. Commit ac1c7bd.

2026-12-01, Claude Code: asked to redesign the whole UI (dark, neon, Partiful-like). Added ios/PartyNotes/Views/Theme.swift (colors, NightBackground, NeonButtonStyle, GhostButtonStyle, Pill) and restyled ContentView and all 6 views. No logic, labels, or formulas changed. Unit 16, analysis, rules 21 and both UI tests pass. Claire has not yet reviewed it visually. Commit: not committed yet.

## 2026-12-01 Stretch 1b: circle names, trophies, 3-tab UI (Claude Code, Sonnet 5.5)
- Asked: implement specs/party-circle-ui-redesign-trophies.md in 3 waves. I stopped first and wrote docs/proposals/trophies-ui.md (6 questions). Claire answered over two rounds: gate logging behind Start the Night (CONTRACTS line changed at her request), show trophies as "Name x3", Goldilocks = peak exactly Drunk, Untouched Liver = no alcohol with no drink minimum, BAC trophies depend only on the peak level, Cinderella = button end before midnight, invites show the circle name, trophy logic in a new ios/TrophyKit, and "use your recommendations" for ties (all win), 2+ members, on-device awarding, and writing the CONTRACTS text myself.
- Accepted as proposed: everything above. Corrected by Claire: my "at least 1 logged drink" for Untouched Liver (dropped); I had put a 2-drink minimum on the BAC trophies (dropped). Asked and approved: editing firestore.test.mjs lines 106, 110, 111, 112 to add a circle name (so `name` can be required in the rules).
- Order: red tests 4 commits worth (db085cd rules T-1..T-13, TrophyKit, circle naming, invite name, with stubs), then code e38d588, mutation table 7045d3f, UI test flow changes a49974a, app code 7089abc. Docs 505cf9e.
- Results: rules 84/84, TrophyKit 36, NightKit 69 (1 skipped), FriendsKit 33, UI tests 4/4, sync check pass. Mutation check: 18 mutants, 15 caught, 3 equivalent survivors (testdata/rules/mutation_check_stage1b_2026-12-01.md). All outputs in testdata/ui/stage1b_waves_run_2026-12-01.md.
- Flow-only UI test changes (no assertion removed): SingleUserFlowUITests lines 36 to 42 (start the night first); AccountHelpers (tab helper, Friends via People tab, Add Friends, sign out via Profile tab); FriendsFlowUITests (opens Add Friends; "signed in" now means the Profile tab exists); PartyFlowUITests (PartyCircle switches tabs, tap the member name for the drinks, back before leaving a tab). New NavigationUITests.
- Agent decisions for Claire to confirm: Cinderella needs a start no earlier than 6:00 local and ignores inactivity ends; a trophy shows no "x1" for a single win; the Friends/Profile/People layout details (Add Friends opens a search screen, circle name is an inline field above Create); each tab has its own NavigationStack (the signed-in state is no longer one stack) because a TabView needs that. Not done: no Cloud Function awarding (on-device chosen); circle trophies were not exercised end-to-end in a UI test (only unit and rules tests); the Home Settings gear moved to Profile.

## 2026-12-01 Ended circle resets the People tab (Claude Code, Sonnet 5.5)
- Asked: when a circle has ended (derived rule), hide the party code and Invite Friends, and send People back to Create/Join; empty circle with no nights stays a lobby. Claire asked me to check four points first and ask. She answered: reset screen after End (item 1), reset after trophies are awarded (2), UI-only reset (3), leave at once for an ended code or invite (4).
- Then Claire said "no more tests, I'm in a rush". Failing tests first (her original request and the AGENTS flow) were NOT written, and the new behavior has no tests. I did not touch PartyFlowUITests, so it will fail at its last lines ("Night ended", "Home safe" on the party screen) until Claire says what it should expect. I did not run any test script.
- Done: PartyView hides code and invite when ended; CircleModel.onChange, hasNoOwnNight, resetEnded(); AppModel.awardCircleTrophies now awards, then resets (retries on failure, with a guard against two runs at once). Built the app (xcodebuild, iPhone 17 Pro): BUILD SUCCEEDED. Not run in the simulator. Not committed.
- Agent choices for Claire to confirm: if awarding fails, the ended circle stays until it succeeds (Claire did not answer this); the reset only forgets the circle on this device and keeps the member document (so others' trophy counts still include this member); with no night of mine, I leave at once with "That party has already ended."; a circle ended by the 3-day cap with no night of mine is left the same way.
- 2026-12-01 later (correction to the entry above): Claire then asked me to make sure PartyFlowUITests passes. With the reset-screen behavior she chose, I replaced only its last assertions (the party-screen "Night ended" and "Home safe" lines) with: createPartyButton and joinPartyLink exist, partyCode and inviteFriendLink do not. PartyFlowUITests passed (67 s) and NavigationUITests passed (55 s), run directly with xcodebuild against her running demo emulator on 9599/8580 because scripts/run_ui_tests.sh could not start its own on those ports (I did not stop hers). SingleUser, Friends, the unit and rules scripts were not re-run. Still no new tests for the six cases Claire listed.
