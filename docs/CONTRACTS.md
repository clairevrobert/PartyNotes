# PartyNotes: Contracts

Status: FINAL (confirmed by Claire, Nov 29, 2026). This file is binding for the core
tier. Do not change it without Claire's approval, and record any change in
docs/DECISIONS.md.

Three contracts: (1) the BAC engine API, (2) the Gemini response shape and replay
format, (3) the Firestore data model with who can read or write what. Sign-in is in
section 5.

---

## 0. Conventions

- Time: UTC. Firestore `Timestamp` in the database, Swift `Date` in code.
- Alcohol: grams. Volume: mL. ABV is stored as a percent number (`5.0` means 5%).
- BAC is stored and passed as percent points: `0.071` means 0.071%.
- Weight is entered and stored in pounds (`weightLbs`). BACKit converts to grams
  (1 lb = 453.592 g), so 180 lb = 81,647 g, matching the proposal's examples.
- **No weight limits.** The app is body inclusive: any positive number is accepted. The
  only rejected values are non-numbers, zero, and negatives, because the formula divides
  by weight.
- Sex values: `"male"` or `"female"` only (the formula has only these two).
- Fixed constants: ethanol 0.789 g/mL, elimination 0.015 BAC points per hour for
  everyone, standard drink 14 g, r = 0.68 male and 0.55 female.

---

## 1. BACKit API (Swift package, no UI, no Firebase, no network)

```swift
public enum Sex { case male, female }

public struct DrinkEvent {
    public let time: Date
    public let grams: Double        // grams of pure alcohol
}

public enum BACLabel: String, CaseIterable {
    case sober, buzzed, tipsy, drunk, veryDrunk, blackoutRisk, dangerous
}

public struct BACEstimate {
    public let bac: Double            // percent points, never below 0
    public let label: BACLabel
    public let hoursUntilZero: Double // 0 if bac is 0
}

public enum BACError: Error { case invalidWeight }   // weight <= 0 or not finite

public protocol Clock { var now: Date { get } }   // injected so tests control time

public enum BACKit {
    public static let standardDrinkGrams = 14.0

    /// mL x (abvPercent / 100) x 0.789
    public static func grams(sizeMl: Double, abvPercent: Double) -> Double

    /// Full estimate from a person and their drinks, as of `now`.
    public static func estimate(weightLbs: Double, sex: Sex,
                                drinks: [DrinkEvent], now: Date) throws -> BACEstimate

    /// Weight-independent decay of a stored value, used by viewers who cannot
    /// know the owner's weight. Never below 0.
    public static func decayed(bac: Double, from asOf: Date, to now: Date) -> Double

    public static func label(for bac: Double) -> BACLabel
}
```

Rules `estimate` must follow:

1. Sort drinks by time. Start at BAC 0 at the first drink.
2. Before adding each drink: `bac = max(0, bac - 0.015 * hoursSincePreviousEvent)`,
   then add `grams / (weightGrams * r) * 100`.
3. After the last drink, apply the same decay up to `now`.
4. `hoursUntilZero = bac / 0.015`.
5. No rounding inside the engine. Round only for display.
6. Drink times in the future are not allowed (see "Drink times" in section 3). As a
   backstop, `estimate` ignores any drink whose time is after `now`.
7. A weight that is zero, negative, or not finite throws `BACError.invalidWeight`.

Label thresholds use the lower bound of each band on the **unrounded** BAC. A BAC gets
the highest band whose lower bound it has reached. This closes the gaps in the proposal's
ranges (for example 0.0495 is Buzzed).

| Label | BAC at or above | Below |
| --- | --- | --- |
| sober | 0 | 0.02 |
| buzzed | 0.02 | 0.05 |
| tipsy | 0.05 | 0.08 |
| drunk | 0.08 | 0.15 |
| veryDrunk | 0.15 | 0.20 |
| blackoutRisk | 0.20 | 0.30 |
| dangerous | 0.30 | no limit |

Tests for this contract: checks A, D, and E in docs/BRIEF.md.

---

## 2. Drink analysis: request, response, replay

### Cloud Function: `analyzeDrink` (callable, requires sign-in)

Request: a resized JPEG (longest side 1024 px).

Response (JSON). All fields are always present; unknown values are `null`.

