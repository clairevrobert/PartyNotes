#!/usr/bin/env bash
# Runs the BACKit unit tests (checks A and D). No Gemini or Firebase credentials needed.
set -euo pipefail
cd "$(dirname "$0")/../Packages/BACKit"
swift test
