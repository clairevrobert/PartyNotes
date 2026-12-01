# PartyNotes

iOS app (SwiftUI, Firebase, Gemini) that estimates blood alcohol content from drink
photos and lets a small party circle see each other's drinks and level. You sign up with an
email and password and a unique username, add friends by username, and friends can see
when you went out and the highest level you reached each night. Solo course
project by Claire Robert. The estimate is rough and is not a safety device.

## What the app does

- **Sign up and onboarding:** email, password and a unique username, then weight and sex
  (private, used only for the Widmark estimate).
- **Start the Night first:** drinks can only be logged after you tap Start the Night.
- **Log a drink:** take a photo, and a Cloud Function sends it to Gemini, which reports type,
  size and ABV. If the model is unsure, the app logs one standard drink (14 g) with an
  "Unsure" badge. Packs and large spirit or wine bottles ask how many you drank. You can edit
  any drink, or enter one by hand.
- **Level label and time to zero:** a label (Sober up to the highest range) and the estimated
  time until 0.00%, recomputed every time the app opens, so it falls over time. No BAC number
  is shown on screen.
- **Party circles:** create a named circle with a party code, others join with the code, the
  creator can remove members. Members see each other's drinks and level labels. A night ends
  with End the Night or after 6 hours with no activity, and each person can check in as home safe.
- **Friends:** add friends by exact username, send and accept requests, invite a friend to a
  circle, and see each other's night summaries.
- **Trophies:** nine trophies (for example The Untouched Liver, Goldilocks, Cinderella),
  shown as "Name x3" when earned more than once. They are worked out on the phone, not on a server.
- **Three tabs:** Home, People and Profile.

## Run the app in Xcode

Debug builds talk only to the local Firebase emulators, never to a real Firebase project.

1. **Install the tools:** Xcode, Node, and Java (21 or newer is recommended; 20 works with a
   warning). Then `cd firebase && npm install`.
2. **Add your own `GoogleService-Info.plist`** to `ios/PartyNotes/`. It is not in the repo
   (it is git-ignored). Create a Firebase iOS app with bundle id `com.clairevrobert.PartyNotes`
   and download its plist.
3. **Start the emulators:** `cd firebase && npm run emulators`. They use Auth 9099,
   Firestore 8080, Functions 5001, Storage 9199 and the emulator UI on 4000. Leave this running.
4. **Open `ios/PartyNotes.xcodeproj`** in Xcode, pick an iPhone simulator, and press Build and Run.
5. **Sign up** in the app, enter weight and sex, tap Start the Night, and log a drink.

**Photos.** The photo picker can run in replay mode, which lists 20 saved test photos from
`testdata/demo_replay` and uses their saved answers, so no Gemini call is made. In Xcode, go to
Product > Scheme > Edit Scheme > Run > Arguments and tick the `-replayDir` line to turn it on.
It is off in the shared scheme, so a plain Run uses the normal photo picker. Live analysis
needs a Gemini key stored as the `GEMINI_API_KEY` Cloud Function secret; the key is never in
the repo.

## Demo accounts

`node firebase/seed.mjs` creates Alice, Bob and Carol on the Auth Emulator, plus a circle for
the demo. Alice and Bob are friends and each has one finished-night summary; Carol (a member
who is not Alice's or Bob's friend) has none. Sign in on the app with `alice@example.test`,
`bob@example.test` or `carol@example.test` and the password printed by the script. See the
header of that file.

By default the script writes to the demo ports (Auth 9599, Firestore 8580). To seed the emulator
from step 3, run it as
`PN_AUTH_PORT=9099 PN_FIRESTORE_PORT=8080 PN_PROJECT=<PROJECT_ID from your plist> node firebase/seed.mjs`.

**Two-phone demo (optional).** `scripts/run_demo_emulator.sh` starts a separate emulator (Auth 9599,
Firestore 8580) and `scripts/launch_demo_apps.sh` builds the app and launches it on two
simulators in replay mode (set `PN_REPLAY=0` to turn replay off). Both scripts need the plist.

## Privacy in one paragraph

Weight and sex are stored only in `users/{uid}/private/profile`, which only the owner can
read or write. They are **never directly readable by anyone else.** Circle members do see
each person's drinks (size and ABV) and a numeric BAC snapshot, so a member could in
principle work out an approximate value of weight times body-water ratio. We accept that
and do not claim weight or sex are impossible to infer. Email addresses are never stored
in any readable document (it stays in Firebase Auth).

Friends see a **summary only**: for each finished night, the date, start and end time and the
highest level label (for example Buzzed or Drunk), and which trophies you earned on which
night. They never see weight, sex, BAC numbers, drinks, grams, photos, or which parties you
were in. A circle's members (and a friend you invite) can read the circle's name. Anyone signed
in can look up a username to find a person's display name, but cannot list users. See
`docs/LIMITATIONS.md` for the full list of what other people can read and what the security
rules do not enforce.

## Checks

The check scripts run without Gemini credentials. The rules tests and check C use the Local
Emulator Suite on their own ports, never port 9099 or 8080. The scripts that build or run the
app (`run_ui_tests.sh`, the demo scripts) also need your `GoogleService-Info.plist`.

| Check | Command |
| --- | --- |
| A, D BAC math and boundaries | `scripts/run_unit_tests.sh` |
| B image identification (replay) | `scripts/run_image_eval.sh` (see the note below) |
| C sync (Swift mirror code against the emulator) | `scripts/run_sync_check.sh` |
| C (rules half) and F privacy, plus Stretch 1 and 1b rules (usernames, friends, invites, summaries, circle names, trophies) | `scripts/run_rules_tests.sh` |
| E time | `scripts/run_check_e.sh` (NightKit tests) |
| Drink analysis (AnalysisKit and the `analyzeDrink` function) | `scripts/run_analysis_tests.sh` |
| Stretch 1 logic (FriendsKit) | `scripts/run_friends_tests.sh` |
| Trophy logic (TrophyKit) | `cd ios/TrophyKit && swift test` |
| App UI flows (single user, party, friends, navigation) | `scripts/run_ui_tests.sh` |

Setup for the emulator-based checks: `cd firebase && npm install`.

**Check B status.** The scorer and replay pipeline are built and tested, but the repo has no saved
Gemini responses yet (the live capture of the 20 photos has not succeeded), so
`scripts/run_image_eval.sh` currently reports "NO REPLAY FILE" for every photo. It does not yet
show identification accuracy.
