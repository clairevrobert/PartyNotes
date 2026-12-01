#!/usr/bin/env bash
# Stretch 1 unit tests: FriendsKit (usernames, friend requests, invites, night summaries).
# No credentials, no network, no emulator. The rules tests are in scripts/run_rules_tests.sh.
set -euo pipefail
cd "$(dirname "$0")/../ios/FriendsKit"
swift test
