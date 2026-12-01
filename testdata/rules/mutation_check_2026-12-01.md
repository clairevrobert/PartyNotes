# Phase 5 mutation check: can the tests fail? (2026-12-01T09:45Z)
Each row: one rule loosened in a scratch copy (firebase/firestore.rules itself untouched), scripts/run_rules_tests.sh run against it, expected a matching test to fail.

| Loosened rule | Result | Failing test(s) |
| --- | --- | --- |
| mirror update no longer requires existing owner | CAUGHT | 1 failing: a different member cannot create, overwrite, edit or de |
| join allowed up to 4 days | CAUGHT | 1 failing: [C8] joining is denied once the circle is more than 3 d |
| source night: no 6h start bound | CAUGHT | 2 failing: [C13] a night cannot start in the future or more than 6, [C13] changing startedAt follows the same limits; an un |
| source drink: ended-night check removed | CAUGHT | 1 failing: a drink cannot be added to a night that has ended (CONT |
| removed/{uid} readable by any signed-in user | CAUGHT | 1 failing: removed/{uid}: only the creator reads it |
| private profile readable by any signed-in user | CAUGHT | 1 failing: [C1] only the owner can read or write users/{uid}/priva |
| mirror drink allowlist removed | CAUGHT | 1 failing: mirror allowlists (Claire 2f): weight, sex, photoPath,  |
| users allowlist removed | CAUGHT | 1 failing: users/{uid} allowlist (Claire 2f): weight, sex, email a |
| source drink: 5 min future bound removed | CAUGHT | 2 failing: [C9] a drink with time more than 5 minutes in the futur, editing or deleting an old drink is allowed if its time |
| mirror read open to any signed-in user | CAUGHT | 3 failing: [C5] a removed member loses read access and cannot rejo, [C4] a signed-in user who is not a member cannot read t, [C10] a user in two circles is visible in both; removal |
| mirror night: 12h-before-circle check removed | CAUGHT | 1 failing: [C11] cannot be shared into a circle created more than  |
| mirror writes ignore membership | CAUGHT | 3 failing: [C10] a user in two circles is visible in both; removal, a non-member cannot create a mirror night, even as them, a removed or departed member cannot create or update mi |
| members delete: any member may delete anyone | CAUGHT | 1 failing: [C6] only the creator can remove a member (delete membe |
| circle create: createdAt not pinned to server time | CAUGHT | 1 failing: circles/{id}: only members read; any signed-in user may |
| sameTime tolerance made exact (== instead of within 1 s) | CAUGHT | AGENT ADDITION test (1 failing) |

All 15 mutations were caught. Ran once each; scratch copies were deleted.
