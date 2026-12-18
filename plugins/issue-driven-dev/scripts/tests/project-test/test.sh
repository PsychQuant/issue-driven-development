#!/usr/bin/env bash
# test.sh — scripts/project-test.py (#467): the command IDD composes for a project's own tests.
# Parallel by default for pytest and `swift test`, serial rerun of what failed, no automatic install
# of pytest-xdist, a config switch and the project's own test_command. No git repository is made here.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
PT="$PLUGIN_ROOT/scripts/project-test.py"
. "$HERE/../../lib/assert-helpers.sh"

T="$(mktemp -d /tmp/idd-project-test.XXXXXX)" || exit 1
trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"

# Stand-ins for the project's python: one has pytest-xdist, one does not; a third records each start.
ln -s /usr/bin/true "$T/py-xdist"; ln -s /usr/bin/false "$T/py-plain"
python3 - "$T" <<'PY'
import os, sys
p = os.path.join(sys.argv[1], "py-loud")
with open(p, "w") as fh:
    fh.write('#!/bin/sh\necho "$*" >> "%s/ran"\nexit 0\n' % sys.argv[1])
os.chmod(p, 0o755)
PY

proj() { P="$T/home/$1"; rm -rf "$P"; mkdir -p "$P"; }
cfg()  { mkdir -p "$P/.claude/.idd"; printf '%s\n' "$1" > "$P/.claude/.idd/local.json"; }
run()  { OUT="$(python3 "$PT" "$@" 2>"$T/err")"; RC=$?; ERR="$(cat "$T/err")"; }
field() { printf '%s' "$OUT" | python3 -c 'import json,sys; v=json.load(sys.stdin).get(sys.argv[1]); print(v if isinstance(v,str) else json.dumps(v))' "$1"; }

# spec-example: project-test-policy / the command plan composes
echo "project-test: pytest"
proj py; : > "$P/pyproject.toml"
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_exit "pytest with xdist: exit 0" 0 "$RC"
assert_eq "pytest with xdist: parallel" parallel "$(field mode)"
assert_eq "pytest with xdist: -n auto" "[\"$T/py-xdist\", \"-m\", \"pytest\", \"-n\", \"auto\"]" "$(field command)"
assert_eq "pytest with xdist: workers auto" auto "$(field workers)"
assert_grep "pytest with xdist: the report line says parallel" "parallel" "$(field report)"

mkdir -p "$P/tests"; printf '@pytest.fixture(scope="module")\ndef db(): pass\n' > "$P/tests/conftest.py"
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_eq "module-scoped fixture: --dist loadfile is added" "[\"$T/py-xdist\", \"-m\", \"pytest\", \"-n\", \"auto\", \"--dist\", \"loadfile\"]" "$(field command)"
mkdir -p "$P/.venv/lib"; mv "$P/tests/conftest.py" "$P/.venv/lib/conftest.py"
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_eq "a fixture inside a dot directory is not the project's" "[\"$T/py-xdist\", \"-m\", \"pytest\", \"-n\", \"auto\"]" "$(field command)"

# spec-example: project-test-policy / pytest-xdist missing
run plan --cwd "$P" --interaction unattended --python "$T/py-plain"
assert_exit "no xdist, unattended: exit 0" 0 "$RC"
assert_eq "no xdist, unattended: serial" serial "$(field mode)"
assert_eq "no xdist, unattended: plain pytest" "[\"$T/py-plain\", \"-m\", \"pytest\"]" "$(field command)"
assert_grep "no xdist, unattended: the reason names pytest-xdist" "pytest-xdist is not installed" "$(field reason)"
assert_grep "no xdist, unattended: the report line carries the reason" "pytest-xdist is not installed" "$(field report)"

run plan --cwd "$P" --interaction attended --python "$T/py-plain"
assert_exit "no xdist, attended: exit 5 (ask once)" 5 "$RC"
assert_eq "no xdist, attended: status ask" ask "$(field status)"
assert_grep "no xdist, attended: the question says nothing is installed for the person" "IDD does not install it" "$(field question)"
run plan --cwd "$P" --interaction attended --python "$T/py-plain" --without-xdist
assert_exit "no xdist, attended, the person chose serial: exit 0" 0 "$RC"
assert_eq "no xdist, attended, the person chose serial: serial" serial "$(field mode)"
run plan --cwd "$P" --interaction attended --python "$T/py-xdist" --without-xdist
assert_eq "--without-xdist with xdist present: still parallel" parallel "$(field mode)"