```json
{
  "status": "identified",
  "drinkType": "beer",
  "brand": "Bud Light",
  "productName": "Bud Light",
  "sizeMl": 355,
  "abvPercent": 4.2,
  "containerType": "can",
  "packCount": null,
  "confidence": "high",
  "sources": [
    { "field": "brand",      "kind": "visible_on_package", "url": null },
    { "field": "sizeMl",     "kind": "visible_on_package", "url": null },
    { "field": "abvPercent", "kind": "manufacturer", "url": "https://example.com/product" }
  ],
  "notes": "Free text, optional"
}
```

Allowed values:

- `status`: `"identified"` or `"unsure"`
- `drinkType`: `"beer"`, `"wine"`, `"spirit"`, `"cocktail"`, `"seltzer"`, `"ready_to_drink"`, `"other"`, `"unknown"`
- `containerType`: `"can"`, `"bottle"`, `"carton"`, `"pack"`, `"draft_or_glass"`, `"other"`, `"unknown"`
- `drinkType` `"ready_to_drink"`: a pre-mixed, packaged drink such as a hard tea, a malt
  beverage, or a canned or bottled cocktail. `"cocktail"` is for a mixed drink with no
  package (made at a bar or at home).
- `containerType` `"carton"`: a single carton or box container (for example a boxed drink
  or a juice-style carton). A `"pack"` is several containers together, such as a six-pack
  or a case.
- `sizeMl`: the size of ONE container as printed on the label (one can or one bottle,
  not the whole pack).
- `packCount`: for `containerType` `"pack"`, the model's estimate of how many containers
  are in the photo; otherwise `null`.
- `confidence`: `"high"`, `"medium"`, `"low"`
- `sources[].kind`: `"visible_on_package"`, `"manufacturer"`, `"retailer"`, `"other_web"`, `"estimate"`

### How the app turns the response into a logged drink

Every analyzed drink is logged. The drink's `flag` tells the user how much to trust it.

1. `status` is `"identified"` and `sizeMl` and `abvPercent` are non-null and plausible
   (`1 <= sizeMl <= 2000`, `0 <= abvPercent <= 95`): use them, `gramsBasis = "ai"`.
   - `confidence` is `"low"`: `flag = "low_confidence"`.
   - `confidence` is `"high"` or `"medium"`: `flag = "none"` (no badge).
2. Anything else (`"unsure"`, missing values, out of range, malformed JSON): log one
   standard drink (14 g), `gramsBasis = "standard_default"`, `flag = "unsure"`.
3. The UI shows a badge only when `flag` is `"low_confidence"` or `"unsure"`, both to the
   owner and to circle members. No badge for `"none"`. The owner can edit any drink at
   any time, with or without a badge.
4. If the owner edits name, size, or ABV: recompute grams, `gramsBasis = "user"`,
   `flag = "none"`.
5. Containers and servings (decided Nov 30, 2026). BAC depends only on grams, so the
   logged volume is the volume the user actually drank, which can differ from the label
   size. See "Containers and servings" below.
6. Network or function failure: do not log silently. Offer retry or manual entry. Manual
   entry means the user types name, size, and ABV, or picks one standard drink.

### Containers and servings (decided Nov 30, 2026)

The model reports what it sees (`containerType`, `sizeMl` of one container,
`packCount`). The app, not the model, decides whether to ask how much was drunk. The
rule is plain code with fixed constants, so it can be unit tested.

| Situation | What the app does |
| --- | --- |
| `containerType` is `"pack"` | Always ask how many were drunk, pre-filled with `packCount` when it is not null. The user must confirm. Never log the whole pack silently. |
| `drinkType` is `"spirit"` or `"wine"` and `sizeMl` is above `multiServeMinMl` (200) | Multi-serve bottle. Required step before logging: "how many shots or glasses?" with a custom amount (mL or oz) option. Volume drunk = count x serving size (shot 44.36 mL, wine glass 147.87 mL) or the custom amount. |
| Any other single container (beer, seltzer, ready to drink, a spirit or wine at or below 200 mL, any size of can or bottle) | Log the whole container by default. The user can lower the amount ("half", or a custom amount). A 40 oz beer is one container and about 3.3 standard drinks. |
| `status` is `"unsure"`, or `containerType` or `sizeMl` is `null` | Rule 2 above (one standard drink, 14 g). The user can edit. |

- Logged `sizeMl` is the volume drunk. Grams are `BACKit.grams(sizeMl, abvPercent)`. No
  new formula, no new Firestore field, no change to the rules.
- The app may show "about N standard drinks" (grams / 14) next to large amounts. This is
  display only. BACKit never counts drinks.
