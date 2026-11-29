# PartyNotes: Project Brief for AI Coding Agents

Nov 29, 2026 · @claire

## How to use this doc

Read this whole doc before writing any code. It is the source of truth for what PartyNotes is, what is in scope, how it is tested, and who makes which decisions. The owner is Claire Robert (solo project, UT EID cvr444). An AI coding agent (Claude Code, Codex, or any other LLM agent) builds under her direction. "The agent" in this doc means whichever tool is in use.

- Save this file in the repo as `docs/BRIEF.md`. Keep `AGENTS.md` short (rules, test commands, and a pointer to this brief), because agents load it every session. Codex and most other agents read `AGENTS.md` directly. Claude Code reads `CLAUDE.md`, so if you use it, make that a one-line file containing `@AGENTS.md`.
- Where this doc and a request disagree, stop and ask Claire which one wins.
- Before writing feature code, write `docs/CONTRACTS.md` (see Architecture) and get Claire's confirmation.

## Project summary

PartyNotes is an iOS app (Swift/SwiftUI, Firebase, Gemini) where people who go out log each drink with a photo, see an estimated blood alcohol level as a label, and look out for friends in a one-night "party circle." It is also useful for friends who are not drinking.

It is three systems, each buildable and testable on its own:

1. **BAC engine:** pure math. Input is weight, sex, and timed drinks. Output is a BAC estimate, a label, and time until 0.00%. No UI, no network.
2. **Drink identification:** photo → Cloud Function → Gemini with Google Search → type, brand, size, ABV, and where each fact came from → grams of alcohol.
3. **Social layer:** circles, friends, feed, check-in, and the privacy rules that decide who sees what.

**Why it exists:** friends forget how much they have had, and Claire lost track of her own drinking once. The goal is safer nights out and more people going out together.

**Starting point:** nothing exists. Build from scratch in a new repo. Reuse only libraries, services, and published information (SwiftUI and iOS SDK, Firebase, Gemini API, the Widmark formula, the standard-drink definition, BAC ranges). No course homework code.

## What the proposal specifies

The original proposal (Oct 15, 2026) defines this core workflow:

