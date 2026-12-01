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
