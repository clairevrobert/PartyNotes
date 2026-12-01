#!/usr/bin/env bash
# Check B: scores testdata/images/replay/*.json against testdata/images/labels.csv.
# Runs from saved responses only. No Gemini or Firebase credentials, no network.
# Writes testdata/images/results/check_b_<date>.md. Pass --no-save to only print.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/ios/AnalysisKit"
swift run -q CheckBEval "$ROOT/testdata/images" "$@"
