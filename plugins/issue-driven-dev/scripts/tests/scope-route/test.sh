#!/usr/bin/env bash
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
FIXTURE=$(git_fixture_mktemp) || exit 1
git_fixture_init "$FIXTURE/template" -b main
export IDD_SCOPE_GIT_FIXTURE="$FIXTURE"
python3 -I "$HERE/test.py"; assert_exit "scope route Python tests" 0 "$?"
python3 -I "$HERE/test_admission.py"; assert_exit "chain admission and review Python tests" 0 "$?"
python3 -I "$HERE/test_review_scope.py"; assert_exit "chain exact review scope Python tests" 0 "$?"
print_summary "scope-route"
