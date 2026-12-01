# Stretch 1 mutation check (2026-12-01)

Each row loosens ONE new rule in a scratch copy (PN_FIRESTORE_RULES) and runs ./scripts/run_rules_tests.sh. Expected = the test that should fail. firebase/firestore.rules was not changed.

| # | Loosened rule | Expected test | Result | Failing tests |
|---|---|---|---|---|
| 1 | users: get -> read (allows list) | S1-10 | CAUGHT | [S1-10] (total fail 1) |
| 2 | usernames: get -> read (allows list) | S1-6 | CAUGHT | [S1-6] (total fail 1) |
| 3 | users: username needs no registry doc | S1-4 | CAUGHT | [S1-4] (total fail 1) |
| 4 | registry: uid need not be mine | S1-3 | CAUGHT | [S1-3] (total fail 1) |
| 5 | registry: createdAt need not be server time | S1-9 | CAUGHT | [S1-9] (total fail 1) |
| 6 | registry: no matching users.username | S1-4 | CAUGHT | [S1-4] (total fail 1) |
| 7 | registry: any name format | S1-5 | CAUGHT | [S1-5] (total fail 1) |
| 8 | registry: anyone can delete | S1-7 | CAUGHT | [S1-7] (total fail 1) |
| 9 | registry: owner can update | S1-7 | CAUGHT | [S1-7] (total fail 1) |
| 10 | request: sender need not be me | S1-12 | CAUGHT (after adding a forged-id case to S1-12; first run: NOT CAUGHT) | [S1-12] (total fail 1) |
| 11 | request: can send to self | S1-12 | CAUGHT | [S1-12] (total fail 1) |
| 12 | request: fromUid need not match | S1-12 | CAUGHT | [S1-12] (total fail 1) |
| 13 | request: friends can send again | S1-18 | CAUGHT | [S1-18] (total fail 1) |
| 14 | request: readable by any signed-in user | S1-11 | CAUGHT | [S1-11] (total fail 1) |
| 15 | request: anyone can delete | S1-17 | CAUGHT | [S1-17] (total fail 1) |
| 16 | request: can be updated | S1-17 | CAUGHT | [S1-17] (total fail 1) |
| 17 | friendship: no request needed | S1-14 | CAUGHT | [S1-14] (total fail 1) |
| 18 | friendship: pairId not checked | S1-14 | CAUGHT | [S1-14] (total fail 1) |
| 19 | friendship: creator need not be in uids | S1-14 | CAUGHT | [S1-14] (total fail 1) |
| 20 | friendship: uids size not checked | S1-14 | CAUGHT | [S1-14] (total fail 1) |
| 21 | friendship: get open to signed-in | S1-15 | CAUGHT | [S1-15] (total fail 1) |
| 22 | friendship: list open to signed-in | S1-15 | CAUGHT | [S1-15] (total fail 1) |
| 23 | friendship: anyone can delete | S1-16 | CAUGHT | [S1-16] (total fail 1) |
| 24 | friendship: can be updated | S1-16 | CAUGHT | [S1-16], [S1-19] (total fail 2) |
| 25 | history: readable by any signed-in user | S1-21 | CAUGHT | [S1-21] (total fail 2) |
| 26 | history: friends cannot read | S1-21 | CAUGHT | [S1-21] (total fail 2) |
| 27 | history: anyone can write | S1-20 | CAUGHT | [S1-20], [S1-24] (total fail 2) |
| 28 | history: night need not be ended | S1-20 | CAUGHT | [S1-20] (total fail 1) |
| 29 | history: any keys | S1-23 | CAUGHT | [S1-23] (total fail 1) |
| 30 | history: any label | S1-23 | CAUGHT | [S1-23] (total fail 1) |
| 31 | history: anyone can delete | S1-24 | CAUGHT | [S1-24] (total fail 1) |
| 32 | invite: no friendship needed | S1-25 | CAUGHT | [S1-25] (total fail 1) |
| 33 | invite: sender need not be member | S1-25 | CAUGHT | [S1-25] (total fail 1) |
| 34 | invite: circle age not checked | S1-25 | CAUGHT | [S1-25] (total fail 1) |
| 35 | invite: fromUid need not match | S1-25 | CAUGHT | [S1-25] (total fail 1) |
| 36 | invite: readable by any signed-in user | S1-25 | CAUGHT | [S1-25] (total fail 1) |
| 37 | invite: anyone can delete | S1-25 | CAUGHT | [S1-25] (total fail 1) |

Caught: 37 of 37 (row 10 after the test was strengthened; the first run caught 36).