- A multi-serve bottle or pack is never logged before the user answers the question.
  Cancel means nothing is logged.
- `containerType` and `packCount` are not scored by check B. Check B still compares
  type, brand, size, and ABV to `labels.csv`.
- `multiServeMinMl = 200` is a constant in app code, not a rule in Firestore.

The Gemini API key exists only in Cloud Function secrets.

### Replay mode (for graders, demo, and check B)

The app picks an analyzer through a protocol: `LiveAnalyzer` (calls the function) or
`ReplayAnalyzer` (reads saved files). A launch flag chooses between them. Replay needs
no Gemini key for analysis.

- `testdata/images/photos/<photoId>.jpg`: the photo
- `testdata/images/replay/<photoId>.json`: saved response, same shape as above
- `testdata/images/labels.csv`: ground truth, columns
  `photoId,drinkType,brand,sizeMl,abvPercent,packaged,notes`
- `testdata/images/results/`: scored output of each eval run (command, date, result)

Check B compares `replay/*.json` to `labels.csv`. For packaged drinks the ABV must match
exactly (5 and 5.0 are equal). Report packaged and unlabeled drinks separately.

---

## 3. Firestore data model

The core tier is below. Stretch 1 (friends, usernames, invites, night summaries) is added in
"Stretch 1" at the end of this section (approved by Claire, Dec 1, 2026). Do not create feed or
post-photo collections until Stretch 2 begins.

### The idea

A person has **one active night at a time**. It begins when they tap **Start Night**, and
it is shown only in the circles they choose to share it with. Their own copy is the source of truth. Each circle gets a read-only-for-others
mirror of it, so a member's access depends only on membership in that circle. This is also
what makes "removed member loses access" simple and testable.

Why mirrors instead of one shared night: a night shown in several circles would need the
security rules to check membership in any of a list of circles, which Firestore rules
cannot do for queries. Mirroring keeps each rule a single path check.

### Collections

| Path | Fields | Notes |
| --- | --- | --- |
| `users/{uid}` | `username`, `displayName`, `createdAt` | Public profile. No private data, no email. |
| `users/{uid}/private/profile` | `weightLbs`, `sex`, `updatedAt` | Only the owner can read or write. |
| `users/{uid}/nights/{nightId}` | `startedAt`, `lastActivityAt`, `endedAt` (nullable), `endReason` (nullable), `checkedInAt` (nullable), `circleIds` (array), `snapshot` | **Source of truth.** Owner only. Also what the single-user fallback uses. |
| `users/{uid}/nights/{nightId}/drinks/{drinkId}` | `time`, `name`, `drinkType`, `sizeMl` (nullable), `abvPercent` (nullable), `gramsBasis`, `flag`, `photoPath` | Owner only. |
| `circles/{circleId}` | `creatorUid`, `createdAt`, `name` | `circleId` is the party code. `name` was added in Stretch 1b (see below); older circles have none and the app shows "Party <code>". |
| `circles/{circleId}/members/{uid}` | `displayName`, `joinedAt` | Existence means the user is a member. |
| `circles/{circleId}/removed/{uid}` | `removedAt` | Blocks rejoining. Only the creator writes it. |
| `circles/{circleId}/nights/{nightId}` | `ownerUid`, `startedAt`, `lastActivityAt`, `endedAt`, `endReason`, `checkedInAt`, `snapshot` | **Mirror.** Same `nightId` as the source. Written only by the owner. |
| `circles/{circleId}/nights/{nightId}/drinks/{drinkId}` | `time`, `name`, `drinkType`, `sizeMl`, `abvPercent`, `flag` | Mirror of the display fields. No `photoPath`. |

- `snapshot` = `{ bac: Double, asOf: Timestamp }`. The owner's device rewrites it whenever
  a drink is added, edited, or deleted, or when weight or sex changes. Viewers call
  `BACKit.decayed(bac, from: asOf, to: now)` and then `BACKit.label(for:)`, so labels fall
  on other people's screens without anyone knowing the owner's weight.
- `endReason`: `"button"` or `"inactivity"`.
- `gramsBasis`: `"ai"`, `"standard_default"`, or `"user"`.
- `flag`: `"none"`, `"low_confidence"`, or `"unsure"`.
- The party code is 8 characters each from `123456789ABCDEFGHJKLMNPQRSTUVWXYZ`, chosen at random.

### Storage

| Path | Who can read | Notes |
| --- | --- | --- |
| `drinkPhotos/{uid}/{nightId}/{drinkId}.jpg` | Owner only | Resized. Used only for AI analysis. Scheduled deletion is a stretch item. |

