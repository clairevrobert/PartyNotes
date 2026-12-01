# PROPOSED contract: party circle names, trophies, and the 3-tab UI (spec: specs/party-circle-ui-redesign-trophies.md)

Status: PROPOSAL (Q1 approved and applied; Q3c, Q-pkg and the x-count display answered by Claire, see the end). Not binding. Written by the agent for Claire's review. No code has been written.
The agent does not edit CONTRACTS.md; Claire copies in what she approves, adds the dated line to
docs/SCOPE_LOG.md, and records her choices in docs/DECISIONS.md (or tells the agent to).
Every item marked **[Q#]** needs Claire's answer. "Recommend" is a starting point, not a decision.

Base: Stretch 1 was merged (PR #7), so work branches from origin/main as `phase-7-ui-trophies`.
Claire's local scheme edit stays unstaged.

## What already exists (so Wave 3 extends, not rebuilds)

- Friends screen, username search and add, friend profile, Settings (change username, sign out), and
  "My profile" nights history all exist (FriendsView, ProfileView, SettingsView). They move into
  tabs; the code stays.
- Water is already distinguishable: a drink with `abvPercent == 0` is water (`DrinkDisplay.isWater`,
  `CircleView.totals` skips it). Mirrors carry `sizeMl` and `abvPercent`, so a viewer can compute a
  member's grams and water volume **without** any BAC number or weight. No water flag is needed.
- Username rename already exists (one batch, registry). Wave 1 item "updating username" needs no change.
- `peakLabel` per finished night is already computed on the owner's device with BACKit.

## Q1. Contract conflict: gating drink logging behind Start Night (Wave 2)

CONTRACTS section 3 "Behavior rules" says: *"Logging a drink with no active night: the app asks
'Start tonight?' and, if the user agrees, starts a night with `startedAt` equal to that drink's
time."* DECISIONS (2026-12-01, zero-gram drinks) also chose "start a night" for water with no night.
Wave 2 says drinks can only be logged after Start the Night.

What changes if Claire approves:
- The contract line above is replaced by: "Log buttons are disabled until a night is active. Back-dating
  still works through 'I started earlier' on the Start Night sheet." The rules are unchanged (they
  already reject drinks before `startedAt` or on an ended night).
- After the night ends, logging stays disabled (today the "Start tonight?" prompt would start a new one).
- The "Start tonight?" prompt in LogDrinkView and PhotoLogView becomes dead code and would be removed.
- **UI test flow that must change** (flow only, no assertion weakened): `SingleUserFlowUITests.swift`
  lines 36 to 42 tap `logButton` with no night and then the "Start tonight" button. The new flow taps
  `startNightButton`, then `confirmStartNight` (as PartyFlowUITests lines 37 to 39 already do), then
  `logButton`. The expected label "Buzzed" and the time-to-zero check stay.
- Also affected by the move to tabs (identifiers stay, navigation steps change): `partyLink` is used by
  PartyFlowUITests lines 23 to 65, `friendsLink` by AccountHelpers line 50, `settingsLink` by
  FriendsFlowUITests line 58 and AccountHelpers line 59. Each is a `NavigationLink` on Home today.
  Recommend: keep each identifier on the control that now does the equivalent job (the tab content or the
  Home "PartyCircle" button), and add one helper per test that selects the tab first.

Options: **(a) Gate as in the spec (recommend)**; (b) gate only alcoholic drinks, let water open the
prompt as today; (c) keep the contract and only reorder the buttons. **[Q1]**

## Q2. New data: circle name, trophies (contract text, CONTRACTS section 3 format)

### Collections

| Path | Fields | Notes |
| --- | --- | --- |
| `circles/{circleId}` | `creatorUid`, `createdAt`, `name` | **New field.** `name` is the circle's display name, 1 to 40 characters, set once at creation. The app fills the default `"<creator display name>'s Party Circle"` when the field is blank, so the stored value is never blank. Circles created before this tier have no `name`; the app shows "Party <code>". |
| `users/{uid}/trophies/{awardId}` | `trophyId`, `nightId`, `earnedAt` | **New.** One document per trophy per night. `awardId` = `<nightId>_<trophyId>`, so awarding the same trophy for the same night twice is a no-op (create-only). `trophyId` is one of the 9 ids. `earnedAt` is the server time. A profile shows "earned N times" by counting documents per `trophyId`, and the latest `earnedAt`. |

No weight, sex, email, BAC number, grams, drink list or circle code in a trophy document.

### Access rules (proposed)

| Data | Who can read | Who can write |
| --- | --- | --- |
| `circles/{circleId}` `name` | Members (same as the circle). | Create only, by the creator, as today. Keys limited to `creatorUid, createdAt, name`; `name` a string of 1 to 40 characters. No updates (so no renaming; **[Q2a]**). |
| `users/{uid}/trophies/{awardId}` | The owner, and anyone in a friendship with `uid` (**new thing friends can read; [Q2b]**). A friend can get one document and list the collection. | Create: the owner only, only if keys are exactly `trophyId, nightId, earnedAt`, `trophyId` is one of the 9, `awardId == nightId + '_' + trophyId`, `earnedAt == request.time`, and the source night `users/{me}/nights/{nightId}` has `endedAt` set (checked with `getAfter`, like `history`). Delete: the owner. No updates. |

A friendship still grants nothing else. Trophies on a friend's profile show only the trophy id, the night
it was earned (a date, from the id's night summary or the earned time), and the count.

**Privacy choice for Claire [Q2b].** A trophy tells friends something the night summary does not: for
example "Heavyweight Champion" says you drank the most in a circle, and "The Untouched Liver" says you did
not drink that night. Options: **(a) friends can read all 9 (the spec's "friend's profile shows trophies")**;
(b) friends can read only some trophies (the agent would add a `visible` allowlist in the rules); (c) the
owner can hide a trophy by deleting it (already allowed in the table above; recommend including this in
any option). Recommend (a) plus (c), the same model as night summaries. The inference limit in LIMITATIONS
gets one more bullet.

**[Q2a]** Can the creator rename a circle later? Recommend no (create-only), to keep the rule simple.

**[Q2c]** Should an invite show the circle name? An invite currently carries only `fromUid` and
`createdAt`; the friend sees the code once the invite is accepted. Recommend leaving invites as they are.

### Numbered rules tests (T-n). Each allow has its nearest deny.

1. A circle can be created with a `name` of 1 to 40 characters.
2. A circle with an empty name, a name over 40 characters, a non-string name, or an extra key is rejected.
3. A member can read the circle's `name`; a non-member cannot (existing read rule, now on the new field).
4. Nobody can update a circle's `name` (including the creator).
5. The owner can create a trophy for a night that has ended.
6. The owner cannot create a trophy for a night still running, for a night that does not exist, or
   in another person's `users/{uid}/trophies`.
7. A friend cannot create or delete a trophy in a friend's collection.
8. A trophy with an unknown `trophyId`, an extra key (for example a BAC number or a grams field), a missing
   key, or a wrong `awardId` is rejected.
9. `earnedAt` other than the server time is rejected.
10. A second create of the same `awardId` is rejected (no update path), so a repeat award never double counts.
11. The owner can read and list their trophies; a friend can get one and list them; a non-friend, a person
    who only sent a request, and a former friend cannot.
12. A friend still cannot read the friend's private profile, source nights, drinks, circle mirrors or circles.
13. The owner can delete a trophy; a friend and a third person cannot.

Mutation check (per AGENTS and the brief): after the tests are red-then-green, loosen each new rule in a
scratch copy via PN_FIRESTORE_RULES (name length, key allowlist, trophyId allowlist, awardId match,
`earnedAt == request.time`, `endedAt` check, friend read, no update, owner-only create), confirm a test
fails each time, and save the table under testdata/rules/. The existing 71 rules tests must still pass.

## Q3. Trophy definitions: exact thresholds needed from Claire (the agent must not invent these)

All checks use BACKit labels and thresholds exactly as they are (fixed). The tables below give the
recommendation to react to. Nothing here has been coded.

| Trophy | Spec says | What the agent needs from Claire |
| --- | --- | --- |
| `untouched_liver` | 0 alcoholic drinks in the night | **[Q3a]** Does a night with zero drinks logged at all (no water either) earn it, or must the night have at least one logged drink? Recommend: at least 1 logged drink (water counts) so tapping Start then End earns nothing. Alcoholic = grams above 0, same as `CircleView.totals`. An "unsure" drink counts as alcoholic (one standard drink, existing rule). |
| `buzzing_for_joy` | steadily Buzzed all night, never above | **[Q3b]** Which band, and checked when? Recommend: the highest level the night reached (`peakLabel`, computed at every drink time, the existing method) is exactly `buzzed`, and at least 2 alcoholic drinks. "Steadily" would need a lower bound too; options are "also never `sober` after the first drink" or just the peak rule. Recommend just the peak rule (testable, same method as the summary). Evaluated at the end of the night. |
| `goldilocks_zone` | reached Drunk but not excessive | **[Q3c]** Which label is "excessive"? Recommend: peak label is exactly `drunk` (0.08 to under 0.15); `veryDrunk` or higher is excessive. Alternative: excessive = `blackoutRisk` or higher, so `veryDrunk` also qualifies. |
| `heavyweight_champion` | highest total alcohol volume in the circle | **[Q3d]** Total grams or volume? Recommend: total **grams of alcohol** (BACKit grams from the mirrored `sizeMl` and `abvPercent`; water is 0). "Volume" would reward a big weak beer over a bottle of spirits. Tie rule: all tied members win, or none? Recommend all tied win. Minimum: at least 2 members with a night in the circle, and winning grams above 0. |
| `speedrunner` | shortest gap between consecutive alcoholic drinks (min 2 drinks) in the circle | **[Q3e]** Tie rule and minimum drinks. Recommend: for each member with at least 2 alcoholic drinks, take the smallest gap between two consecutive alcoholic drink times in that night; the member with the smallest gap wins; ties go to all tied members; a gap of 0 s is valid (two drinks logged at the same time). Needs at least 2 members who each qualify, else not awarded. Minimum 2 drinks per the spec. |
| `cinderella_award` | ended the night before 12:00 AM local time | **[Q3f]** The time zone is the device's current zone at the moment the night is evaluated (the owner's device; mirrors store no zone). A night that **starts** after midnight: recommend "before 12:00 AM" means before the first local midnight after `startedAt`, and a night that starts between 12:00 AM and 5:59 AM never qualifies. Also: does an `endReason == "inactivity"` end count (its `endedAt` is `lastActivityAt + 6 h`, not when they left)? Recommend: only `button` endings count. |
| `early_checkout` | first member in the circle to end their night | **[Q3g]** Based on `endedAt` or last activity? Recommend `endedAt`, button endings only (an inactivity `endedAt` is an artificial time), needs at least 2 members who each have a night in that circle. Ties are not possible to the microsecond; two ends within 1 s count as tied, both win. |
| `last_call_legend` | last active member standing at the end of the night | **[Q3g]** Recommend: the member whose night ended last. For a `button` ending use `endedAt`; for an `inactivity` ending use `lastActivityAt` (when they were last active, not the +6 h). Needs at least 2 members with a night in that circle. Tie within 1 s: both win. |
| `hydro_homie` | highest water intake in the circle | **[Q3h]** How is water counted? Recommend: total **mL** of drinks with `abvPercent == 0` in the night (the app already records these; a water drink with no size counts as 0 mL and cannot win). Alternative: number of water drinks. Needs at least 2 members with a night and winning mL above 0. Tie: all tied win. |

If Claire gives different numbers, they go into a new `TrophyRules` table with expected values in
`testdata/trophies/expected_values.md`, written by Claire or approved by her, **before** the unit tests.
Per AGENTS, expected values never come from the code.

## Q4. When circle-wide trophies are awarded

Circle trophies are the five that compare members: `hydro_homie`, `heavyweight_champion`, `speedrunner`,
`early_checkout`, `last_call_legend`. A device only sees other members' mirrors, so the answer must wait
until everyone is done. The four personal ones (`untouched_liver`, `buzzing_for_joy`, `goldilocks_zone`,
`cinderella_award`) depend only on the owner's own night and are written at End Night, in the same batch
as the end-of-night write and night summary, using the owner's own weight.

Proposed rule for circle trophies **[Q4]**:
- **Evaluated when the circle has ended** (`CircleRules.isEnded`, derived, no new stored state). A member's
  device checks on app open and on refresh: for each circle where the circle has ended and I have a night in
  it, read all members' mirrored nights and drinks, compute the winners with the trophy package, and write
  **my own** trophies if I am a winner (create-only, so repeats are safe).
- Why this is consistent: every member computes from the same mirrors and the same fixed rules, so all
  agree on the winner; each device writes only its own award, which the rules already restrict to the owner.
- A night shared with two circles can win the same trophy in both; the `awardId` is per night and trophy,
  so it counts once. (Option: key by circle too. Recommend not.)
- Circles with fewer than 2 members who have a night award no circle trophy (the "needs at least 2" in the
  table above).
- Alternative (b): evaluate when *I* end my night, with whatever the mirrors show then. Rejected as the
  recommendation because an early finisher could award `early_checkout` and a heavy drinker could later pass
  them. Alternative (c): the creator's device awards everyone: rejected, because rules only let the owner write
  their own trophies.
- A person who never reopens the app after a circle ends never gets their circle trophy. Documented in
  LIMITATIONS, not solved.
- After 3 days the owner can no longer write mirrors, so a late stragglers' mirror stays as last written;
  the evaluation uses what is readable. A member who is removed or leaves before the circle ends is not
  included, because their mirror is no longer readable by the rest (the same "removed members are ignored" rule).

## Q5. Rules cannot verify that a trophy is true

Same limit as `peakLabel`. The rules check keys, the id list, `earnedAt`, the awardId and that the night has
ended. They cannot check that a person actually drank the most, ended first, or was Buzzed. Anyone with a
modified client could award themselves any of the 9 trophies for any ended night of their own. This text
goes into docs/LIMITATIONS.md (under "What the security rules cannot enforce" and "What other signed-in
people can read") when the code lands. Not yet written; the agent will add it after approval.

## Q6. Scope

New scope beyond Stretch 1: circle names, 9 trophies, a 3-tab layout, and gated logging. Claire adds the
dated line to docs/SCOPE_LOG.md (the agent will not). Suggested wording for her to edit:
`2026-12-01: Stretch 1b: circle names, trophies (readable by friends), 3-tab UI, drinks only after Start the Night. See docs/proposals/trophies-ui.md.`

## Code plan after approval (nothing done yet)

- **Wave 1.** Failing tests first, committed alone: rules tests T-1 to T-13; a new local package
  `ios/TrophyKit` (pure Swift, depends only on BACKit and NightKit value types, no Firebase) with unit tests
  from Claire's expected values; circle-name default tests in NightKit (`CircleRules.create` gets an
  optional `name`). Then code, then the mutation table under `testdata/rules/`. The End Night hook calls
  TrophyKit for the four personal trophies; the circle trophies run on refresh (Q4).
  Optional placement instead of a new package: FriendsKit. Recommend a new package, because FriendsKit is
  about friendships and TrophyKit needs mirrors and BACKit. **[Q-pkg]**
- **Wave 2.** `TabView` with `house`, `person.2`, `person.crop.circle`; a tab-selection `@State` held
  above the three tabs (passed down as a `Binding`) so the Home "PartyCircle" button switches to tab 2.
  Home keeps the level label, the BAC number (your own phone only), time to zero. No night: only
  "Start the Night" and "PartyCircle" big buttons, log buttons disabled. Night active: log, photo log, end
  night and "PartyCircle". Identifiers kept: `startNightButton`, `logButton`, `photoLogButton`,
  `endNightButton`, `checkInButton`, `partyLink`, `levelLabel`, `bacValue`, `timeToZero`. One
  `NavigationStack` stays per sign-in state in `ContentView` (the TabView sits inside `.ready`, each tab
  with its own stack so sign-out from a pushed page still discards everything: the stack that matters is
  the one above the TabView, so signing out switches `session.state` and the whole TabView is replaced).
- **Wave 3.** People tab: a top-right "Friends" button (opens the existing FriendsView, whose "Add
  Friends" button opens the existing search); not in a circle: two big buttons, "Create a Party Circle"
  (name field, default `"<Your name>'s Party Circle"`) and "Join a Party Circle"; in a circle: header with
  the circle name and "Invite Friends" (reuses the invite code), members with name, drink count and level
  label, tap a member for their night's drinks (already readable). Profile tab: top-right gear opening
  Settings (existing), the existing nights history, an overall level, and a reusable `TrophiesSection`
  used on your own page and on a friend's page. Members still see only a level label and time to zero.

## What the agent needs from Claire before any code

1. Q1: option (a), (b) or (c).
2. Q2: approve or change the `name` field and the `trophies` collection, the access table and tests
   T-1 to T-13; Q2a (renaming), Q2b (friends read all trophies, owner can hide one), Q2c (invite shows name).
3. Q3: an answer for each of Q3a to Q3h (or "use your recommendation" per item).
4. Q4: evaluate circle trophies when the circle has ended (recommended), or another rule.
5. Q-pkg: new `ios/TrophyKit` package (recommended) or inside FriendsKit.
6. Q5 and Q6: confirm; Claire edits CONTRACTS.md, SCOPE_LOG.md and DECISIONS.md, or tells the agent to.
7. Confirm the test destination for later waves (default: an iPhone 17 simulator Claire is not using,
   isolated emulator ports 9599, 8580, 9699 only; stop and ask if they are busy).

## Claire's answers so far (Dec 1, 2026)

- Q1: option (a). CONTRACTS "Logging a drink with no active night" rewritten, DECISIONS entry added, UI test flow change approved.
- Display: a trophy shows its earn count, e.g. "Hydro Homie x3". Already supported: the count is the number of `trophies` documents with that `trophyId`.
- Q3c: Goldilocks = the night's highest level is exactly `drunk`, nothing higher.
- Q-pkg: trophy logic goes in a new `ios/TrophyKit` package.
- Open: Q2a to Q2c, Q3a, b, d to h, Q4 (see Cloud Function option below), Q5, Q6.

## Q4 alternative: Cloud Function awards (asked by Claire)

A Cloud Function could award circle trophies so nobody has to reopen the app, and so a modified app cannot
award itself one. Cost: a scheduled or triggered function, admin writes to `trophies` (the rules would then
deny owner creates), emulator tests for it, and a decision whether the four personal trophies also move
server side (that needs the function to read `private/profile`, which today only the owner reads).
Option (d): server awards the 5 circle trophies, phones still award the 4 personal ones.

## Claire's answers, round 2 (Dec 1, 2026)

- Q3a: Untouched Liver = no alcoholic drink logged. No minimum logged drinks (supersedes the agent's "at least 1").
- Q3b/c: BAC trophies use only the night's highest level (`peakLabel` method). No drink-count minimum.
  Buzzing for Joy = highest level exactly `buzzed`. Goldilocks = exactly `drunk`. (Reading: this applies to the
  two BAC trophies; Speedrunner still needs 2 drinks by definition.)
- Q3f: Cinderella = button end before midnight. Agent's reading, to confirm: the first local midnight after
  `startedAt`; a night that starts after midnight never qualifies; inactivity endings do not count.
- Q2c: **invites show the circle name.** New: `users/{uid}/invites/{c}` gets `circleName`. Proposed rules:
  keys limited to `fromUid, createdAt, circleName`, and `circleName` must equal the circle's `name` (the rules
  read it), so it cannot be forged. Extra tests: T-14 an invite with the right name works; T-15 a wrong name
  or an extra key is rejected. Existing S1-25 stays as is. Circles with no `name` (old ones): invite omits it.
- Q2a/Q2b: recommended set (no rename; friends read all 9; owner can hide one by deleting it).
- Open: Q3d, e, g, h details (ties and minimum members), Q4 awarding method, Q5/Q6 wording, whether the agent
  applies the new CONTRACTS text.
