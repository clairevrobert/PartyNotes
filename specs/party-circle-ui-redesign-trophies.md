# Task: Incremental UI, PartyCircle & Trophy Updates for Existing PartyNotes App

Inspect the existing **PartyNotes** codebase first to understand the current SwiftUI views, navigation structure, Firestore models/services, and BAC engine (`BACKit`). Do **not** rebuild existing features from scratch—adapt and extend the existing implementation across the following **3 waves**, verifying the build after each wave.

---

## Wave 1: Extend Existing Models, Firestore Schema & Trophy Evaluator
Inspect existing user, session, drink, and circle models/services and make only the additive changes needed:

1. **PartyCircle Naming (`PartyCircle` model & creation flow):**
   - Add/update the `name: String` property on the existing PartyCircle model.
   - Update the circle creation logic to accept an optional custom name; if blank or `nil`, default to `"\(creatorName)’s Party Circle"`.
2. **User Profile, Friends & Trophies:**
   - Extend the existing user model/Firestore document to support:
     - Updating `username` (with uniqueness check if already enforced).
     - `trophies`: map or subcollection tracking unlocked trophy IDs, earn counts, and timestamps.
   - Ensure existing drink logs distinguish water from alcoholic drinks (or add a lightweight flag/category if missing) so water intake can be counted.
3. **End-of-Night Trophy Evaluator:**
   - Hook into the existing "End Night" / session-close flow to evaluate and award these **9 Trophies**:
     1. **`untouched_liver` — "The Untouched Liver"**: 0 alcoholic drinks logged during the night.
     2. **`hydro_homie` — "The Hydro Homie"**: Highest water intake in the PartyCircle.
     3. **`buzzing_for_joy` — "Buzzing for Joy"**: Stayed steadily in the "Buzzed" BAC zone all night without exceeding it.
     4. **`goldilocks_zone` — "The Goldilocks Zone"**: Reached the "Drunk" BAC zone without crossing into excessive/over-limit territory.
     5. **`heavyweight_champion` — "The Heavyweight Champion"**: Highest total alcohol volume in the PartyCircle.
     6. **`speedrunner` — "The Speedrunner"**: Shortest time gap between consecutive alcoholic drinks (min 2 drinks) in the PartyCircle.
     7. **`early_checkout` — "The Early Checkout"**: First member in the PartyCircle to end their night / tap out.
     8. **`cinderella_award` — "The Cinderella Award"**: Ended their night / left the PartyCircle before 12:00 AM local time.
     9. **`last_call_legend` — "Last Call Legend"**: Last active member standing in the PartyCircle at the end of the night.
   - Add unit tests for the trophy evaluator alongside existing BAC/session tests.

---

## Wave 2: Bottom Nav Bar & Home Screen State Gating
Refactor the existing root navigation and Home screen to match the new layout and session rules:

1. **Bottom Navigation Bar:**
   - Update the main navigation container to a 3-tab bottom bar:
     - **Tab 1 (Home):** `house` icon
     - **Tab 2 (People):** `person.2` icon
     - **Tab 3 (Profile):** `person.crop.circle` icon
   - Expose tab selection state (e.g., via `@State` / environment binding) so tapping **"PartyCircle"** on the Home screen switches directly to **Tab 2 (People)**.
2. **Home Screen Updates:**
   - Keep the existing **Sobriety Level / BAC** display prominent.
   - **When Night is NOT Started:**
     - Gate/disable drink logging so drinks can only be logged after starting a night.
     - Show two large primary buttons: **"Start the Night"** and **"PartyCircle"**.
   - **When Night IS Started:**
     - Enable the existing drink logging UI and end-night control.
     - Keep a prominent **"PartyCircle"** button that switches to **Tab 2 (People)**.

---

## Wave 3: People / PartyCircle Updates & Profile / Trophies UI
Update the existing social/circle views and profile screen:

1. **Tab 2 — People & PartyCircle:**
   - **Top-Right Bar Button:** Add **"Friends"** in the top-right corner.
     - Inside the **Friends** screen, add an **"Add Friends"** button in the top-right corner that opens a username search view to find and add friends.
     - Tapping a friend opens their profile view (including their Trophies section).
   - **When NOT in a PartyCircle:**
     - Show only two big buttons: **"Create a Party Circle"** (with optional custom name input defaulting to `"[User]’s Party Circle"`) and **"Join a Party Circle"**.
   - **When IN a PartyCircle:**
     - **Top Header:** Display the circle's name and an **"Invite Friends"** button at the top to invite existing friends into the circle.
     - **Member List:** Show each member's name, drink count, and current sobriety level.
     - **Member Drink History:** Tapping a member's name opens a view displaying that user's drink history for the night.
2. **Tab 3 — Profile & Trophies:**
   - **Top-Right Bar Button:** Add a **Settings** gear icon opening a settings view where the user can **change their username** and **log out**.
   - **History & Sobriety:** Keep/surface the user's history of nights out and overall sobriety level.
   - **Trophies Section:** Add a reusable **Trophies** component displaying earned trophies on the user's own profile and when viewing any friend's profile.