1. **Sign in** and enter weight and sex. Both are required, private, and hidden from everyone else. Sex is explained to the user as: "It's used to calculate blood alcohol levels based on average body composition for your sex assigned at birth." Friends are added by username.
2. **Party circle:** a user creates a circle for one night out with a party code. Others join with the code. The creator can remove people.
3. **Log a drink:** the user takes a photo. A Firebase Cloud Function sends it to Gemini (`gemini-3.8-flash`) with Google Search. Gemini identifies type, brand, and size, looks up ABV (preferring the manufacturer's site), and reports the source of each fact. If it is unsure, it says so and the app logs one standard drink (14 g). The user can correct it.
4. **Estimate BAC** with the Widmark formula and show only a level label, recomputed every time the app opens so it falls over time. Also show the estimated time until BAC reaches 0.00%.
5. **Circle visibility:** members see each other's drinks and levels, and only members can. A night ends with an "End the Night" button, or after 6 hours with no drinks, photos, posts, or check-ins. Each person checks in when home safe.
6. **Feed:** a post photo summarizing the night goes to a friends-only feed showing when friends went out, what they did, and how much they drank. Nice-to-have: Uber/Lyft links.

**Formulas.** These are fixed by the owner. Do not change them.

```latex
grams = mL \times ABV \times 0.789

\Delta BAC(\%) = \frac{grams}{weight_{g} \times r} \times 100

r = 0.68 \text{ (male)}, \quad r = 0.55 \text{ (female)}

\text{elimination} = 0.015 \text{ points per hour, all users}
```

Drinks are processed in time order. Before each drink, BAC drops by 0.015 × hours since the previous event (never below 0), then the drink is added. The same decay applies from the last event up to now. One standard drink is 14 g.

**Level labels.** Label names are the owner's own mapping; effects come from alcohol.org.

| Label | BAC range | Effects |
| --- | --- | --- |
| Sober | below 0.02% | No notable effect |
| Buzzed | 0.02% to 0.049% | Relaxed, altered mood, poorer judgment |
| Tipsy | 0.05% to 0.079% | Exaggerated behavior, blurry vision |
| Drunk | 0.08% to 0.149% | U.S. legal driving limit; reduced coordination; slurred speech at 0.10% |
| Very drunk | 0.15% to 0.199% | Much less balance and muscle control |
| Blackout risk | 0.20% to 0.299% | Confusion, vomiting likely, blackouts begin |
| Dangerous | 0.30% and above | May be unconscious, risk of death; 0.40%+ can be lethal |

**Photos and disclaimer.** Drink photos are shrunk, used only for AI analysis, and deleted about 3 days after the night ends. Post photos are kept until the user deletes them. The app shows estimates only, is not medical advice or a safety guarantee, and must show this disclaimer to users. There is no age gate.

## Feedback on the proposal

The proposal was reviewed. Four points change how the project is built:

- **Keep the BAC checks.** They are the strongest part. They use hand-worked values from independent sources, and one case catches the "total minus elapsed time" bug.
- **Shrink the scope.** The planned demo covers friends, circles, sync, feed, member removal, and check-in, which is too much for one person in two weeks. Make one circle with photo logging and the level label the core. Add the feed, friends list, post photos, and scheduled photo deletion only after that works.
- **Add a replay mode.** Graders will not use Claire's Firebase plan or Gemini key. Saved photos and saved AI responses must power a replay mode that the demo and check B can run from.
- **Automate checks C and F.** Use security-rules tests against the Firebase Local Emulator Suite instead of manual testing with several accounts.

The proposal's own fallback is a single-user version with no groups, feed, check-in, or rideshare links. The new core sits between that fallback and the full plan.

## Scope: core first, stretch only after

Build in tiers. Do not start a tier until the one before it passes its checks.

| Tier | What it includes | Status rule |
| --- | --- | --- |
| Fallback | Single user: photograph own drinks, see own level label for the night. No groups, feed, check-in, or rideshare links. | Phase 2 delivers this. It must always work. |
| Core | Everything in Fallback, plus AI drink identification with replay mode, one party circle (create, join by code, creator removes member), members see each other's drinks and levels, End the Night and 6-hour auto-end, home-safe check-in. | The demo runs on this alone. |
| Stretch 1 | Friends list by username | Only after Core passes checks A to F. |
| Stretch 2 | Post photo and feed | After Stretch 1. |
| Stretch 3 | Friends-only visibility of feed and profile photos | Ships with Stretch 2. |
| Stretch 4 | Scheduled deletion of drink photos about 3 days after the night ends | After Stretch 2. |
| Stretch 5 | Uber/Lyft links | Last, nice-to-have. |

When scope changes, add a dated line to `docs/SCOPE_LOG.md` saying what changed and why. Claire's final slide deck reports these changes.

## Architecture and contracts

Write `docs/CONTRACTS.md` before any feature code, draft it for Claire to confirm, and treat it as binding. It must define three things:

1. **Firestore data model:** collections, fields, and who may read or write each one.
2. **Gemini response JSON:** `type`, `brand`, `sizeMl`, `abvPercent`, a `confident` flag, and a `sources` entry for each fact. Define the "unsure" case explicitly (the app then logs 14 g).
3. **BACKit API:** function names, inputs, and outputs for the BAC engine.

**Design decisions already made:**

- **BACKit is a standalone Swift package** with no UI, Firebase, or network code. Time comes in through an injected clock so tests can control it (needed for check E).
- **Private data is stored separately.** Firestore rules work per document, not per field. Weight and sex live in `users/{uid}/private/profile`, readable only by that user. Never put them on a document anyone else can read.
- **Each person's device computes their own BAC.** Other members' devices cannot, because they do not know the weight. The owner's device writes a snapshot `{bac, asOf}` to the circle. Viewers lower it by 0.015 per hour since `asOf`, which does not depend on weight, so labels still fall on other people's screens.
- **Drink analysis sits behind a protocol** with a `LiveAnalyzer` (Cloud Function and Gemini) and a `ReplayAnalyzer` (saved photo-to-JSON pairs). A launch flag chooses between them.
- **The Gemini key lives only in Cloud Function secrets.** Never in the app, the repo, or a plist.
- **Verify the model ID** `gemini-3.8-flash` and Google Search grounding with one real call in Phase 0 before building on it.
- **Security rules are tested, not trusted.** They live in `firebase/firestore.rules` with emulator tests beside them.

## Build phases

Work in this order. Each phase leaves something that runs. Use one branch per phase (`phase-N-name`) and keep `main` runnable.

1. **Phase 0, foundation.** Xcode project, Firebase project (Auth, Firestore, Functions, Storage), Emulator Suite running, and one real Gemini call to confirm the model ID. *Done when:* the app launches and signs in against the emulator.
2. **Phase 1, BAC engine.** BACKit with Widmark, decay, time-ordered drinks, and the label table. Claire writes the tests first from her hand-worked values (checks A and D). *Done when:* all A and D tests pass, including the two-drink case that must give about 0.025%, not 0.005%.
3. **Phase 2, single-user app.** Onboarding for weight and sex, photo-to-drink logging, label and time-to-zero display, recompute on app open (check E). *Done when:* drinks can be logged and the label falls with no new input. This is the fallback scope.
4. **Phase 3, AI pipeline and replay.** Cloud Function, response parser, unsure-to-14 g rule, user correction, and replay mode. *Done when:* check B's 20 photos run from replay and one live call works.
5. **Phase 4, one circle.** Create, join by code, creator removal, live member drinks and levels, End the Night, 6-hour auto-end, home-safe check-in. *Done when:* Alice's drink appears on Bob's device and the demo core path works.
6. **Phase 5, privacy rules and emulator tests.** Firestore rules and rules tests for checks C and F. *Done when:* tests prove a removed member loses access and no one can read another user's weight or sex.
7. **Phase 6, stretch.** Friends list, then feed and post photo, then friends-only visibility, then scheduled photo deletion, then rideshare links. Each only if the previous phase is solid.

## Checks A to F

Every check must be runnable by one script in `scripts/` so a grader can run it without Gemini or Firebase credentials. Keep inputs, commands, and results in the repo.

| Check | What it proves | How it runs | Phase |
| --- | --- | --- | --- |
| A. BAC math | Widmark, decay, and time-ordering match hand-worked values | Unit tests in BACKit | 1 |
| B. Image identification | Type, brand, size, and ABV from 20 labeled photos | Eval script over replay data | 3 |
| C. Sync | A drink logged on one account appears correctly on the other, and group totals match | Emulator-based tests | 4 and 5 |
| D. Boundaries | BAC values at range edges map to the right label | Unit tests in BACKit | 1 |
| E. Time | A night with no activity for 6 hours ends, and labels fall with no new drink | Unit tests with injected clock | 2 |
| F. Privacy | A non-friend cannot read the feed, a removed member loses access, and no one can read another user's weight or sex | Security-rules tests on the Local Emulator Suite | 5 |

**Check A expected values.** These come from independent sources (the WSP Widmark document, the University of Toledo decay table, and an online BAC calculator), not from the code. Claire re-verifies them by hand when the tests are written.

| Case | Setup | Expected |
| --- | --- | --- |
| 1 | 180 lb male, 4 drinks (56 g), 2 hours later | 0.101% minus 0.030 = 0.071%, Tipsy |
| 2 | 125 lb female, 3 drinks (42 g), 2 hours later | 0.135% minus 0.030 = 0.105%, Drunk |
| 3 | Same male, one drink at 8 pm and one at 11 pm | About 0.025% right after the second, Buzzed. A "total minus elapsed time" method wrongly gives 0.005%, Sober. |
| 4 | Decay only, starting at 0.200% | 0.095% after 7 hours, 0.000% after 14 |

**Check D edge values:** 0.049, 0.05, 0.079, and 0.08 must map to the correct labels.

**Check B rules.** 20 photos where Claire knows type, brand, size, and ABV from the label. For packaged drinks, the looked-up ABV must exactly match the label (5 and 5.0% are equal). Report packaged and unlabeled drinks (draft beer, mixed drinks) separately, give the grams-of-alcohol error for each miss, and list the misses. The eval runs from saved responses; one live run is optional.

**Hard rule for tests:** an agent may draft tests from Claire's written specs, but expected values must never be computed by the code under test or invented by the agent.

## Repository layout and git habits

The repo is Claire's own, new, and public-safe. It must hold test inputs, commands, results, an agent log, and a scope log.

```markdown
PartyNotes/
  README.md                 what it is, how to run tests and the replay demo, disclaimer
  AGENTS.md                 short shared rules; points to docs/BRIEF.md (this brief)
  docs/
    PROPOSAL.pdf
    CONTRACTS.md            data model, Gemini JSON, BACKit API
    SCOPE_LOG.md            dated: what changed and why
    AGENT_LOG.md            per task: what was asked, accepted/corrected/rejected
    LIMITATIONS.md          what the app cannot handle
  ios/                      Xcode project, SwiftUI Features/ and Services/
  Packages/BACKit/          pure-Swift BAC engine and its tests
  firebase/                 functions/, firestore.rules, storage.rules, rules tests
  testdata/
    bac/expected_values.md  hand-worked values with sources
    images/                 photos/, labels.csv, replay/, results/
  scripts/                  run_unit_tests.sh, run_rules_tests.sh, run_image_eval.sh
```

**Git habits:**

- One commit or PR per phase task, with specific messages such as `BACKit: add decay with time-ordered drinks`.
- For BACKit, commit the failing tests before the code that passes them. History then shows the specs came first.
- Add `.gitignore` entries for `GoogleService-Info.plist`, `.env`, and `firebase/functions/.env`. Commit a `.env.example` with placeholder names only.
- Commit only photos of drinks, never faces or friends, since the repo may be public.
- Never commit secrets. If one is committed by mistake, tell Claire so the key can be rotated.

## How to orchestrate agents

Use one AI agent (Claude Code, Codex, or another LLM) across many focused sessions, not one permanent agent per system. The three systems share contracts, so separate long-lived agents would each invent their own version and Claire would spend her time reconciling them.

**Each session is one task with a four-part brief:**

1. **Goal:** for example, "Implement decay in BACKit."
2. **Inputs:** the relevant section of this brief, `docs/CONTRACTS.md`, and the failing tests Claire wrote.
3. **Boundaries:** which folders may change, and what must not (for example, "Do not edit the tests").
4. **Done when:** the exact command that must pass.

Start a fresh session per task so no stale assumptions carry over.

**Parallel work.** After the contracts exist, these touch different folders and can run side by side:

| Track | Folder | Depends on |
| --- | --- | --- |
| BAC engine and tests | `Packages/BACKit/` | Contracts, Claire's expected values |
| Security rules and emulator tests | `firebase/` | Contracts (data model) |
| Cloud Function and response parser | `firebase/functions/` | Contracts (Gemini JSON) |

SwiftUI screens depend on all three, so build them after.

**Separate reviewer session.** For the BAC math and the security rules, open a new session that has not seen the work. Using a different tool from the one that wrote the code works well. Give it the code and the spec, not a conclusion, and ask it to find mismatches. An agent that wrote the code tends to approve it.

**Division of labor:**

- *Claire owns:* architecture and data model, scope and cuts, UI design, the definition of drinking level (formula, ranges, what users are asked for), what the AI returns and what happens when unsure, test design and pass criteria, and privacy choices (who sees what, who removes members, photo deletion).
- *Agents do:* SwiftUI views and view models, data models and Firebase integration, the Cloud Function and parser, draft tests from Claire's written specs, and debugging help.

**Logging.** After each task, add an entry to `docs/AGENT_LOG.md`: which tool was used, the task, what the agent produced, what Claire accepted, corrected, or rejected, and the commit hash. Claire reads every diff before accepting it.

## Rules for AI coding agents

**Do:**

- Work on one task at a time, inside the folders the task names.
- Run the stated "done when" command and report the real result, including failures.
- Ask Claire when a contract, scope item, or privacy choice is unclear. Do not guess on those.
- Keep the app's limits visible: the disclaimer in the UI, and the limitations in `docs/LIMITATIONS.md`.
- Add an entry to `docs/AGENT_LOG.md` after each task and a line to `docs/SCOPE_LOG.md` for any scope change.

**Do not:**

- Change the formulas, label ranges, or the 0.015 elimination rate without Claire's approval.
- Edit or weaken a test to make it pass, or compute a test's expected value with the code under test.
- Start a later scope tier before the earlier one passes its checks.
- Put weight or sex on any document other than the private profile, or read them on another user's behalf.
- Put the Gemini key or any secret in the app, the repo, or a log.
- Present BAC as medical advice or as exact. Everything shown is an estimate.

**Limits to state in the demo** (also in `docs/LIMITATIONS.md`):

- Widmark assumes every drink is fully absorbed and ignores food, tolerance, and health. Because absorption is instant, the app shows the peak right after drinking, when real BAC would still be rising.
- One fixed elimination rate (0.015 per hour) is used for everyone, though studies find it slightly faster in women on average. The formula has only male and female values.
- Pour size and exact strength cannot be told from a photo alone (a 12 oz beer at 10% is two standard drinks). The app uses the size and ABV the AI reads or finds, else one standard drink, so it can be wrong for strong or large pours, drinks with no company listing, or a different product version.
- Mixed drinks are hard to identify, brand guesses can be wrong, and unlogged drinks are invisible.

## Open questions for Claire

Resolve these before or during the phase named. Until answered, the agent should ask rather than assume.

- [ ] **Label gaps (Phase 1).** The ranges leave gaps, such as 0.0495 between "0.049" and "0.05". Proposed rule: compare the unrounded BAC against the lower bound of each label (for example, 0.05 or above is Tipsy), so 0.0495 is Buzzed. Confirm.
- [ ] **Numeric BAC visibility (Phase 4).** If members can see drinks (so grams) and a numeric BAC snapshot, someone could estimate another member's weight times r. Options: store only a coarse snapshot, or accept it and word the privacy claim as "never directly readable." Which one?
- [ ] **Model and cost (Phase 0).** Does `gemini-3.8-flash` with Google Search work with Claire's key, and does Cloud Functions require Firebase's paid plan? The proposal accepts the cost for now.
- [ ] **Real deadline.** The feedback assumes about two weeks. Confirm the date so phases can be sized to it.
- [ ] **20-photo set (Phase 3).** Which drinks, how many packaged versus draft or mixed, and confirmation that photos show only drinks.
- [ ] **6-hour auto-end (Phase 2 and 4).** Proposed: evaluate on app open, using the injected clock, so check E is testable without a scheduled function. A scheduled server job could be added later. Confirm.
- [ ] **Party code (Phase 4).** How the code is generated, whether it expires, and whether it stops working when the night ends.
