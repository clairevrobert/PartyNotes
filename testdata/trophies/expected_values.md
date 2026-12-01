# Trophy expected values (TrophyKit)

Source: docs/CONTRACTS.md section 3 "Stretch 1b: circle names, trophies" and Claire's answers in
docs/DECISIONS.md (2026-12-01). Worked by hand by the agent; none comes from the code under test.
Claire should re-verify. Rows marked (agent's reading) are interpretations Claire has not confirmed.

## Time base
Device zone for the Cinderella cases: GMT-6 (fixed offset, no DST). Local midnight Jan 15 2027 = Unix 1799992800.
So L(h) = 1799992800 + h*3600 is "h hours after local midnight Jan 15".
20:00 = L(20) = 1800064800. Local midnight Jan 16 = L(24) = 1800079200.

## Personal trophies (input: peak label, alcoholic drink count, endReason, startedAt, endedAt)
| Id | Case | Expected |
| --- | --- | --- |
| P1 | 0 alcoholic drinks, peak sober | untouched_liver |
| P2 | 3 alcoholic drinks, peak sober (impossible in practice, rule is on count) | no untouched_liver |
| P3 | peak buzzed | buzzing_for_joy; no goldilocks |
| P4 | peak tipsy | neither buzzing nor goldilocks |
| P5 | peak drunk | goldilocks_zone; no buzzing |
| P6 | peak veryDrunk, blackoutRisk, dangerous, sober | no goldilocks, no buzzing |
| P7 | peak drunk, 1 drink only | goldilocks_zone (no drink-count minimum) |
| P8 | peak buzzed, 1 drink only | buzzing_for_joy (no drink-count minimum) |
| P9 | peak drunk, 3 drinks, button end 23:00 local (start 20:00) | goldilocks_zone + cinderella_award |

## Cinderella (zone GMT-6 unless stated; all button endings unless stated)
| Id | startedAt | endedAt | Expected |
| --- | --- | --- | --- |
| C1 | L(20) | L(23.5) | yes |
| C2 | L(20) | L(24.5) | no (after midnight) |
| C3 | L(20) | L(24) exactly | no (not before) |
| C4 | L(20) inactivity end | L(23) | no (inactivity does not count) (agent's reading) |
| C5 | L(24.5) | L(27) | no (starts before 6:00 local) (agent's reading) |
| C6 | L(6) exactly | L(11) | yes (6:00 is allowed) (agent's reading) |
| C7 | L(5.9833) = 05:59 | L(11) | no (agent's reading) |
| C8 | L(20) | L(23.99972) = 23:59:59 | yes |
| C9 | L(20) in zone UTC (= 02:00 UTC Jan 16), end L(23.5) | | no: the same instants are 02:00 and 05:30 local, a start before 6:00 (zone matters) |

## Circle scenario S1 (3 members, all nights over). T = L(20). Beer = 100 mL at 10% = 7.89 g (100 x 0.10 x 0.789).
Double = 200 mL at 10% = 15.78 g. Water = abvPercent 0.
| Member | Drinks | Ending |
| --- | --- | --- |
| alice | beer T+1h, beer T+1h10m, beer T+3h; water 500 mL at T+2h | button, endedAt T+4h, lastActivityAt T+4h |
| bob | double T+30m, double T+2h; water 250 mL at T+1h and 250 mL at T+2h | button, endedAt T+3h |
| carol | beer T+1h, beer T+1h30m; water 300 mL at T+4h | inactivity, lastActivityAt T+5h, endedAt T+11h |

Totals: alice 23.67 g, 500 mL water, smallest alcoholic gap 10 min. bob 31.56 g, 500 mL, gap 90 min. carol 15.78 g, 300 mL, gap 30 min.
| Trophy | Winners |
| --- | --- |
| hydro_homie | alice and bob (500 = 500, tie, both win) |
| heavyweight_champion | bob |
| speedrunner | alice |
| early_checkout | bob (T+3h; carol ended by inactivity and cannot win) |
| last_call_legend | carol (end time T+5h, her lastActivityAt) |

## Circle edge cases
| Id | Case | Expected |
| --- | --- | --- |
| E1 | One member only | no circle trophy for anyone |
| E2 | Two members, neither logged water; neither logged alcohol | no hydro_homie, no heavyweight_champion |
| E3 | Two members; alice has 2 alcoholic drinks, bob has 1 | no speedrunner (needs 2 qualifying members) |
| E4 | Two members, both button ends: alice T+3h, bob T+3h + 0.5 s | early_checkout both (within 1 s) |
| E5 | Same, bob at T+3h + 2 s | early_checkout alice only |
| E6 | Nobody used the button (both inactivity) | no early_checkout; last_call_legend to the later lastActivityAt |
| E7 | alice has one drink with no size or ABV (unsure), bob one beer | heavyweight alice (14 g vs 7.89 g) |
| E8 | alice and bob each one beer | heavyweight both (7.89 = 7.89, tie) |
| E9 | Two drinks at the identical time (gap 0) vs another member with 10 min gap | speedrunner to the gap-0 member |
| E10 | Circle not ended (carol's night active, lastActivityAt 1 h ago) | circleAwards is empty for everyone |
| E11 | Circle ended, uid not among the winners | empty |
| E12 | Removed member's night in the input | ignored (not counted as a member, cannot win) |

## Award writes
users/alice/trophies/n1_goldilocks_zone: op create, fields trophyId "goldilocks_zone", nightId "n1", earnedAt serverTimestamp.
Awarding [goldilocks_zone, cinderella_award] when "n1_cinderella_award" already exists writes only the goldilocks document.
Awarding nothing new writes nothing. Output order: sorted by the trophy raw id.

## Counts and labels
Counts of [hydro_homie, hydro_homie, hydro_homie, goldilocks_zone] = hydro 3, goldilocks 1.
Titles: untouched_liver "The Untouched Liver"; hydro_homie "The Hydro Homie"; buzzing_for_joy "Buzzing for Joy";
goldilocks_zone "The Goldilocks Zone"; heavyweight_champion "The Heavyweight Champion"; speedrunner "The Speedrunner";
early_checkout "The Early Checkout"; cinderella_award "The Cinderella Award"; last_call_legend "Last Call Legend".
Display label: count 3 -> "The Hydro Homie x3"; count 1 -> "The Hydro Homie" (no suffix for one) (agent's reading); count 12 -> "x12".

## Circle names
Custom "Fiesta" -> "Fiesta". Custom "  Fiesta  " -> "Fiesta" (trimmed). nil, "", "   " with creator "Claire" -> "Claire’s Party Circle"
(typographic apostrophe, as in the spec). A name of 45 characters is cut to the first 40. create(...) with a name writes `name` into circles/{code}.
Invite with circleName "Fiesta" writes fields fromUid, createdAt, circleName; with nil it writes only fromUid and createdAt.
