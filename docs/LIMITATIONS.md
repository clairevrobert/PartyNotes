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
- A removed member keeps nothing readable from the circle. They may still delete their own
  old mirror night and drinks, so they can clean up after themselves.

## What the security rules cannot enforce (the app does)

- One active night per user, and member counts or the "everyone has ended" circle end.
- The contents of `circleIds` on the source night. A wrong value exposes nothing, because
  access is decided on the mirror side by circle membership.
- That a mirror matches its source. An owner could write a mirror that differs from their
  source night; only the owner's own circles are affected.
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

- Friends, feed, post photos, and rideshare are out of scope for the core tier, so check F's
  "a non-friend cannot read the feed" has no rules test yet (see docs/SCOPE_LOG.md).
- Storage rules make drink photos owner-only but do not check file size or content type.
