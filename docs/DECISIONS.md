## 2026-11-29 Exposed GoogleService-Info.plist (Claire)
- Options: leave history alone and restrict the key; rewrite history; rotate by making a new Firebase app.
- Chose: new Firebase iOS app, old one deleted, plus a history rewrite and force-push. Reason: the repo is public, so only rotation really fixes the exposure.

## 2026-11-29 Commit style (Claire)
- Chose separate commits per change (hygiene, move, wiring, config, check results) over one Phase 0 commit, so history is easier to read.

## 2026-11-30 Phase 2 logging, ended-night display, activity time (Claire)
- Photo-to-drink logging in Phase 2: manual entry only (typed name/size/ABV, or one standard drink) vs a photo stub vs a replay-style stub. Chose manual only; photo logging moves to Phase 3. Entry sits behind a protocol so an analyzer can plug in later.
- Display after a night ends by inactivity: keep decaying with the real BACKit estimate (chosen) vs show sober/ended. Reason: BAC is still above 0 when the 6 h window closes.
- `lastActivityAt` after logging a drink: time of logging (chosen) vs the drink's own time. Reason: activity is when the user acted, so a back-dated drink still keeps the night open.
- Check E expected values: Claire approved the rows E1 to E7 drafted from CONTRACTS wording and A5, now in expected_values.md.
