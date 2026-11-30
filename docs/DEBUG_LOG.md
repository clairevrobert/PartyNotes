## 2026-11-29 Simulator build destination
- Symptom: `xcodebuild` failed with "iPhone 16 Pro" as the destination. First try: use the name from `simctl list`. Failed because the installed runtime is iOS 26.2, where the matching devices are iPhone 17 and later.
- Fix: build by simulator ID (iPhone 17). No code change. No commit.

## 2026-11-29 Plist staged despite .gitignore
- Symptom: after Claire added the new `GoogleService-Info.plist`, `git status` showed it staged (`A`), though `.gitignore` lists it. I caught it in a pre-commit check; nothing was committed.
- Fix: `git rm --cached` on the file. Root cause not established; I did not see what staged it.
- Also: my first commit guard matched the intended staged deletions of Xcode user data and blocked commit 1. Narrowed it to added/modified/renamed files; second run worked.
