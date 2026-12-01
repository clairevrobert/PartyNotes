# PartyNotes

iOS app (SwiftUI, Firebase, Gemini) that estimates blood alcohol content from drink
photos and lets a small party circle see each other's drinks and level. Solo course
project by Claire Robert. The estimate is rough and is not a safety device.

## Privacy in one paragraph

Weight and sex are stored only in `users/{uid}/private/profile`, which only the owner can
read or write. They are **never directly readable by anyone else.** Circle members do see
each person's drinks (size and ABV) and a numeric BAC snapshot, so a member could in
principle work out an approximate value of weight times body-water ratio. We accept that
and do not claim weight or sex are impossible to infer. Email addresses are never stored
in any readable document. See `docs/LIMITATIONS.md` for what the security rules do and do
not enforce.

## Checks

Every check runs from one script, with no Gemini or Firebase credentials. The rules tests
and check C use the Local Emulator Suite on their own ports, never port 9099 or 8080.

| Check | Script |
| --- | --- |
| A, D BAC math and boundaries | `scripts/run_unit_tests.sh` |
| B image identification (replay) | `scripts/run_image_eval.sh` |
| C sync (Swift mirror code against the emulator) | `scripts/run_sync_check.sh` |
| C (rules half) and F privacy | `scripts/run_rules_tests.sh` |
| E time | NightKit tests (`Packages/NightKit`) |

Setup: `cd firebase && npm install`. The emulators need Java (21 or newer is recommended;
20 works today with a warning).

## Demo accounts

`node firebase/seed.mjs` creates Alice, Bob and Carol (a member who is not Alice's or Bob's
friend) on the Auth Emulator, plus a circle for the demo. See the header of that file.
