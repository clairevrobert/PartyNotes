# Expected values for BACKit tests

Used by checks A (BAC math), D (label boundaries), and E (values that fall over time).

**These values were worked by hand. They do not come from the code under test.** Tests
must read their expected numbers from this file. Never recompute an expected value with
BACKit, and never change a value here to make a test pass. Changes need Claire's approval
and a line in docs/DECISIONS.md.

## Status of each source

| Source | Status |
| --- | --- |
| Arithmetic (shown in each row) | Worked by hand on Nov 29, 2026. Claire to re-verify by hand. |
| University of Toledo decay table (case A4) | Checked against the page on Nov 29, 2026. Table starts at .200 and drops .015 each hour. Matches. |
| WSP Widmark document (cases A1, A2) | Uses the same formula |
| Independent online BAC calculator (cases A1 to A3) | Online calculator (A1, A2): calculator.net/bac-calculator.html, checked Nov 30, 2026. It does not publish its constants. A1 as 4 x 50 mL shots at 40% (63.1 g): calculator 0.077, file's constants 0.0837. A2 as 3 x 50 mL shots at 40% (47.3 g): calculator 0.097, file's constants 0.1218. A1 as 4 x 354.88 mL (56 g): calculator 0.066, file 0.0709. Results fit r of about 0.73 (male) and 0.66 (female) with 0.015 per hour elimination, not the 0.68 / 0.55 used here. Expected values unchanged. A3 not testable (one time field). |
| NIAAA standard drink (gram cases) | 14 g standard drink, as in the proposal. |
| Label ranges (check D) | Proposal table (alcohol.org) plus the lower-bound rule in CONTRACTS.md. |

If an online calculator disagrees by a few thousandths, check its constants (drink size,
r value, elimination rate) before concluding anything is wrong. Record the difference here.

## Constants (from CONTRACTS.md)

- 1 lb = 453.592 g. Ethanol 0.789 g/mL. One standard drink = 14 g.
- r = 0.68 male, 0.55 female. Elimination 0.015 BAC points per hour, same for everyone.
- Formula: `BAC rise (%) = grams / (weight in grams x r) x 100`. BAC is floored at 0 after
  each decay step.
- The proposal rounds 180 lb to 81,647 g. The exact value used here is 81,646.56 g. The
  difference does not matter at the tolerance below.

## Tolerance (Claire decides)

- **A1 to A3:** BAC must match within **0.0005** (absolute). The sources round to three
  decimals. **Labels must match exactly.**
- **A4 and A6:** BAC must match within **0.000001**. These are exact multiples of 0.015.
- **hoursUntilZero (A1 to A3):** within **0.05 h** (3 minutes). That is the BAC tolerance
  of 0.0005 divided by the 0.015 per hour decay, rounded up. For A4 and A6, within 0.001 h.
- **Gram conversions:** within 0.05 g.
- Case A3 ("about 0.025") is worked out as 0.0252. The wrong "total minus elapsed time"
  method gives 0.0054, which is 0.0198 away (0.0252 - 0.0054), so a tolerance of 0.0005
  separates them clearly. The label differs too (Buzzed vs Sober).

---

## Check A: BAC math

All drink grams below are exact multiples of 14 g. "t0" is the time of the drink(s).

### A1. 180 lb male, 4 drinks, 2 hours later

| Step | Value |
| --- | --- |
| Weight in grams | 180 x 453.592 = 81,646.56 |
| Weight x r | 81,646.56 x 0.68 = 55,519.66 |
| Alcohol | 4 x 14 = 56 g, all at t0 |
| Peak BAC | 56 / 55,519.66 x 100 = 0.1009 |
| Decay over 2 h | 2 x 0.015 = 0.030 |
| **Expected BAC at t0 + 2 h** | **0.0709** (proposal: 0.071) |
| **Expected label** | **tipsy** |
| Expected hoursUntilZero | 0.0709 / 0.015 = 4.72 |

### A2. 125 lb female, 3 drinks, 2 hours later

