#!/usr/bin/env bash
# Phase 3 unit tests: AnalysisKit (parser, servings rules, drafts, image prep, replay, check B scorer)
# and the analyzeDrink function (normalizer, handler, replay). No credentials, no network.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
(cd "$ROOT/ios/AnalysisKit" && swift test)
(cd "$ROOT/firebase/functions" && npm test)