### Keeping mirrors in sync

The owner's device writes the source document and every mirror in one batched write
(a Firestore batch is atomic). If it fails, nothing changes and the app retries. Mirrors
can always be rebuilt from the source. Every action that changes a night or its drinks
(add, edit, or delete a drink, end the night, check in, edit weight or sex) uses this
path.

### Behavior rules

- **Drink times:** the app does not let a user set a drink time in the future. Security
  rules also reject a drink whose `time` is later than `request.time` plus 5 minutes (the
  allowance covers a phone clock that runs slightly fast).
- **Back-dating:** a user can log a drink after the fact. Its `time` must be no more than
  6 hours before now, which matches the 6-hour inactivity rule, and it can never be
  earlier than the night's `startedAt`. To log something from before the night started,
  the user first moves the night's start earlier (at most 6 hours before now). A drink
  cannot be added to a night that has ended. Security rules enforce both limits.
  Because every drink is on or after `startedAt`, a circle only ever shows drinks from the
  night that was started, including drinks logged before the user joined that circle.
- **Start Night:** the user taps Start Night. This creates the night with `startedAt` set to
  the tap time. The user may set the start up to 6 hours earlier ("I started earlier").
  `startedAt` can never be in the future, and the rules reject a start more than 6 hours
  before `request.time`. The sheet then lists the circles that are eligible to share with
  (see "Sharing guards"); the user picks which ones.
