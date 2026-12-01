# PROPOSED contract: Stretch 1, friends list by username

Status: PROPOSAL. Not binding. Written by the agent for Claire's review (Gate 2).
CONTRACTS.md section 6 says to add the contract there before starting. The agent does not edit
CONTRACTS.md; Claire copies in what she approves. Every item marked **[Q#]** depends on one of
the questions at the bottom. Where there is a choice, the proposal shows the agent's
recommendation, which is a starting point and not a decision.

Waiver note: Check B is not passing (0 of 18 packaged drinks have a replay file). Claire chose to
waive it for this tier and logs the waiver in docs/SCOPE_LOG.md herself.

---

## What this tier is

Two people who know each other's username can become friends, if both agree. A friend list is
all this tier delivers. It does **not** let friends see each other's nights, drinks or photos
(Stretch 3) and does not touch circles (see Q8).

## Collections and fields (proposed)

| Path | Fields | Notes |
| --- | --- | --- |
| `users/{uid}` | `username`, `displayName`, `createdAt` (unchanged keys) | `username` already exists in the contract but the app never writes it today (only the seed script does). Stored lowercase. |
| `usernames/{username}` | `uid`, `createdAt` | **Registry.** The document ID is the username, so Firestore itself guarantees uniqueness. Written in the same batch as `users/{uid}.username`. |
| `users/{uid}/friendRequests/{fromUid}` | `fromUid`, `createdAt` | Incoming request to `uid`, created by the sender. **[Q2]** |
| `friendships/{pairId}` | `uids` (array of the two uids), `createdAt` | `pairId` = the two uids sorted ascending and joined with `_`. One document per friendship, so unfriending is one delete. **[Q2]** |
| `users/{uid}/blocked/{otherUid}` | `blockedAt` | Owner only. **[Q5]** |

- Username format **[Q1]**: 3 to 20 characters from `a-z 0-9 _`, stored lowercase. The rules check
  the document ID against that pattern. Reserved words are not enforced by rules.
- No email, weight or sex in any of these documents. The `users/{uid}` key allowlist stays.

## Access rules (proposed)

| Data | Who can read | Who can write |
| --- | --- | --- |
| `usernames/{name}` | Any signed-in user, **get only** (look up one exact username). No list or query. **[Q4]** | Create: the owner, only if `uid == me`, ID matches the pattern, `createdAt == request.time`, and `users/{me}.username` is set to this name in the same batch. Update: nobody. Delete: the owner of that name. |
| `users/{uid}` (change to an existing rule) | Today: any signed-in user, get and list. Proposed: **get only**. **[Q4]** | Owner, as today, plus: if `username` is present it must have a registry document owned by the writer, in the same batch. |
| `users/{uid}/friendRequests/{from}` | The recipient (`uid`) and the sender (`from`) | Create: only the sender (`from == me`, `uid != me`), no existing friendship, and the recipient has not blocked the sender **[Q5]**. Delete: the recipient (decline) or the sender (cancel). No updates. |
| `friendships/{pairId}` | Either of the two people. A query is allowed only as `uids array-contains me`. | Create: only by the recipient accepting, i.e. `me` is in `uids`, `pairId` is correct, and the request from the other person to me exists. Delete: either of the two (unfriend). No updates. |
| `users/{uid}/blocked/**` | Owner only | Owner only |

Friend check used later by Stretch 3: `exists(friendships/<pairId(a, b)>)`. This tier only
builds and tests it.

## Behavior rules (proposed)

- **Choose a username:** the user picks one after sign-in. The app writes `usernames/{name}` and
  `users/{uid}` (with `username`) in one batch. If the name is taken the batch fails and the user
  picks another. Users who already exist have no username and cannot be found until they pick one.
- **Change username [Q1]:** one batch deletes the old registry document and creates the new one.
  Old names are released immediately.
- **Find a friend:** the user types an exact username. The app reads `usernames/{name}`, then
  `users/{uid}`, and shows display name and username. There is no search-as-you-type, no list.
- **Send a request:** creates `users/{them}/friendRequests/{me}`. Cannot send to yourself, to
  someone you are already friends with, or to someone who blocked you.
- **Accept:** the recipient creates `friendships/{pairId}` and deletes the request in one batch.
- **Decline or cancel:** delete the request.
- **Both people send each other a request:** treated as an accept. The app does this by creating
  the friendship, since each request already proves consent. **[Q2]**
- **Unfriend:** either person deletes `friendships/{pairId}`. Effect is immediate for both.
- **Block [Q5]:** the blocker writes `users/{me}/blocked/{them}`, deletes any friendship and any
  request in either direction (in one batch), and the blocked person cannot send new requests.
- **What a friend can read in this tier:** nothing beyond what any signed-in user can already
  read (public profile). Being a friend adds no data access yet. **[Q3]**
- **Friends and circles:** unchanged. Circles stay code-based. **[Q8]**

## What this tier exposes, and to whom

| Data | Visible to |
| --- | --- |
| `username`, `displayName` | Any signed-in user who knows the exact username (and, today, anyone who can list `users`; see Q4) |
| The fact that a username exists | Any signed-in user, by exact lookup (a taken name cannot be hidden) |
| Who your friends are | You and that friend only. Not friends of friends. |
| Pending requests | The sender and the recipient only |
| Your block list | You only |
| Weight, sex, email | Never put in any of these documents |

Known leaks of the design, for LIMITATIONS: an exact username lookup confirms an account exists;
a denied request write can reveal a block unless the app shows a neutral message **[Q5]**;
rules cannot rate-limit requests, so someone can spam requests (blocking is the defense).

## Rules tests this tier needs (numbered S1-n; each lists its source line)

Source for every expected outcome is this proposal, once Claire approves it into CONTRACTS.md.
Nothing is derived from the rules under test. Each allow has its nearest deny.

Registry and username
1. S1-1 A user can create `usernames/{name}` together with their own `users/{uid}.username`.
2. S1-2 (deny) A second user cannot claim a name that already exists.
3. S1-3 (deny) A user cannot create a registry document whose `uid` is someone else's.
4. S1-4 (deny) A registry document without the matching `users/{uid}.username` in the same
   batch is rejected, and a `users/{uid}.username` without a registry document is rejected.
5. S1-5 (deny) A name with uppercase, fewer than 3 or more than 20 characters, or a character
   outside the pattern is rejected.
6. S1-6 Exact `get` of `usernames/{name}` works for any signed-in user; (deny) a list or query on
   `usernames` fails; (deny) signed-out `get` fails. **[Q4]**
7. S1-7 The owner can delete their registry document; (deny) another user cannot; (deny) nobody
   can update one.
8. S1-8 Changing username in one batch works and frees the old name; (deny) taking someone
   else's new name in that batch fails.
9. S1-9 (deny) `createdAt` other than the server time is rejected on a registry create.
10. S1-10 (deny, if Q4 = get only) listing `users` fails while `get users/{uid}` still works.

Requests, friendships, unfriend
11. S1-11 Alice can create `users/bob/friendRequests/alice`; both can read it; (deny) Carol cannot.
12. S1-12 (deny) Alice cannot create a request with `fromUid` set to Carol, cannot send one to
    herself, and cannot create a request in Bob's name toward Carol.
13. S1-13 Bob can accept: batch creates `friendships/alice_bob` and deletes the request.
14. S1-14 (deny) Alice (the sender) cannot create the friendship herself; (deny) Carol cannot
    create a friendship between Alice and Bob; (deny) a friendship with a wrong `pairId` or a `uids`
    that does not match it is rejected; (deny) a friendship with no request is rejected.
15. S1-15 Both friends can read the friendship; a query `uids array-contains me` works; (deny)
    Carol cannot read it; (deny) a query for someone else's friendships fails.
16. S1-16 Either friend can unfriend; (deny) Carol cannot delete it; (deny) nobody can update one.
17. S1-17 After an unfriend, `exists(friendships/...)` is false for both, so the Stretch 3 friend
    check fails: a test reads a throwaway probe document guarded by that exact check function.
18. S1-18 Decline (recipient delete) and cancel (sender delete) work; (deny) Carol cannot delete.
19. S1-19 (deny) A request cannot be sent to someone who is already a friend.
20. S1-20 Mutual requests end as one friendship. **[Q2]**

Block
21. S1-21 Blocking deletes the friendship and requests and the blocked person cannot send a
    new request; (deny) the blocked person cannot read or write the blocker's block list; (deny)
    a third person cannot write someone else's block list. **[Q5]**
22. S1-22 Unblocking (owner delete) lets requests work again. **[Q5]**

Privacy (check F, friend half)
23. S1-23 A friend still cannot read the other's `users/{uid}/private/profile` or
    `users/{uid}/nights/**` (the friendship grants nothing yet). Weight, sex and email never
    appear in any new document (key allowlist test on registry, request, friendship).
24. S1-24 (note) The check F line "a non-friend cannot read the feed" still has no test: the feed
    is Stretch 2 and 3. This tier delivers the friend check that test will use.

All 42 existing rules tests must keep passing. Changing `users/{uid}` (get only, username must have
a registry document) touches existing tests [C1] and the allowlist test; their expected values do not
change, but new rows are added. **[Q4]**

## Questions for Claire (the agent has not decided any of these)

**Q1. Usernames: uniqueness and format.** Recommended: registry `usernames/{name}`, lowercase
`a-z0-9_`, 3 to 20 characters, renaming allowed (old name freed). Options: allow dots or hyphens;
make names permanent; add a reserved-word list (cannot be enforced by rules without listing
every word in the rules). Also: existing users have no username today. Do you want a required
"pick a username" step after sign-in, or optional?

**Q2. Request or one-sided add?** Recommended: request and accept (both must agree), stored as a
request plus one `friendships` document. One-sided add ("follow") would expose a person to
anyone who adds them, which does not fit a privacy-focused app. Also: should two crossing
requests auto-accept (proposed) or stay as two requests?

**Q3. What can a friend read in this tier?** Recommended: nothing new. Friends see only the
public profile. Night and photo visibility come in Stretch 3. Confirm, or name anything else.

**Q4. Can username search enumerate users?** Today `users/{uid}` allows any signed-in user to
get and to list, so anyone signed in could page through every username and display name, and
this stays true whatever the registry does. Recommended: change the read rule on `users/{uid}`
from "read" to "get only", and make the registry get-only, so you can look up an exact name but
not list. This changes a row in the CONTRACTS access table, so it needs your approval. Does
anything else need to list `users`? The agent found no such code in ios/ or Packages/ (only gets
and sets), but the Swift code has not been run against the tightened rule. Options: tighten
(recommended), or leave it and say in LIMITATIONS that all usernames and display names are
readable by any signed-in user. Because uids are visible to circle members, enumeration by uid
alone is possible either way; `get` limits it to people who know a uid or a username.

**Q5. Unfriend and block.** Unfriend is symmetric and silent (proposed). Do you want block in this
tier at all? Block adds a collection and rules, and it matters because request spam cannot be rate
limited. If yes: should the blocked person be able to tell? With rules, a denied write is
distinguishable from an accepted one, so "request failed" would reveal a block unless the app
shows the same neutral message for all failures. Should block also hide the blocker from the
blocked person's username lookup? (Not possible with the registry as designed: lookup is public.)
Should blocking also remove them from any shared circle? (Proposed: no.)

**Q6. Where does the work go (paths)?** Needed from you:
- `firebase/` (firestore.rules, rules-tests, seed.mjs, scripts/run_rules_tests.sh if needed): yes?
- `ios/PartyNotes/` for the screens (username step, find, requests list, friends list): yes?
- `Packages/NightKit` or a new `ios/FriendsKit` package for the batch helpers and unit tests
  (like AnalysisKit did)? The agent recommends a new local package so the logic is tested with no
  UI and NightKit is untouched. Which?
- `README.md`, `docs/LIMITATIONS.md`, `docs/proposals/`, `testdata/rules/`: yes? (Needed by the task.)
- `docs/CONTRACTS.md`: you edit it. The agent will not.

**Q7. Scope of UI.** Is a minimal UI enough (one Friends screen, one username screen, entry
point from Home), or do you want more? The UI is tested only by an added UI test if you ask for one.
Claire's uncommitted UI redesign is in the working tree. Should the agent build on top of it
without committing it? (The agent will not commit those files.)

**Q8. Friends and circles.** Recommended: no connection in this tier. Circles stay code-based.
Options: "invite a friend to a party" (needs a new invitation document and a rule that lets one
user add another to `members`, which today only the user themselves can do), or an auto-suggest
of friends when sharing tonight. Either is a separate privacy choice, so the agent would not build it
without your answer.

**Q9. Account deletion.** `users/{uid}` can be deleted by its owner today. If it is, should the
registry name and friendships be removed? Rules cannot cascade; the app would have to delete them
in a batch. Proposed: delete is not offered in the app, so list it in LIMITATIONS. OK?

**Q10. Existing quirk (no action unless you say).** The app's `writeProfileName` rewrites `createdAt`
on every call with `merge: true`. Harmless today. With a username allowlist and registry batch
it would also resend `username`. The agent would keep that call and add the username batch beside it.

---

# Revision 1 (after Claire's first answers)

## Answers recorded
- Q1: picking a username is **required** after sign-in (existing users get a gate screen).
- Q2: request and accept; crossing requests auto-accept.
- Q3: "reads nothing new" is defined below.
- Q5: **blocking is out of scope.** The `blocked` collection, the block clause in the request rule,
  and tests S1-21 and S1-22 are removed. Request spam cannot be rate-limited by rules; this goes
  in LIMITATIONS.
- Q6: agent may touch `firebase/`, `ios/PartyNotes/`, a new local package `ios/FriendsKit`,
  README.md, docs/LIMITATIONS.md, docs/proposals/, testdata/. Not CONTRACTS.md, not Packages/.
- Q7: build on the redesign (now committed). Q9: no account deletion in the app (LIMITATIONS).

## Q3 defined: "a friend reads nothing new"
A friendship adds no read access to anything. A friend still cannot read your
`users/{uid}/private/profile`, source nights or drinks, drink photos, circle mirrors, or circles
(only circle members read those). The only documents that mention the friendship are
`friendships/{pairId}`, readable by the two people in it. Friends can read `username` and
`displayName` exactly as any signed-in user can. Tested by S1-23.

## New ideas from Claire, each needing a decision (not yet in scope)

**A. Invite a friend to a circle (proposed shape).** `users/{friend}/invites/{circleId}` with
`fromUid`, `createdAt`. Created by a circle member who is friends with the recipient, while the
circle is under 3 days old. The recipient reads and deletes it, and joins using the **existing**
join rule (they create their own `members` doc), so the `members` rules do not change and a
removed person still cannot rejoin. The invite contains the party code, so the friend learns the code
(which is what a code share does today). Proposed tests: S1-25 a member can invite a friend; S1-26 (deny)
a non-friend cannot be invited; S1-27 (deny) a non-member cannot invite; S1-28 (deny) a third person
cannot read the invite; S1-29 (deny) no invite once the circle is 3 days old; S1-30 a removed member
who is invited still cannot join (existing rule).

**B. Profile page with circle history and how much you drank.**
- *Your own page (no new exposure):* built from your own `users/{uid}/nights` and drinks, which are
  already owner-only. It would show past nights, the circles each night was shared with
  (`circleIds`), and drinks and grams per night. No weight is needed. No new rules.
- *Seen by others (a privacy choice, not built unless Claire says):* needs a new readable summary
  document, because source nights stay owner-only. It is Stretch 3 (friends-only visibility of profile).
  More drink history readable by others also makes the weight-times-r inference (CONTRACTS section 4)
  easier over time.
- Limits of the data: a circle is only listed if a night was shared with it; circles you joined with
  no night do not appear in `circleIds`. Circles have no name, only the party code.
- This is new scope beyond the tiers, so it needs a dated line in docs/SCOPE_LOG.md once approved.

---

# Revision 2 (proposed CONTRACTS text; Claire edits CONTRACTS.md herself)

Claire's answers: friends read a **summary only**; weight and sex stay owner-only; the summary
shows the **highest level** reached each night and when the night happened. Sign-in becomes
**email and password only**, no anonymous accounts, no Google, no reset, no verification;
sign out goes in a Settings screen. Two simulators can stay signed in as different accounts
(each simulator keeps its own sign-in), and the seed accounts already have passwords.

## Proposed replacement for CONTRACTS section 5 (Sign-in)
Email and password through Firebase Authentication. The sign-up screen asks for email, password,
display name and username; it creates the account, then claims the username (see section 3,
`usernames`) in one batch. If the username is taken, the account exists and the app keeps the
user on a "pick another username" screen until a claim succeeds; the rest of the app is blocked
until then. Sign-in uses the same screen. No password reset and no email verification in this
tier. The email address stays in Firebase Auth only and is never copied into any Firestore
document. Anonymous sign-in is removed. Tests and the demo use fake accounts on the Auth Emulator
(the seed script already creates Alice, Bob and Carol with passwords).

## Proposed additions to CONTRACTS section 3
Collections (add to the table):
| Path | Fields | Notes |
| --- | --- | --- |
| `usernames/{username}` | `uid`, `createdAt` | Registry; the ID is the lowercase username. |
| `users/{uid}/friendRequests/{fromUid}` | `fromUid`, `createdAt` | Incoming request. |
| `friendships/{pairId}` | `uids` (2 uids), `createdAt` | `pairId` = both uids sorted, joined by `_`. |
| `users/{uid}/invites/{circleId}` | `fromUid`, `createdAt` | Invite to a circle, from a member who is the recipient's friend. |
| `users/{uid}/history/{nightId}` | `startedAt`, `endedAt`, `peakLabel` | **Friends-readable summary** of one finished night. `peakLabel` is one of `sober, buzzed, tipsy, drunk, veryDrunk, blackoutRisk, dangerous`. Same `nightId` as the source. No BAC number, no drinks, no grams, no circles, no weight, no sex. |

Access (add to the table):
| Data | Who can read | Who can write |
| --- | --- | --- |
| `usernames/{name}` | Any signed-in user, get only | Create: owner, only with the matching `users/{uid}.username` in the same batch. Delete: owner. No updates. |
| `users/{uid}/friendRequests/{from}` | Sender and recipient | Create: sender. Delete: either. |
| `friendships/{pairId}` | The two people | Create: the recipient accepting a request. Delete: either person. |
| `users/{uid}/invites/{circleId}` | The recipient and the sender | Create: a current member of that circle, under 3 days old, who is friends with `uid`. Delete: the recipient or the sender. |
| `users/{uid}/history/{nightId}` | Owner, and anyone in a friendship with `uid` | Owner only. |

Behavior (add):
- **Publishing a summary:** when a night ends (button or inactivity) the owner's device computes the
  highest level the night reached (using BACKit at each drink time, since a peak can only occur when a
  drink is added) and writes `history/{nightId}` in the same batch as the end-of-night write.
  Nothing is published while the night is still running. **[Q11]**
- **Unfriending** removes the friend's read access to every summary at once (their check is the
  `friendships` document). **[the summary is not copied per friend]**