rm -f "$T/ran"
run plan --cwd "$P" --interaction unattended --python "$T/py-loud"
assert_eq "the helper starts the python once, for the import probe, and installs nothing" "-c import xdist" "$(cat "$T/ran")"

echo "project-test: swift"
proj sw; : > "$P/Package.swift"
run plan --cwd "$P" --interaction unattended
assert_exit "swift: exit 0" 0 "$RC"
assert_eq "swift: --parallel" '["swift", "test", "--parallel"]' "$(field command)"
assert_eq "swift: parallel" parallel "$(field mode)"

# spec-example: project-test-policy / project_tests values
echo "project-test: config"
cfg '{"github_repo":"o/r","project_tests":{"parallel":false}}'
run plan --cwd "$P" --interaction unattended
assert_eq "parallel off: swift test without the flag" '["swift", "test"]' "$(field command)"
assert_eq "parallel off: serial" serial "$(field mode)"
assert_grep "parallel off: the reason names the config" "project_tests.parallel is false" "$(field reason)"
cfg '{"project_tests":{"workers":4}}'
run plan --cwd "$P" --interaction unattended
assert_eq "workers: swift --num-workers" '["swift", "test", "--parallel", "--num-workers", "4"]' "$(field command)"
assert_eq "workers: reported" 4 "$(field workers)"
proj py2; : > "$P/pytest.ini"; cfg '{"project_tests":{"workers":3}}'
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_eq "workers: pytest -n 3" "[\"$T/py-xdist\", \"-m\", \"pytest\", \"-n\", \"3\"]" "$(field command)"

cfg '{"project_tests":{"test_command":"make test ARGS=\"-k fast\""}}'
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_exit "test_command: exit 0" 0 "$RC"
assert_eq "test_command: taken as written" 'make test ARGS="-k fast"' "$(field shell)"
assert_eq "test_command: runner is the project's" project "$(field runner)"
assert_eq "test_command: mode is the project's own" project "$(field mode)"
assert_eq "test_command: no argv is composed" null "$(field command)"
mkdir -p "$P/sub/deep"
run plan --cwd "$P/sub/deep" --interaction unattended --runner pytest --python "$T/py-xdist"
assert_eq "the config is found walking up" project "$(field runner)"

for bad in '{"project_tests":{"parallel":"no"}}' '{"project_tests":{"workers":0}}' '{"project_tests":{"workers":true}}' \
           '{"project_tests":{"test_command":""}}' '{"project_tests":{"test_command":["make"]}}' '{"project_tests":[]}' \
           '{"project_tests":{"paralel":false}}' '{"project_tests":' '[]'; do
  cfg "$bad"; run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
  assert_exit "bad config stops ($bad)" 4 "$RC"
  assert_eq "bad config prints no plan ($bad)" "" "$OUT"
done
cfg '{"github_repo":"o/r"}'
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_eq "a config without the field: the default" parallel "$(field mode)"

echo "project-test: which runner"
proj none
run plan --cwd "$P" --interaction unattended
assert_exit "no runner recognised: exit 3" 3 "$RC"
assert_eq "no runner recognised: status none" none "$(field status)"
proj both; : > "$P/Package.swift"; : > "$P/pyproject.toml"
run plan --cwd "$P" --interaction unattended --python "$T/py-xdist"
assert_exit "two runners: exit 3 until one is named" 3 "$RC"
assert_eq "two runners: status ambiguous" ambiguous "$(field status)"
run plan --cwd "$P" --interaction unattended --runner swift
assert_eq "two runners, one named" '["swift", "test", "--parallel"]' "$(field command)"
run plan --cwd "$P" --interaction unattended --runner cargo
assert_exit "a runner outside the two: usage" 64 "$RC"
run plan --cwd "$P" --runner swift
assert_exit "--interaction is required" 64 "$RC"
run plan --cwd "$T/absent" --interaction unattended --runner swift
assert_exit "a --cwd that is not a directory: usage" 64 "$RC"

