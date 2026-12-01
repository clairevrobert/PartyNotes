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

## 2026-11-30 Bottles, cans, and packs (Claire)
- Question: how should a photo of a spirit bottle, a can, or a six-pack become a logged drink? Options: trust the model to say "one drink or many"; decide from container shape; decide in app code from drink type and label volume.
- Chose: the model only reports what it sees (`containerType`, one container's `sizeMl`, `packCount`). App code decides whether to ask. Packs: the model guesses the count, the user always confirms. Spirit/wine bottles above a size threshold: ask shots or glasses. Everything else: log the whole container, user can lower it. Reason: BAC depends only on grams, so a 40 oz beer is one container but about 3.3 standard drinks, and a wrong model guess must not silently change the math.
- Contract change approved by Claire: CONTRACTS.md section 2 (new fields and "Containers and servings").
- Pending Claire: the 200 mL `multiServeMinMl` threshold was proposed by the agent, not chosen by Claire. Confirm or change it.

## 2026-11-30 Added `ready_to_drink` drink type and `carton` container type (Claire)
- Added to the allowed values in CONTRACTS section 2. `ready_to_drink` = pre-mixed packaged drink; `cocktail` stays for unpackaged mixed drinks. `carton` = one carton or box; `pack` stays for several containers together. Both follow the existing "log the whole container" rule, unless it is a spirit or wine over 200 mL.

## 2026-12-01 ABV 0, unlabeled scoring, photo extension, live capture (Claire)
- Non-alcoholic drinks in labels.csv have ABV 0, but the contract range was 0 < ABV. Options: keep (a water bottle logs 14 g as unsure), allow 0, parser-only change. Chose: allow 0; she edited CONTRACTS to `0 <= abvPercent <= 95`. Reason: water should not count as a drink.
- Check B unlabeled drinks (wine glass, shot glass): chose report-only with grams error, a miss only if the type is wrong, over inventing tolerances.
- Photos stay `.jpeg`; replay matches by photoId. Chose that over renaming 20 files to `.jpg`.
- Live capture: approved one retry of the live call, then capturing all 20 only if it succeeded.

## 2026-12-01 Zero-gram drinks and the 200 mL threshold (Claire)
- No-alcohol drink (water, Red Bull) with no active night: show "nothing to log", or start a night and log it. Chose: start a night. Reason: people may want to log how much water they drink. The drink is saved to the night but skips the BAC tracker (NightKit rejects 0 g).
- `multiServeMinMl = 200` confirmed as proposed. Spirit or wine strictly above 200 mL asks shots or glasses.

## 2026-12-01 Party code alphabet and typed input (Claire)
- Options: keep CONTRACTS' 31 characters (no 0/O, 1/I/L); uppercase input only; bring back L and I (map 1 to I); bring back L and 1, leave I out. Chose the last: alphabet is `123456789ABCDEFGHJKLMNPQRSTUVWXYZ` (33 characters; no 0, O, I). Typed codes are trimmed and uppercased before joining.
- Reason: once everything is uppercase, L is not confusable with 1 or I. I stays out because it looks like 1.
- Pending Claire: CONTRACTS section 3 still lists the old alphabet. She edits the contract; the tests and expected_values.md already use the new one.

## 2026-12-01 Phase 4 circle decisions (Claire)
- Rules for Phase 4: open-rules emulator, temporary rules, or wait. Chose temporary `firebase/phase4.rules`, used only by Phase 4 scripts; firestore.rules stays deny-all until Phase 5.
- Check C runs the real Swift mirror code against the emulator (chosen) vs a Node script that re-implements the data model. Reason: it tests the code the app uses.
- Empty circle (no nights yet): stays open as a lobby until the 3-day cap (chosen) vs requiring a night to create a circle.
- Members see the level label and time to zero, never a BAC number. Unsure drinks count as one standard drink and show an "Unsure" badge. Water is shown but not counted as a drink.
- Full Start Night sheet ("I started earlier", party picker), "Share tonight", attach on join. Creator's member doc is written in the same batch as the circle.

## 2026-12-01 Phase 5 privacy rules (Claire)
- Base: branch from origin/main (Phase 4 merged). After the real rules pass, point the app scripts at firestore.rules and delete phase4.rules (done, ad4c28a).
- Gaps in phase4.rules, all resolved as recommended. (a) Close the mirror takeover: updating a mirror needs the existing ownerUid to be the caller. (b) The 6 h start bound applies on source create and when startedAt changes; mirrors get only the circle-age and 12 h checks. (c) The 6 h and 5 min drink bounds apply to the source drink; mirror drinks get only the future bound and the startedAt check, because attach copies old drinks. (d) Keep the contract: no mirror writes once the circle is 3 days old, documented in LIMITATIONS. (e) The owner may delete their own mirror night and drinks after leaving or removal; options were contract-literal (no) or allow deletes only. (f) Key allowlists on users/{uid} and on mirror nights and drinks; keep createdAt == request.time on circle create. (g) All mirror writes except deletes need current membership. (h) Document what rules cannot enforce.
- Reason for (e) and (f): both only reduce what members can read or leave behind.
- Tooling: @firebase/rules-unit-testing with Node, one script, isolated emulator ports. Time boundaries tested 2 s inside and 1 s beyond, since the emulator clock cannot be pinned. Storage rules tested in the emulator.
- startedAt: keep `startedAt <= request.time` literally as in CONTRACTS, no allowance for a fast phone clock and no contract change.
- Ended nights: add the check that a source drink cannot be created on a night with endedAt set.

## 2026-12-01 Phase 5 follow-ups (Claire)
- Accepted the agent-added 1 second tolerance in the rules (times within 1 s count as unchanged), so a Swift Date round trip cannot block writes on a night longer than 6 hours. It stays out of CONTRACTS.md; it is described in docs/LIMITATIONS.md and covered by the test labelled AGENT ADDITION. Option rejected: exact equality, which risks blocking long nights.
- Approved editing the two stale `phase4.rules` comments in ios/ and Packages/ (comment text only).

## 2026-12-01: UI direction
Claire chose a dark nightlife look with neon accents (pink, violet, cyan), like Partiful, applied to all views. Option considered: propose several directions first; she preferred to describe one herself. Implementation keeps List/Form structure so UI-test element queries and accessibility identifiers stay valid.

## 2026-12-01 Stretch 1: tighten users/{uid} reads (Claire)
- Options: leave `users/{uid}` readable by get and list; tighten to get only. Chose: get only, so friend search is an exact-username lookup and nobody can list every user.
- Claire authorized one edit to CONTRACTS.md section 3 (the `users/{uid}` row of the access table) for this only. Nothing else in CONTRACTS.md was changed by the agent.

## 2026-12-01 Stretch 1 design (Claire)
- Sign-in: email and password for everyone (no anonymous, no Google, no reset, no verification), username required at sign-up, unique through a registry. Options: keep anonymous with optional upgrade; Google. Reason: friends and usernames need accounts that survive a reinstall. Old anonymous accounts are dropped (fresh start).
- Friends: request and accept, crossing requests auto-accept, blocking out of scope. A friendship adds no read access except friends reading each other's night summaries.
- Friends see a summary only (date, start and end time, highest level), never weight, sex, BAC numbers or drinks. Published only after a night ends; past nights backfilled on first open; owner can delete a summary. Option rejected: live "currently drunk" level, and friends reading `private/profile` (kept owner-only after Claire confirmed she meant the summary).
- Invites: any circle member can invite a friend; the friend joins with the existing join rule.
- Claire asked the agent to apply Revision 2 to CONTRACTS.md (new "Stretch 1" subsection, section 5, section 6 wording). Agent additions inside it, for Claire to confirm: the rules require the source night to have `endedAt` set before a summary can be written (test S1-20), and the owner may update a summary.

## 2026-12-01 Drinks only after Start the Night (Claire)
- Options: (a) disable all logging until a night is started; (b) gate only alcoholic drinks and keep the "Start tonight?" prompt for water; (c) keep the contract and only reorder buttons. Chose (a).
- Supersedes the earlier choice (zero-gram drinks entry above) that water with no active night starts a night. Reason: one clear rule, Start the Night first.
- CONTRACTS section 3 "Logging a drink with no active night" rewritten at Claire's request. SingleUserFlowUITests changes only its flow (tap startNightButton and confirmStartNight before logButton).
- Trophies: an earned trophy shows how many times it was earned ("Name x3"). Goldilocks = the night's highest level is exactly Drunk, nothing higher. Trophy logic lives in a new local package ios/TrophyKit.

## 2026-12-01 Trophy rules and circle names (Claire)
- The Untouched Liver: anyone who logged no alcohol. No minimum number of logged drinks (water or nothing at all still counts).
- BAC trophies (Buzzing for Joy, Goldilocks) depend only on the night's highest BAC level, not on how many drinks. Goldilocks = highest level exactly Drunk.
- Cinderella: anyone who taps out (button) before midnight.
- Invites show the circle name. Circle name stays create-only and friends read trophies (recommended set kept).
- Cloud Function awarding: not decided yet. Claire first asked whether the app has Cloud Functions (only analyzeDrink and ping).

## 2026-12-01 Circle name is required on new circles (Claire)
- Options: keep `name` optional in the rules (existing circle-create test unchanged) vs require it (agent edits that test). Chose: require it.
- Test change, data shape only: firestore.test.mjs lines 106, 110, 111, 112 each gained `name`. Line 106 is an allow; 110 to 112 are denies that would otherwise fail for the missing name instead of their own reason (wrong creator, backdated createdAt, signed out). No assertion changed.

## 2026-12-01 Ended circle resets the People tab (Claire)
- Chose: reset screen after End the Night (PartyFlowUITests must change, wording still to come); reset only after circle trophies are awarded; UI-only reset (rules still let members read an ended circle's nights and drinks; Claire edits CONTRACTS and LIMITATIONS says it is a UI choice); an ended code or invite is left at once with a message.
- Options considered for each: keep the ended screen without the code (rejected), two-person test circle, award elsewhere, rules-level read block, hide ended invites.
- Not answered: what to do when trophy awarding fails (agent kept the circle until it succeeds). Claire declined more test questions ("no tests, in a rush").
