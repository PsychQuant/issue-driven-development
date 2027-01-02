#!/usr/bin/env bash
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
FIXTURE=$(git_fixture_mktemp) || exit 1
git_fixture_init "$FIXTURE/origin.git" --bare -b main
git_fixture_init "$FIXTURE/work" -b main
export IDD_ONLINE_RUNTIME_GIT="$FIXTURE"
python3 -B "$HERE/test.py"; assert_exit "online-runtime Python tests" 0 "$?"
python3 -I "$HERE/test_journal.py"; assert_exit "durable intake journal Python tests" 0 "$?"
python3 -I "$HERE/test_lookup.py"; assert_exit "native intake lookup Python tests" 0 "$?"
python3 -I "$HERE/test_create_receipt.py"; assert_exit "native intake create receipt Python tests" 0 "$?"
git_fixture_init "$FIXTURE/execution/origin.git" --bare -b main
git_fixture_init "$FIXTURE/execution/main" -b main
export IDD_ONLINE_EXECUTION_GIT="$FIXTURE/execution"
python3 -I "$HERE/test_execution.py"; assert_exit "fixed-local execution admission Python tests" 0 "$?"
python3 -I "$HERE/test_draft_readback.py"; assert_exit "native fixed-local draft readback Python tests" 0 "$?"
python3 -I "$HERE/test_draft_receipt.py"; assert_exit "native pinned draft receipt Python tests" 0 "$?"
python3 -I "$HERE/test_draft_native.py"; assert_exit "native fixed-local draft publication Python tests" 0 "$?"
git_fixture_init "$FIXTURE/native/owner/repo.git" --bare -b main
git_fixture_init "$FIXTURE/native/main" -b main
export IDD_ONLINE_NATIVE_GIT="$FIXTURE/native"
python3 -I "$HERE/test_execution_native.py"; assert_exit "native fixed-local execution admission Python tests" 0 "$?"
print_summary "online-runtime"