| Step | Value |
| --- | --- |
| Weight in grams | 125 x 453.592 = 56,699.00 |
| Weight x r | 56,699.00 x 0.55 = 31,184.45 |
| Alcohol | 3 x 14 = 42 g, all at t0 |
| Peak BAC | 42 / 31,184.45 x 100 = 0.1347 |
| Decay over 2 h | 0.030 |
| **Expected BAC at t0 + 2 h** | **0.1047** (proposal: 0.105) |
| **Expected label** | **drunk** |
| Expected hoursUntilZero | 0.1047 / 0.015 = 6.98 |

### A3. Two spaced drinks (the "total minus elapsed time" trap)

180 lb male. One 14 g drink at 8:00 pm and one 14 g drink at 11:00 pm.

| Step | Value |
| --- | --- |
| Rise per drink | 14 / 55,519.66 x 100 = 0.0252 |
| First drink wears off after | 0.0252 / 0.015 = 1.68 h (about 9:41 pm) |
| BAC just before the second drink (3 h later) | 0.0252 - 0.045 = negative, floored to **0** |
| **Expected BAC right after the second drink (11:00 pm)** | **0.0252** (proposal: about 0.025) |
| **Expected label** | **buzzed** |
| Expected hoursUntilZero | 1.68 |
| Wrong method (must NOT be produced) | 0.0504 - 0.045 = 0.0054, label sober |

Follow-ups on the same two drinks:

| Time | Expected BAC | Expected label |
| --- | --- | --- |
| 12:00 am (1 h after second) | 0.0102 | sober |
| 1:00 am (2 h after second) | 0 | sober |

### A4. Decay only, from 0.200 (University of Toledo table)

Use `BACKit.decayed(bac: 0.200, from: t0, to: t0 + hours)`. Source values are the
published hourly table (starts at 0.200 at 2 am).

| Hours | Expected BAC | Hours | Expected BAC |
| --- | --- | --- | --- |
| 0 | 0.200 | 8 | 0.080 |
| 1 | 0.185 | 9 | 0.065 |
| 2 | 0.170 | 10 | 0.050 |
| 3 | 0.155 | 11 | 0.035 |
| 4 | 0.140 | 12 | 0.020 |
| 5 | 0.125 | 13 | 0.005 |
| 6 | 0.110 | 14 | 0.000 |
| 7 | 0.095 | | |

Extra row from arithmetic (not on the page): 13.333 h gives 0 (0.200 / 0.015 = 13.33), and
anything later stays 0, never negative.

### A5. Falling over time with no new drink (supports check E)

Case A1's person and drinks (180 lb male, 56 g at t0), measured at later times.

| Time after t0 | Expected BAC | Expected label |
| --- | --- | --- |
| +0 h | 0.1009 | drunk |
| +1 h | 0.0859 | drunk |
| +2 h | 0.0709 | tipsy |
| +3 h | 0.0559 | tipsy |
| +4 h | 0.0409 | buzzed |
| +5 h | 0.0259 | buzzed |
| +6 h | 0.0109 | sober |
| +7 h | 0 | sober |

Tolerance 0.0005 on BAC. Labels exact. The level must never go up between rows.

### A6. Snapshot decay for viewers (no weight needed)

| Input | Expected |
| --- | --- |
| `decayed(bac: 0.100, +2 h)` | 0.070, label tipsy |
| `decayed(bac: 0.030, +3 h)` | 0 (floored, never negative) |
| `decayed(bac: 0.050, +0 h)` | 0.050 (no change) |

### A7. Grams of alcohol (`BACKit.grams`)

| Drink | Calculation | Expected grams |
| --- | --- | --- |
| 12 fl oz (354.88 mL) beer, 5% | 354.88 x 0.05 x 0.789 | 14.0 |
| 5 fl oz (147.87 mL) wine, 12% | 147.87 x 0.12 x 0.789 | 14.0 |
| 1.5 fl oz (44.36 mL) spirits, 40% | 44.36 x 0.40 x 0.789 | 14.0 |
| 12 fl oz (354.88 mL) beer, 10% | 354.88 x 0.10 x 0.789 | 28.0 (two standard drinks) |
| 0 mL, any ABV | | 0 |

