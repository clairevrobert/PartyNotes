# Known limitations

## Privacy

- **Weight and sex are "never directly readable by anyone else."** They live only in
  `users/{uid}/private/profile` (owner only, enforced by the rules and tested). We do **not**
  claim they cannot be inferred: circle members see each person's drinks (size and ABV) and a
  numeric BAC snapshot, so grams and BAC are both known and an approximate weight-times-r
  value is derivable. Claire accepted this (CONTRACTS section 4).
- The app screens show only a level label and time to zero, but `snapshot.bac` is still
  stored in the mirror and readable by members of that circle. Hiding the number is a UI
  choice, not a rules guarantee.
- Email addresses are never copied into `users/{uid}` (the rules allow only `username`,
  `displayName`, and `createdAt` there).
- **What other signed-in people can read (Stretch 1, everything new).** Weight and sex stay
  "never directly readable by anyone else"; the list below is the whole of what is new:
  - `users/{uid}`: `username`, `displayName`, `createdAt`, by exact `get` (no list or query),
    for any signed-in user who knows the uid or the username.
  - `usernames/{name}`: the owner's uid, by exact `get` for any signed-in user. A lookup tells
    anyone signed in that a username exists.
  - Your friends list (`friendships`): you and that friend only.
  - A friend request: the sender and the recipient only. An invite: the recipient and the sender.
    An invite carries the party code, so the friend learns the code (like sharing it).
  - `users/{uid}/history/{nightId}`: you, and each of your friends: start time, end time, and
    the highest level label of each finished night. Nothing else: no BAC number, drinks, grams,
    circles, weight, sex or email. The label does narrow things down: a friend who knows the
    typical size of your drinks and sees how high you got could still make a rough guess at
    your weight. That is covered by the same accepted inference limit as above.
  - Unfriending removes a friend's access to all your summaries at once.
- **Stretch 1b (circle names and trophies), everything new that others can read:**
  - A circle's `name`: its members only (like the rest of the circle). An invite also carries the
    circle name (the recipient and sender read it), so a friend sees the name before joining.
  - `users/{uid}/trophies/{nightId_trophyId}`: you, and each of your friends: which trophy, which night
    (its id) and when it was awarded. Nothing else: no BAC number, grams, drinks, circle code, weight, sex or
    email. A trophy still says something: "The Untouched Liver" says you did not drink that night, and
    "The Heavyweight Champion" says you drank the most in a circle. You can delete a trophy to hide it.
    Unfriending removes a friend's access to all of them. The same accepted inference limit applies.
- Email and password only: there is no password reset and no email verification, so a lost
  password is a lost account, and anyone can sign up with someone else's email address (that
  address is not shown to anyone). Old anonymous accounts are not supported any more.
- A removed member keeps nothing readable from the circle. They may still delete their own
  old mirror night and drinks, so they can clean up after themselves.

## What the security rules cannot enforce (the app does)

- One active night per user, and member counts or the "everyone has ended" circle end.
- The contents of `circleIds` on the source night. A wrong value exposes nothing, because
  access is decided on the mirror side by circle membership.
- That a mirror matches its source. An owner could write a mirror that differs from their
  source night; only the owner's own circles are affected.
- Friends: that `peakLabel` is true (rules check only the key names, that it is one of the 7
  labels, and that the source night has ended), that a friend list is complete, and how many
  friend requests or invites someone sends (no rate limit; blocking is out of scope).
- Trophies: rules check the keys, the nine trophy ids, the id (`nightId_trophyId`), the server time and
  that the night has ended. They cannot check that a trophy is true. Anyone with a modified app could award
  themselves any trophy for any ended night of their own, the same limit as `peakLabel`.
- Circle trophies (Hydro Homie, Heavyweight, Speedrunner, Early Checkout, Last Call Legend) are awarded by each
  member's own phone once the circle has ended, from the mirrors that phone can read. A member who never
  reopens the app after the circle ends does not get them. Mirrors a person could not write (after the
  3-day cap) or members who left are not counted. A circle that ends only by the 3-day cap while someone's
  night is still open cannot award that person (the rules need an ended night); the app retries each refresh.
- Trophies for a night that ended before Stretch 1b are not awarded, and Cinderella uses the phone's time
  zone at the moment the night is evaluated.
- Friends: friend requests, friendships and invites have no key allowlist, so a person could
  put extra text fields in a document they create. Only the two people involved can read them.
- Usernames: a renamed or deleted username is free at once, so someone else can take it.
- Account deletion is not offered; rules cannot delete a user's registry name, friendships
  and summaries together.
- Summaries: the app writes one when a night ends (in the same batch), and once, per account
  on a device, for nights that ended before this tier. If you hide a night from friends it is
  not written back, except that checking in after the night ended rewrites the latest night's
  summary. Weight edits are not offered in the app yet, so summaries are not recomputed.
- Mirror night ids are the source night id, so someone could create a mirror at a night id
  before its owner does (ids are random in the app; guessing one is not realistic).

## Time rules

- After a circle is 3 days old the owner can no longer update, end, check in on, or add
  drinks to a mirror in it (the contract table says so). Viewers already treat a night as
  ended after 6 hours without activity, so the display is correct; the mirror just keeps its
  last written state. Deletes stay allowed.
- Rules reject a night `startedAt` in the future with no allowance (CONTRACTS wording). A
  phone clock that runs fast could be rejected on Start Night; drinks have a 5 minute
  allowance.
- The 6 hour back-dating limit applies to the source drink when it is logged, not to mirror
  copies, because joining or sharing mid-night copies older drinks. Edits that leave a time
  alone are always allowed; the rules treat times within 1 second as unchanged, because a
  round trip through a Swift `Date` can change the last microsecond.
- Rules tests use the real clock (request time cannot be pinned in the emulator), so time
  limits are tested 2 seconds inside and 1 second beyond each boundary, not at the exact
  second.

## Scope

- Friends, usernames, invites and night summaries are Stretch 1 and are built. The feed and
  post photos (Stretch 2 and 3) and rideshare are not, so check F's "a non-friend cannot read
  the feed" still has no rules test; the friend check it will use is tested through the
  night summaries (see docs/SCOPE_LOG.md).
- Check B (image identification) is waived for Stretch 1 by Claire: no replay files exist yet.
- Storage rules make drink photos owner-only but do not check file size or content type.
