# Stretch 1b mutation check (every new rule loosened in a scratch copy)

Command: for each row, `PN_FIRESTORE_RULES=<scratch copy with one rule loosened> ./scripts/run_rules_tests.sh`
(isolated emulator ports 9599, 8580, 9699). Date: 2026-12-01. The real rules pass 84 of 84.
"Caught" = at least one test fails with the loosened rule.

| # | Loosened rule | Result | Failing test |
| --- | --- | --- | --- |
| M1 | circle create: key allowlist removed | caught | T-2 |
| M2 | circle create: `name` required (hasAll) removed | survived: equivalent mutant | reading a missing `name` already errors, so the create is still denied |
| M3 | circle name max 40 raised to 400 | caught | T-2 |
| M4 | circle name min 1 lowered to 0 | caught | T-2 |
| M5 | circle name `is string` removed | survived at first (test gap: a list or map has a `size()`); T-2 gained a list and a map case; re-run: caught | T-2 |
| M6 | trophy: key allowlist (hasOnly) removed | caught | T-7 |
| M7 | trophy: required keys (hasAll) removed | survived: equivalent mutant | a missing key errors in the later checks, so the create is still denied |
| M8 | trophy: trophyId allowlist removed | caught | T-7 |
| M9 | trophy: id == nightId_trophyId removed | caught | T-7 |
| M10 | trophy: earnedAt == request.time removed | caught | T-8 |
| M11 | trophy: source night must have ended removed | caught | T-6 |
| M12 | trophy read: any signed-in user (friend check removed) | caught | T-10 |
| M13 | trophy create: owner check removed | caught | T-6 |
| M14 | trophy delete: anyone signed in | caught | T-12 |
| M15 | trophy: owner may update | caught | T-9 |
| M16 | invite: key allowlist removed | caught | T-13 |
| M17 | invite: circleName must equal the circle's name removed | caught | T-13 |
| M18 | invite: circleName `is string` removed | survived: equivalent mutant | equality with the circle's string name already implies a string |

Totals: 18 mutants; 15 caught (M5 after the added cases); 3 equivalent survivors (M2, M7, M18), kept in the rules as explicit checks.