The first three are the NIAAA standard-drink examples. The fourth is the proposal's own
example.

### A8. Behavior cases (expected result comes from CONTRACTS.md, not a number)

| Case | Expected |
| --- | --- |
| No drinks | bac 0, label sober, hoursUntilZero 0 |
| Drinks passed out of time order | Same result as the sorted list |
| A drink with a time after `now` | Ignored |
| Weight 0, negative, NaN, or infinite | Throws `invalidWeight` |
| Very large or very small positive weight (for example 90 lb, 400 lb) | Works normally, no error |

---

## Check D: label boundaries

Call `BACKit.label(for:)` with these literal values. Rule: highest band whose lower bound
the value reaches, on the unrounded number.

| BAC | Expected label | Why |
| --- | --- | --- |
| 0 | sober | |
| 0.0199 | sober | just under 0.02 |
| 0.02 | buzzed | at lower bound |
| 0.049 | buzzed | proposal edge |
| 0.0495 | buzzed | in the proposal's gap, settled in CONTRACTS.md |
| 0.05 | tipsy | proposal edge |
| 0.079 | tipsy | proposal edge |
| 0.0799 | tipsy | just under 0.08 |
| 0.08 | drunk | proposal edge |
| 0.149 | drunk | |
| 0.15 | veryDrunk | |
| 0.199 | veryDrunk | |
| 0.20 | blackoutRisk | |
| 0.299 | blackoutRisk | |
| 0.30 | dangerous | |
| 0.45 | dangerous | no upper limit |

---

## Check E: time (6-hour inactivity rule and falling labels)

Approved by Claire on Nov 30, 2026. Worked by hand from CONTRACTS.md section 3
("Inactivity": a night is over when `now - lastActivityAt >= 6 hours`; `endedAt =
lastActivityAt + 6h`, `endReason = "inactivity"`) and Claire's decision that
`lastActivityAt` is the time of logging. L is `lastActivityAt`.

| # | Setup | Expected |
| --- | --- | --- |
| E1 | now = L + 5 h 59 m 59 s | Not ended |
| E2 | now = L + 6 h exactly | Ended, endReason inactivity, endedAt = L + 6 h |
| E3 | now = L + 10 h, app opened for the first time since L | Ended, endedAt = L + 6 h (not now) |
| E4 | A drink is logged at L + 5 h, so lastActivityAt becomes L + 5 h | Not ended at L + 10 h 59 m 59 s. Ended at L + 11 h with endedAt = L + 11 h |
| E5 | 180 lb male, 112 g at t0 (peak 112 / 55,519.66 x 100 = 0.2017), no new input, clock advanced | +0 h: 0.2017 blackoutRisk. +6 h: 0.1117 drunk. +9 h: 0.0667 tipsy. +14 h: 0 sober. |
| E6 | Same person as E5 | Night is ended at +6 h (E2). Display at +6 h still shows 0.1117 drunk, not sober. Level never rises between rows. |
| E7 | Drink logged with no active night, or after the night ended | App asks "Start tonight?". The drink is not added to the ended night. |

Tolerance for E5 and E6: BAC within 0.0005, labels exact. No row sits on a label
edge. Dates in E1 to E4 are exact (0 s tolerance).

---

## Notes for whoever writes the tests

- **Floating-point trap.** A value computed by subtraction can land a hair below a band edge
  (for example 0.08 - 0.03 might come out as 0.04999999999999999 instead of 0.05, which
  would flip tipsy to buzzed). So:
  - Check D feeds literal values straight to `label(for:)`.
  - For A4 rows that sit exactly on an edge (hours 0, 8, 10, and 12: 0.200, 0.080, 0.050,
    0.020), assert the BAC within the tolerance but not the label.
  - Do not invent new tests whose expected label sits exactly on an edge through arithmetic.
- The 6-hour inactivity rule and the 3-day circle rule are app logic, not BACKit. They are
  tested elsewhere with an injected clock.
- Do not add new expected values without Claire's approval. If a case is missing, ask.