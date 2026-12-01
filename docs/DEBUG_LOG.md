## 2026-11-29 Simulator build destination
- Symptom: `xcodebuild` failed with "iPhone 16 Pro" as the destination. First try: use the name from `simctl list`. Failed because the installed runtime is iOS 26.2, where the matching devices are iPhone 17 and later.
- Fix: build by simulator ID (iPhone 17). No code change. No commit.

## 2026-11-29 Plist staged despite .gitignore
- Symptom: after Claire added the new `GoogleService-Info.plist`, `git status` showed it staged (`A`), though `.gitignore` lists it. I caught it in a pre-commit check; nothing was committed.
- Fix: `git rm --cached` on the file. Root cause not established; I did not see what staged it.
- Also: my first commit guard matched the intended staged deletions of Xcode user data and blocked commit 1. Narrowed it to added/modified/renamed files; second run worked.

## 2026-11-30 Simulator UI test failed four times (Phase 2)
- Symptom: UI test could not find the weight field, then (after a fix) the time-to-zero text did not change after 65 s.
- Tried first: longer waits; assumed each run was a fresh user. Wrong: the simulator keeps the anonymous Auth user, so after run 1 the app opened on Home, not onboarding. A UI-test runner launch failure also hid one run.
- Root cause 1: persisted anonymous user. Fix: Debug-only `-uiTestFreshUser` launch flag signs out first.
- Root cause 2 (not proven): fixed `sleep(65)` then a read never saw a change, yet by hand the app dropped from 1 h 17 to 1 h 16 min in 75 s. Replacing the sleep with a wait-for-change (up to 100 s) passed. I did not find why the sleep version failed.
- Commit: 77a5b89.

## 2026-12-01 Phase 3 problems that took more than one attempt
- Image prep leaked metadata: first try encoded the resized image with no properties, assuming that meant no EXIF. The strict test failed: ImageIO still writes a small EXIF block (ColorSpace, pixel size). Fix: strip APP1/APP3-15/COM segments from the encoded bytes. The test was not loosened.
- Red run crashed: my tests force-unwrapped nil from the stubs, which aborted the whole test process. Fixed by using XCTUnwrap, then re-ran red (66 tests, 50 failing on assertions).
- One wrong expected value of mine in a test (6 x 354.88 = 2129.28; I wrote 1064.64). Found when the implementation "failed" it; fixed the expectation by hand arithmetic, disclosed in the commit message.
- Emulator check: first start failed because Claire's own emulator held port 9099. I did not touch it; ran the Functions emulator alone with an unsigned test token instead. Also a `cat >` with no heredoc hung one shell command; stopped it.
- Commit: a7e3477 (others in the Phase 3 entry of AGENT_LOG).

## 2026-12-01 Phase 4 problems that took more than one attempt
- Party UI test would not run, five attempts. Attempts 1 to 3: "Simulator device failed to launch ...xctrunner". I first read this as the same runner launch failure as Phase 2 and retried on another simulator (iPhone 17); it failed again. Cause of those: the test ran on a cloned simulator that takes about 3 minutes to boot on this Intel Mac, and the runner launched before SpringBoard was ready. Fix: `-parallel-testing-enabled NO` and boot the simulator first.
- Attempt 4 showed the real bug that the launch failures had hidden: the app crashed (SIGILL) opening the party screen. The crash reports in ~/Library/Logs/DiagnosticReports showed a missing EnvironmentObject. Root cause: PartyView is a NavigationLink destination and did not inherit the AppModel. Fix: pass `.environmentObject(model)`. Commit 865f012. Claire first noticed it as an "app quit unexpectedly" dialog.
- Attempt 4 also failed on two mistakes in my new test: the party code label is "Party code, XXXXXXXX" (20 characters, not 8) and "End the night" matched two buttons. Fixed the test (no expected values from Claire were involved). Attempt 5 passed. Commit 085e2f9.
- Also: a first check C idea used a config inside scripts/ that referenced the rules by a path outside the project dir; Firebase refused. Fixed by copying the rules into a temp project dir in the script.

## 2026-12-01 Phase 5 problems that took more than one attempt
- First red run showed 75 failures that looked like rules failures, but many were my test: "Provided document reference is from a different Firestore instance". Each `as(uid)` call built a new client, and batches mixed them. I first read the failures as rule gaps. Fix: one cached client per user per test. No expected value changed. Done before the first commit (3932049).
- Mutation run: my first wait on the last mutation used a grep for "circle create", which matched the earlier row "circle created" and made me think it had finished. Checked the output file and process list instead; the 14th mutation was still running and was caught. No code involved.

## 2026-12-01 Stretch 1b: UI tests failed on the first run (2 of 4)
- Symptom: PartyFlowUITests and FriendsFlowUITests failed; Navigation and SingleUser passed.
- Party: the test came back to the People tab and found the member's drinks page still open. First read: an app bug. Root cause: each tab keeps its own NavigationStack, and my new test flow opened the member page and switched tabs without going back. Fix: tap back first (test flow only). Passed on the re-run.
- Friends: Ann signed in, tapped People then Friends, and landed on the People root. First guess (wrong, kept anyway as it is harmless): a toolbar NavigationLink was being reset by the model's updates, so I made it a state-driven Button. The re-run then failed earlier: the Friends link was missing because the screen was still on Home. Added temporary NSLog lines (removed) and read the simulator log: the tab view appeared once and never changed tab, so the tap on People right after the tab bar appeared was dropped while the app was still loading. Root cause: a test race, not an app reset. Fix: the tab helper taps, checks the tab is selected, and retries. Passed on the next full run (4 of 4).
- Commits: a49974a (tests), 7089abc (app and helper fix).
- Also: three of the 18 rule mutants survived. M5 (name type check) was a real test gap (a list or map has a size()); I added two cases to T-2 and it is now caught. M2, M7 and M18 are equivalent (the check is redundant).