- **Profile page:** your own page lists your finished nights from your source data (date, level,
  drinks and grams, circles shared). A friend's page lists that friend's `history` documents
  (date, start and end time, highest level) and nothing else.
- **Invites:** the friend sees the invite and taps Join, which uses the existing join rule
  (`members/{uid}`), so a removed person still cannot rejoin and a circle over 3 days cannot be joined.
- Everything else from the proposal above (requests, auto-accept on crossing requests, unfriend,
  username format and rename) stands. Blocking is out.

## Extra rules tests (continue the numbering after S1-20; S1-21 and S1-22 are withdrawn)
- S1-21 A night summary can be created by its owner; (deny) not by anyone else, including a friend.
- S1-22 A friend can read `history/{nightId}` and list a friend's history; (deny) a non-friend cannot;
  (deny) a person who only sent a request cannot; (deny) after unfriend the former friend cannot.
- S1-23 (existing) A friend cannot read `private/profile`, source nights or drinks, circle mirrors.
- S1-24 (deny) `history` rejects any key outside `startedAt, endedAt, peakLabel`, and any `peakLabel`
  not in the 7 values (so no BAC number, weight, sex or email can be added).
- S1-25..S1-30 invite tests as listed in Revision 1.
- S1-31 (deny) A summary cannot be updated after creation by anyone but the owner, and the owner's
  delete works. **[Q12]**

## Questions still open
- **Q11. When do friends see a night?** Recommended: only after it ends. Showing a live "currently
  drunk" level to friends is a bigger privacy step and would make `history` a live document. Your
  call. Also: nights that ended before this tier: backfill their summaries on first app open
  (recommended, so history is not empty), or start fresh?
- **Q12. Can the owner delete or hide one night from friends?** Recommended: yes, a delete, because
  it removes only the summary.
- **Q13. Section 5 and the new rows:** please paste the text above into CONTRACTS.md (or tell me to).
- **UI tests:** the two existing UI tests sign in anonymously, so sign-in becomes a step in them. I
  will update the test flow, not any expected value, and tell you each change.
