# Expected values for Phase 4 (one circle) tests, including check C

Worked by hand on Dec 1, 2026 from CONTRACTS.md sections 3 and 4 and BACKit's
label table. Approved by Claire on Dec 1, 2026 (water shown but not counted; unsure
drinks count as one standard drink). These values do not
come from the code under test. Tests must read their numbers from this file. Never change
a value to make a test pass.

Tolerances: grams within 0.05 g, BAC within 0.000001 (exact multiples of 0.015).

## C1. Group totals (grams of alcohol and drink count)

Alcohol grams = size mL x ABV/100 x 0.789.

| Who | Drink | Arithmetic | Grams |
| --- | --- | --- | --- |
| Alice | beer 354.88 mL, 5% | 354.88 x 0.05 = 17.744 mL; x 0.789 = 14.000 | 14.0 |
| Alice | beer 354.88 mL, 5% (second) | same | 14.0 |
| Bob | shot 44.36 mL, 40% | 44.36 x 0.40 = 17.744 mL; x 0.789 = 14.000 | 14.0 |
| Bob | water 500 mL, 0% | 0 | 0.0 |
| Carol | member with no night | no drinks | 0.0 |

**Group total: 42.0 g and 3 drinks.** Decision (Claire, Dec 1): the water
entry is shown in the member's list but is not counted as a drink (count = drinks with
grams above 0). Alice's own total is 28.0 g and 2 drinks. Bob's is 14.0 g and 1 drink.

## C2. Viewer level label (snapshot decayed by the viewer)

Snapshot `bac = 0.100` at `asOf = t0`. Decay is 0.015 per hour. Label rule: lower bound
of each band (0.02 Buzzed, 0.05 Tipsy, 0.08 Drunk), on the unrounded value.

| Viewer time | Arithmetic | Decayed BAC | Label | Hours until zero |
| --- | --- | --- | --- | --- |
| t0 | 0.100 | 0.100 | Drunk | 6.667 |
| t0 + 1 h | 0.100 - 0.015 | 0.085 | Drunk | 5.667 |
| t0 + 2 h | 0.100 - 0.030 | 0.070 | Tipsy | 4.667 |
| t0 + 4 h | 0.100 - 0.060 | 0.040 | Buzzed | 2.667 |
| t0 + 7 h | 0.100 - 0.105 below 0, floored | 0.000 | Sober | 0 |

Hours until zero within 0.001 h.

## C3. Circle ended (derived, CONTRACTS section 3 "Circle end")

Circle created at c0. All times are "now" unless noted.

| Case | Setup | Ended? |
| --- | --- | --- |
| C3a | Members Alice, Bob. Both nights have `endedAt` set. now = c0 + 2 h | yes |
| C3b | Alice ended; Bob's night open with `lastActivityAt` = now - 5 h 59 min | no |
| C3c | Same as C3b but `lastActivityAt` = now - 6 h exactly | yes |
| C3d | Alice and Bob both ended, plus removed member Dan whose night is open | yes (removed ignored) |
| C3e | One open night, now = c0 + 3 days exactly | yes (3-day cap) |
| C3f | One open night, now = c0 + 3 days - 1 s | no |
| C3g | Members with no night at all, now = c0 + 1 h (Claire's answer: active until the cap) | no |
| C3h | Members with no night at all, now = c0 + 3 days | yes |

## C4. Joining and sharing windows

| Case | Setup | Result |
| --- | --- | --- |
| C4a | circle age 3 days - 1 s | join allowed |
| C4b | circle age 3 days exactly | join denied |
| C4c | user is in `removed` | join denied |
| C4d | night `startedAt` = circle `createdAt` - 12 h exactly | share allowed |
| C4e | night `startedAt` = circle `createdAt` - 12 h - 1 s | share denied |
| C4f | circle ended (C3 rules) | join and share denied |

## C5. Mirror contents

A mirror night holds exactly: `ownerUid`, `startedAt`, `lastActivityAt`, `endedAt`,
`endReason`, `checkedInAt`, `snapshot`. A mirror drink holds exactly: `time`, `name`,
`drinkType`, `sizeMl`, `abvPercent`, `flag`. Nothing else: no `photoPath`, no
`gramsBasis`, no grams, no weight, no sex. A drink add with 2 circles writes 1 source
drink + 1 source night + 2 mirror drinks + 2 mirror nights = 6 writes.

## C6. Party code

8 characters, each from `123456789ABCDEFGHJKLMNPQRSTUVWXYZ` (33 characters; no 0, O, I). Claire changed this on Dec 1, 2026: L and 1 are allowed (CONTRACTS section 3 originally excluded 0/O, 1/I/L). Typed codes are trimmed and uppercased before joining.
