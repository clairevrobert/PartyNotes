#!/usr/bin/env bash
# Check E (time): the 6-hour inactivity rule and labels falling with no new input,
# using an injected clock. Also runs the onboarding weight-validation tests.
# No Gemini or Firebase credentials needed.
set -euo pipefail
cd "$(dirname "$0")/../Packages/NightKit"
swift test
