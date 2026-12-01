# PartyNotes: agent instructions

iOS app (SwiftUI, Firebase, Gemini) that estimates BAC from drink photos.
Solo course project by Claire Robert.

## Where to look
The full brief is docs/BRIEF.md. Don't read it all up front. Open only the
section that matches your task:
- Scope tiers and what's in or out: "Scope"
- Build order and done-when criteria: "Build phases"
- Test specs and expected values: "Checks A to F"
- Data model and privacy design: "Architecture and contracts"
- Unanswered decisions: "Open questions"

## Commands (create these scripts as each phase is built)
- BAC tests: ./scripts/run_unit_tests.sh
- Phase 3 tests (AnalysisKit and analyzeDrink): ./scripts/run_analysis_tests.sh
- Rules tests: ./scripts/run_rules_tests.sh
- Image eval (replay): ./scripts/run_image_eval.sh

## Rules
- One task at a time, only in the folders the task names.
- Formulas, label ranges, and the 0.015/hour elimination rate are fixed.
  Do not change them without Claire's approval.
- Never edit or weaken a test to make it pass. Expected values come from
  testdata/bac/expected_values.md, never from the code under test.
- Weight and sex live only in users/{uid}/private/profile.
- No secrets in the repo. The Gemini key lives in Cloud Function secrets.
- Build in tiers (see "Scope" in docs/BRIEF.md). Do not start stretch work
  before the core passes checks A to F.
- If a contract (docs/CONTRACTS.md), scope item, or privacy choice is
  unclear, ask. Do not guess.
- Run the task's "done when" command and report the real result, including
  failures.

## Logging for the write-up
After finishing a task, add short entries (2 to 5 lines each). Append only;
never rewrite old entries.
- docs/AGENT_LOG.md: which tool, what was asked, what Claire accepted,
  corrected, or rejected, and the commit hash.
- docs/DEBUG_LOG.md: any bug that took more than one attempt to fix. Record
  the symptom, what you tried first and why it failed, the root cause, the
  fix, and the commit hash. Include wrong turns, not just the final answer.
- docs/DECISIONS.md: any design decision Claire makes, with the options
  considered and why she chose one.
- docs/SCOPE_LOG.md: a dated line for any scope change and why.
Save check outputs (command, date, result) under testdata/ as they are run.