echo "project-test: serial rerun"
proj rr; : > "$P/pyproject.toml"
run rerun --cwd "$P" --runner pytest --python "$T/py-xdist" -- "tests/test_a.py::test_x[1 2]" "tests/test_b.py::T::test_y"
assert_exit "rerun pytest: exit 0" 0 "$RC"
assert_eq "rerun pytest with xdist: -n 0 and the ids" "[\"$T/py-xdist\", \"-m\", \"pytest\", \"-n\", \"0\", \"tests/test_a.py::test_x[1 2]\", \"tests/test_b.py::T::test_y\"]" "$(field command)"
assert_grep "rerun pytest: the shell form quotes the id" "'tests/test_a.py::test_x[1 2]'" "$(field shell)"
run rerun --cwd "$P" --runner pytest --python "$T/py-plain" -- "tests/test_a.py::test_x"
assert_eq "rerun pytest without xdist: no -n" "[\"$T/py-plain\", \"-m\", \"pytest\", \"tests/test_a.py::test_x\"]" "$(field command)"
run rerun --cwd "$P" --runner swift -- "MyTests.FooTests/testBar" "MyTests.FooTests/testBaz"
assert_eq "rerun swift: --no-parallel and one --filter per test" '["swift", "test", "--no-parallel", "--filter", "MyTests.FooTests/testBar", "--filter", "MyTests.FooTests/testBaz"]' "$(field command)"
run rerun --cwd "$P" --runner swift --
assert_exit "rerun with no test: usage" 64 "$RC"
run rerun --cwd "$P" --runner pytest --python "$T/py-xdist" -- "-p" "x"
assert_exit "rerun: an id that starts with a dash is refused" 64 "$RC"

# spec-example: project-test-policy / classify verdicts
echo "project-test: classify"
printf 'a::t1\nb::t2\nc::t3\n' > "$T/pf"; printf 'b::t2\n' > "$T/sf"
run classify --parallel-failed "$T/pf" --serial-failed "$T/sf"
assert_exit "a test that fails serially too: exit 1" 1 "$RC"
assert_eq "classify: real failures" '["b::t2"]' "$(field real_failures)"
assert_eq "classify: parallel-only" '["a::t1", "c::t3"]' "$(field parallel_only)"
assert_eq "classify: verdict fail" fail "$(field verdict)"
assert_grep "classify: the report says failed in parallel, passed serially" "failed in parallel and passed when rerun serially" "$(field report)"
: > "$T/sf"
run classify --parallel-failed "$T/pf" --serial-failed "$T/sf"
assert_exit "only parallel-only failures: exit 2 (a warning for a person, not a pass)" 2 "$RC"
assert_eq "classify: verdict warning" warning "$(field verdict)"
: > "$T/pf"
run classify --parallel-failed "$T/pf" --serial-failed "$T/sf"
assert_exit "nothing failed: exit 0" 0 "$RC"
assert_eq "classify: verdict pass" pass "$(field verdict)"
printf 'zz::new\n' > "$T/sf"
run classify --parallel-failed "$T/pf" --serial-failed "$T/sf"
assert_exit "a serial failure that was not rerun from the parallel list: usage" 64 "$RC"
run classify --parallel-failed "$T/absent" --serial-failed "$T/sf"
assert_exit "an unreadable list: usage" 64 "$RC"

# spec-example: project-test-policy / where the skills point
echo "project-test: where the skills point"
REF="$PLUGIN_ROOT/references/project-tests.md"
assert_file_exists "references/project-tests.md exists" "$REF"
assert_output_grep "ref: the two runners are a closed list" "不得依性質相似類推" "$REF"
assert_output_grep "ref: worker isolation by PYTEST_XDIST_WORKER" "PYTEST_XDIST_WORKER" "$REF"
assert_output_grep "ref: nothing is installed" "不自動安裝" "$REF"
for s in idd-implement idd-verify; do
  assert_output_grep "$s points at the reference" "references/project-tests.md" "$PLUGIN_ROOT/skills/$s/SKILL.md"
  assert_output_grep "$s names the helper" "scripts/project-test.py" "$PLUGIN_ROOT/skills/$s/SKILL.md"
done
assert_output_grep "idd-implement: Implementation Complete carries the Tests line" '**Tests**:' "$PLUGIN_ROOT/skills/idd-implement/SKILL.md"
assert_output_grep "config-protocol documents the field" '### `project_tests` field' "$PLUGIN_ROOT/references/config-protocol.md"

print_summary "project-test"