- **Logging a drink with no active night:** not allowed. The log buttons are disabled until the
  user taps **Start the Night** (changed Dec 1, 2026 by Claire; before this the app asked "Start
  tonight?"). To log something from before tonight started, use "I started earlier" on the Start
  Night sheet. After a night ends, logging stays disabled until a new night is started. The rules
  already reject a drink on an ended night or before `startedAt`, so they do not change.
- **One active night:** a user has at most one night with `endedAt == null`.
- **Create circle:** the creator's device generates a random party code and creates
  `circles/{code}` only if no document with that ID exists. On a collision it generates
  a new code and tries again.
- **Join:** a signed-in user creates their own `members/{uid}` document if the circle
  exists, `removed/{uid}` does not, and the circle is less than 3 days old. If the user
  has an active night, it is added to the circle (`circleIds` gets the code, a mirror is
  created). If not, they are a member with no night yet, and the circle is preselected the
  next time they tap Start Night.
- **Sharing a night with a circle** only ever happens on purpose, never automatically:
  (1) by joining or creating the circle while a night is active, which attaches it,
  (2) by choosing the circle on the Start Night sheet, or
  (3) by tapping "Share tonight" later for a circle that has not ended.
  A new night is never shared into an older circle on its own.
- **Sharing guards:** a night can be shared with a circle only if all of these hold:
  the circle has not ended, the circle is less than 3 days old, and the night's
  `startedAt` is no earlier than 12 hours before the circle's `createdAt`. The rules
  enforce the last two by comparing timestamps. A matching calendar date is deliberately
  not used, because one night out crosses midnight and phones use different time zones.
- **Remove:** the creator deletes `members/{uid}` and creates `removed/{uid}`. After that
  the person can no longer read the circle's nights or drinks. The removed person's own
  data is untouched, and their device stops writing mirrors to that circle.
- **Leave:** a member can delete their own `members/{uid}`.
- **End the night:** per person. The owner sets `endedAt` with `endReason = "button"` on
  the source and every mirror. It ends the night in all of the person's circles.
- **Inactivity:** a night is over when `now - lastActivityAt >= 6 hours`. Activity means a
  drink, photo, post, or check-in. Evaluated when the owner opens the app (writes
  `endedAt = lastActivityAt + 6h`, `endReason = "inactivity"`). Until that write happens,
  everyone else (and the circle-end calculation below) treats a night as ended once
  `now - lastActivityAt >= 6 hours`, so a night does not stay open just because the
  owner never reopened the app.
- **Check-in:** the owner sets `checkedInAt` on the source and every mirror.
- **Circle end:** a circle is ended when **either** (a) every member's most recent night
  in that circle is ended, meaning `endedAt` is set or 6 hours have passed since its
  `lastActivityAt`, **or** (b) 3 days have passed since `circles.createdAt`. Removed
  members are ignored. This is derived, not stored: clients compute it from the circle's
  mirrored nights and `createdAt`. In practice (a) ends most circles about 6 hours after
  the last person's last activity. The 3-day limit stays as a hard cap because it is the
  one part the security rules can enforce.
- **After a circle ends:** no new members can join and the party code stops working.
  Members can still read the circle's nights and drinks.
- **Rules enforcement limit:** security rules enforce only the 3-day cutoff for joining.
  They cannot count members, so the "everyone ended" rule is enforced by the app.
- **Editing weight or sex:** the owner's device recomputes the BAC from the saved drinks
  and rewrites the snapshot (source and mirrors). Past estimates change retroactively.

### Access rules (the spec for checks C and F)

| Data | Who can read | Who can write |
| --- | --- | --- |
| `users/{uid}` | Any signed-in user, **get only** (one document by uid; no list or query). Changed Dec 1, 2026 by Claire's one-time approval, for friend search. | Owner |
| `users/{uid}/private/profile` | Owner only | Owner only |
| `users/{uid}/nights/**` | Owner only | Owner only |
| `circles/{circleId}` | Members | Create: any signed-in user as `creatorUid`. No deletes. |
| `circles/{circleId}/members/{uid}` | Members | Create (before the 3-day cutoff, not removed) or delete: self. Delete: also the creator. |
| `circles/{circleId}/removed/{uid}` | Creator | Creator |
| `circles/{circleId}/nights/**` | Members | Only the owner of that night, only while a member, only if the circle is under 3 days old and the night's `startedAt` is no earlier than 12 hours before the circle's `createdAt`. |
| `drinkPhotos/...` | Owner | Owner |

A removed member loses read access to the circle's mirrors immediately, because their
`members` document no longer exists.

Emulator tests (in `firebase/`) must prove, at minimum:

1. Nobody except the owner can read `users/{uid}/private/profile`, including circle members.
2. Nobody except the owner can read `users/{uid}/nights/**` (the source documents).
3. A circle member can read another member's mirrored night and drinks.
4. A signed-in user who is not a member cannot read them.
5. A removed member can no longer read them and cannot rejoin.
6. Only the creator can remove a member.
7. Only the owner can write their own night, drinks, and snapshot, and only while a member.
8. Joining is denied once the circle is more than 3 days old.
9. A drink with a `time` more than 5 minutes in the future is rejected.
10. A user in two circles has their night visible in both, and removal from one circle
    does not affect the other.
11. A night cannot be shared into a circle that is more than 3 days old, or into a circle
    created more than 12 hours after the night started.
12. A drink with a `time` more than 6 hours in the past is rejected.
13. A night cannot start in the future or more than 6 hours in the past, and a drink
    cannot have a `time` earlier than its night's `startedAt`.

Unit tests (outside the rules tests) must cover the derived logic: all nights ended means
the circle is ended, one open night means active, removed members are ignored, 3 days
after creation means ended, and the mirror batch contains the source plus one mirror per
circle.

### Stretch 1: usernames, friends, invites, night summaries

Approved by Claire, Dec 1, 2026 (agent applied it at her request; source: docs/proposals/stretch1-friends.md).
Blocking is out of scope. Request spam cannot be rate-limited by rules (LIMITATIONS).

| Path | Fields | Notes |
| --- | --- | --- |
| `usernames/{username}` | `uid`, `createdAt` | Registry. The document ID is the lowercase username, so it is unique in the whole system. `createdAt` is the server time. |
| `users/{uid}/friendRequests/{fromUid}` | `fromUid`, `createdAt` | Incoming friend request to `uid`. |
| `friendships/{pairId}` | `uids` (the two uids), `createdAt` | `pairId` = the two uids sorted ascending and joined with `_`. One document per friendship. |
| `users/{uid}/invites/{circleId}` | `fromUid`, `createdAt`, `circleName` (optional) | Invite to a circle, sent by a circle member who is the recipient's friend. `circleName` added in Stretch 1b. |
| `users/{uid}/history/{nightId}` | `startedAt`, `endedAt`, `peakLabel` | **Friends-readable summary** of one finished night. Same `nightId` as the source. `peakLabel` is one of `sober, buzzed, tipsy, drunk, veryDrunk, blackoutRisk, dangerous`. No BAC number, drinks, grams, circles, weight, sex, or email. |

| Data | Who can read | Who can write |
| --- | --- | --- |
| `usernames/{name}` | Any signed-in user, **get only** (no list or query) | Create: the owner (`uid == me`), only if the ID is 3 to 20 characters from `a-z 0-9 _`, `createdAt == request.time`, and `users/{me}.username` is set to this name in the same batch. Delete: the owner of that name. No updates. |
| `users/{uid}` `username` field | (as the `users/{uid}` row) | If present it must match a registry document owned by the writer, in the same batch. |
| `users/{uid}/friendRequests/{from}` | The recipient and the sender | Create: only the sender (`from == me`, `uid != me`), and the two are not already friends. Delete: the recipient (decline) or the sender (cancel). No updates. |
| `friendships/{pairId}` | The two people. A query must be `uids array-contains me`. | Create: only by the person who received the request (`me` is in `uids`, `pairId` is correct, the request from the other person to me exists). Delete: either person. No updates. |
| `users/{uid}/invites/{circleId}` | The recipient and the sender | Create: a current member of that circle, the circle under 3 days old, and a friendship with `uid`. Delete: the recipient or the sender. No updates. |
| `users/{uid}/history/{nightId}` | The owner, and anyone in a friendship with `uid` | Owner only, only if the source night has `endedAt` set (checked after the batch). Keys limited to `startedAt, endedAt, peakLabel`. |

Behavior:
- **Username:** required. Lowercase `a-z 0-9 _`, 3 to 20 characters. Renaming is allowed: one batch
  deletes the old registry document and creates the new one, so the old name is freed at once.
- **Friend search:** the user types an exact username. The app reads `usernames/{name}`, then
  `users/{uid}`. No search-as-you-type and no list.
- **Request, accept:** a request creates `users/{them}/friendRequests/{me}`. Accepting is one batch:
  create `friendships/{pairId}` and delete the request. If both people have sent a request, it counts
  as an accept. Unfriend: either person deletes the friendship; it takes effect for both at once.
- **A friendship adds no read access** to the private profile, source nights, drinks, drink photos,
  circle mirrors, or circles. A friend reads only the public `username` and `displayName` (which any
  signed-in user can get by uid) and the friend's `history` documents.
- **Night summary:** when a night ends (button or inactivity), the owner's device writes
  `history/{nightId}` in the same batch as the end-of-night write. `peakLabel` is the highest level the
  night reached, computed with BACKit at each drink time (a peak can only occur when a drink is added).
  Nothing is published while the night is running. Nights that ended before this tier are written on
  the first app open. The owner can delete a summary, which hides that night from friends. If weight or
  sex changes, summaries are rewritten with the same retroactive recompute as snapshots.
- **Profile page:** your own page lists your finished nights from your own data (date, level, drinks
  and grams, circles the night was shared with). A friend's page shows only that friend's `history`
  documents (date, start and end time, highest level). A circle is listed only if a night was shared
  with it, and circles have no name, only the party code (until Stretch 1b, which adds names).
- **Invites:** any circle member can invite a friend while the circle is under 3 days old. The friend
  taps Join, which uses the existing join rule, so a removed person still cannot rejoin.
- Rules cannot check that `peakLabel` is true, or that the friend list is complete.

Stretch 1 emulator tests (S1-n). Each allow has its nearest deny:
1. A user can claim a username together with `users/{uid}.username` in one batch.
2. A second user cannot claim a name that exists.
3. A registry document with someone else's `uid` is rejected.
4. A registry document without the matching `users/{uid}.username`, and a `username` without a registry document, are rejected.
5. A name with uppercase, under 3 or over 20 characters, or other characters is rejected.
6. Exact `get` of `usernames/{name}` works for a signed-in user; a list or query, and a signed-out get, fail.
7. The owner can delete a registry document; another user cannot; nobody can update one.
8. Renaming in one batch works and frees the old name; taking someone else's name in that batch fails.
9. A registry `createdAt` other than the server time is rejected.
10. `get users/{uid}` works for a signed-in user; listing or querying `users` fails.
11. A user can send a request; both people can read it; a third person cannot.
12. A forged `fromUid`, a request to yourself, and a request in another person's name are rejected.
13. The recipient can accept (friendship created, request deleted in one batch).
14. The sender cannot create the friendship; a third person cannot; a wrong `pairId` or `uids` is rejected; a friendship with no request is rejected.
15. Both friends can read the friendship and query `uids array-contains me`; a third person cannot read it, and a query for someone else's friendships fails.
16. Either friend can unfriend; a third person cannot; nobody can update a friendship.
17. Decline (recipient delete) and cancel (sender delete) work; a third person cannot delete.
18. A request to someone who is already a friend is rejected.
19. Crossing requests end as one friendship.
20. The owner can create a night summary for an ended night; nobody else can, including a friend; a summary for a night still running is rejected.
21. A friend can read and list a friend's summaries; a non-friend, a person who only sent a request, and a former friend cannot.
22. A friend cannot read the private profile, source nights and drinks, circle mirrors, or circles (the friendship grants nothing else).
23. A summary with any key other than `startedAt, endedAt, peakLabel`, or a `peakLabel` outside the 7 values, is rejected.
24. Only the owner can update or delete a summary.
25. A circle member can invite a friend; a non-friend cannot be invited; a non-member cannot invite; a third person cannot read the invite; no invite once the circle is 3 days old; the recipient and the sender can delete it.
26. An invited person who was removed from the circle still cannot join.

### Stretch 1b: circle names, trophies

Approved by Claire, Dec 1, 2026 (source: docs/proposals/trophies-ui.md, her answers in docs/DECISIONS.md).
The agent wrote this text at her request. Items marked "agent's reading" were stated to Claire and not
objected to; she can change them.

| Path | Fields | Notes |
| --- | --- | --- |
| `circles/{circleId}` | `name` (new) | 1 to 40 characters, set once at creation by the creator. The app fills the default `"<creator display name>'s Party Circle"` when the field is left blank, so the stored value is never blank. No renaming. |
| `users/{uid}/invites/{circleId}` | `circleName` (new, optional) | If present it must equal the circle's `name`, so it cannot be forged. Omitted for a circle with no name. |
| `users/{uid}/trophies/{awardId}` | `trophyId`, `nightId`, `earnedAt` | One document per trophy per night. `awardId` = `<nightId>_<trophyId>`. `earnedAt` is the server time. No BAC number, grams, drinks, circle code, weight, sex or email. |

| Data | Who can read | Who can write |
| --- | --- | --- |
| `circles/{circleId}` `name` | Members (the circle row) | Create only, by the creator. Keys exactly `creatorUid, createdAt, name`; `name` a string of 1 to 40 characters. Circles created before this tier keep working (they have no `name`). No updates. |
| `users/{uid}/invites/{circleId}` | As before | As before, keys limited to `fromUid, createdAt, circleName`; a present `circleName` must equal the circle's `name`. |
| `users/{uid}/trophies/{awardId}` | The owner, and anyone in a friendship with `uid` (get and list). | Create: the owner only; keys exactly `trophyId, nightId, earnedAt`; `trophyId` one of the 9 ids below; `awardId == nightId + '_' + trophyId`; `earnedAt == request.time`; the source night `users/{me}/nights/{nightId}` has `endedAt` set (checked after the batch). Delete: the owner (hides it from friends). No updates, so a repeat award cannot change or double count. |

Trophy ids: `untouched_liver`, `hydro_homie`, `buzzing_for_joy`, `goldilocks_zone`,
`heavyweight_champion`, `speedrunner`, `early_checkout`, `cinderella_award`, `last_call_legend`.
A profile shows each earned trophy with its count (the number of documents with that `trophyId`),
written "Name x3". A friend's profile shows the same.

Trophy definitions (Claire, Dec 1, 2026). "Highest level" is `peakLabel`, computed with BACKit at each
drink time (the same method as night summaries). Alcoholic drink = grams above 0; an "unsure" drink counts
as one standard drink (existing rule). Water = `abvPercent == 0`.

Personal trophies (the owner's device, from their own night, written at the end of the night):

| Trophy | Awarded when |
| --- | --- |
| `untouched_liver` | The night has no alcoholic drink. No minimum number of logged drinks. |
| `buzzing_for_joy` | Highest level is exactly `buzzed`. |
| `goldilocks_zone` | Highest level is exactly `drunk`, nothing higher. |
| `cinderella_award` | The night was ended with the button (`endReason == button`), and `endedAt` is before the first local midnight after `startedAt`, using the device's time zone at that moment. Agent's reading: a night whose `startedAt` is before 6:00 AM local never qualifies, and an inactivity end does not count. |

Circle trophies (each member's device, when the circle has ended). Members considered: those with a night
in that circle that the device can read (a member's most recent night in the circle; removed or departed
members are ignored). A circle trophy is awarded only if at least 2 members have a night. Ties: every tied
member wins (values within 1 second, or within 0.001 g or 1 mL, are tied).

| Trophy | Awarded to |
| --- | --- |
| `hydro_homie` | Most total mL of water in the night; must be above 0. |
| `heavyweight_champion` | Most total grams of alcohol (from `sizeMl` and `abvPercent`); must be above 0. |
| `speedrunner` | Smallest gap between two consecutive alcoholic drinks in the night, among members with at least 2 alcoholic drinks. Needs at least 2 such members. A gap of 0 is valid. |
| `early_checkout` | Earliest button-ending `endedAt`. A member whose night ended by inactivity cannot win. |
| `last_call_legend` | Latest end time, where end time is `endedAt` for a button ending and `lastActivityAt` for an inactivity ending. |

Behavior:
- **When:** personal trophies are written in the same batch as the end-of-night write (button, or the
  inactivity end evaluated on app open) and the night summary. Circle trophies are evaluated by each
  member's device on app open and refresh, once the circle has ended (derived, section 3 "Circle end"),
  for each such circle where the device has not yet awarded for its own night. The device writes only its
  own trophies. All devices read the same mirrors and use the same rules, so they agree on the winners.
- **Repeats:** the device reads its own trophy ids first and writes only missing ones, so a repeat
  evaluation writes nothing.
- A night shared with two circles can win the same circle trophy in both; it counts once (same `awardId`).
- Nights that ended before Stretch 1b get no trophies.
- Rules cannot check that a trophy is true (same limit as `peakLabel`), and a member who never reopens the
  app after the circle ends does not receive circle trophies. Both go in docs/LIMITATIONS.md.

Stretch 1b emulator tests (T-n). Each allow has its nearest deny:
1. A circle can be created with a `name` of 1 to 40 characters (1 and 40 allowed).
2. A circle with no name, an empty name, a name over 40 characters, a non-string name, or an extra key is rejected.
3. A member can read the circle's `name`; a non-member cannot.
4. Nobody can update a circle's `name`, including the creator.
5. The owner can create a trophy for a night that has ended, alone or in the end-of-night batch.
6. A trophy for a night still running, for a night that does not exist, or written by anyone else (a friend
   included) is rejected.
7. A trophy with an unknown `trophyId`, an extra key (for example a BAC number), a missing key, or a wrong
   `awardId` is rejected.
8. An `earnedAt` other than the server time is rejected.
9. A second create of the same `awardId` is rejected (no update path), and nobody can update one.
10. The owner can read and list their trophies; a friend can get one and list them; a non-friend, a person
    who only sent a request, and a former friend cannot.
11. A friend still cannot read the private profile, source nights, drinks, circle mirrors or circles.
12. The owner can delete a trophy; a friend and a third person cannot.
13. An invite with `circleName` equal to the circle's name works; a different name, a name on a circle with no
    name, or an extra key is rejected; an invite without `circleName` still works.

---

## 4. Known privacy limit (decided: option a)

Circle members see each person's drinks (size and ABV) and a numeric BAC snapshot.
Someone could compute grams from the drink and solve for `weight x r`. Weight and sex
stay unreadable, but an approximate value is derivable.

**Decision (Claire): accept it.** Weight and sex are described as "never directly
readable by anyone else." Do not claim they are impossible to infer. Say this in
README.md and docs/LIMITATIONS.md, and record the decision in docs/DECISIONS.md.

Also: never copy a user's email address into any readable document. Google sign-in
provides one, but only `displayName` is stored in `users/{uid}`.

---

## 5. Sign-in

Email and password through Firebase Authentication (changed Dec 1, 2026 by Claire; before this it
said Google sign-in, and the app used anonymous sign-in). The sign-up screen asks for email,
password, display name and username. It creates the account, then claims the username in one batch
(see `usernames` in section 3). If the username is taken, the account exists and the app keeps the
user on a "pick another username" screen until a claim succeeds; the rest of the app is blocked until
then. Sign-in uses the same screen. Sign out is in Settings. No password reset and no email
verification in this tier. Anonymous sign-in is removed. The email address stays in Firebase Auth only
and is never copied into any Firestore document. `displayName` is entered at sign-up and can be edited.
Tests and the replay demo use fake accounts on the Firebase Auth Emulator, so graders do not need real
accounts. A seed script (in `firebase/`) creates Alice, Bob, and a third non-friend member, with
passwords, for the demo and the rules tests.

---

## 6. Not covered yet (stretch tiers)

Stretch 1 is covered in section 3. Not covered yet: the feed, post photos, friends-only visibility of
feed and profile photos, scheduled photo deletion, and rideshare links. Add their contracts here
before starting each one.
