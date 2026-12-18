#!/usr/bin/env bash
# origin-repo — scripts/origin-repo.py (#494): which repository `origin` is,
# compared with the repository an issue lives in, and origin's own default branch.
#
# idd-close Step 1.55 and Step 1.57 fetch the default branch from origin; they
# took its name from `gh repo view <GITHUB_REPO>`, which can be another repository.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
OR="$PLUGIN/scripts/origin-repo.py"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1

echo "origin-repo: which repository origin is"

N=0
# is <repo> <url>... → OUT, RC: a clone whose origin has these fetch URLs, compared with <repo>
is() {
  local repo="$1" d u first=1; shift
  N=$((N + 1)); d="$WORK/c$N"; git_fixture_init "$d" -b main
  for u in "$@"; do
    if [ "$first" = 1 ]; then git -C "$d" remote add origin "$u"; first=0
    else git -C "$d" config --add remote.origin.url "$u"; fi
  done
  OUT=$(python3 -I "$OR" --cwd "$d" --repo "$repo" 2>"$WORK/err.txt"); RC=$?
}

# spec-example: idd-close-merge-completeness / which repository origin is
is o/r https://github.com/o/r.git
assert_eq "https URL of the same repository → same" same "$OUT"
assert_exit "...exit 0" 0 "$RC"
is o/r https://github.com/o/r
assert_eq "without .git → same" same "$OUT"
is o/r git@github.com:o/r.git
assert_eq "SCP-like address of the same repository → same" same "$OUT"
is o/r ssh://git@github.com/o/r.git
assert_eq "ssh URL of the same repository → same" same "$OUT"
is O/R https://github.com/o/r.git
assert_eq "letter case is not a difference → same" same "$OUT"
is github.com/o/r https://github.com/o/r.git
assert_eq "the repository given with its host → same" same "$OUT"
is o/r https://github.com/code/r.git
assert_eq "another owner → other, as host and name" "other github.com/code/r" "$OUT"
assert_exit "...exit 0" 0 "$RC"
is o/r https://github.com/o/other.git
assert_eq "another name → other" "other github.com/o/other" "$OUT"
is ghe.example.test/o/r https://github.com/o/r.git
assert_eq "the same name on another host than the one asked for → other" "other github.com/o/r" "$OUT"
is o/r https://ghe.example.test/o/r.git
assert_eq "a bare OWNER/REPO has no host: only the names are compared → same" same "$OUT"
is o/r https://user:secret-token@github.com/code/r.git
assert_eq "a URL with a credential → other, without the credential" "other github.com/code/r" "$OUT"
refute_grep "...the credential is not on stderr either" "secret-token" "$(cat "$WORK/err.txt")"
is o/r https://github.com/o/r.git https://github.com/code/r.git
assert_eq "two fetch URLs, one of them another repository → other" "other github.com/code/r" "$OUT"
is o/r "$WORK/somewhere/o/r.git"
assert_eq "a local path → unknown" unknown "$OUT"
is o/r https://example.test/a/b/c.git
assert_eq "a URL with more path parts → unknown" unknown "$OUT"
is o/r https://github.com/o/r.git "$WORK/somewhere/o/r.git"
assert_eq "one URL that reads and one that does not → unknown" unknown "$OUT"
N=$((N + 1)); git_fixture_init "$WORK/c$N" -b main
OUT=$(python3 -I "$OR" --cwd "$WORK/c$N" --repo o/r 2>/dev/null); RC=$?
assert_eq "no origin → unknown" unknown "$OUT"
assert_exit "...exit 0" 0 "$RC"

# under the test suite an absolute local path stands for github.com/<last two names>
N=$((N + 1)); git_fixture_init "$WORK/c$N" -b main; git -C "$WORK/c$N" remote add origin "$WORK/somewhere/o/r.git"
assert_eq "IDD_CLOSE_STAGE_TEST=1: a local path o/r.git, asked o/r → same" same "$(IDD_CLOSE_STAGE_TEST=1 python3 -I "$OR" --cwd "$WORK/c$N" --repo o/r 2>/dev/null)"
assert_eq "IDD_CLOSE_STAGE_TEST=1: a local path o/r.git, asked x/issues → other" "other github.com/o/r" "$(IDD_CLOSE_STAGE_TEST=1 python3 -I "$OR" --cwd "$WORK/c$N" --repo x/issues 2>/dev/null)"

echo "origin-repo: usage"
for args in "" "--cwd $WORK" "--repo o/r" "--cwd $WORK --repo" "--cwd $WORK --repo o/r --extra x" "--cwd $WORK --cwd $WORK --repo o/r" "--cwd $WORK/no-such-dir --repo o/r" "--cwd $WORK --repo not-a-repo"; do
  # shellcheck disable=SC2086
  OUT=$(python3 -I "$OR" $args 2>/dev/null); RC=$?
  assert_exit "usage error [$args] → exit 2" 2 "$RC"
  assert_eq   "...nothing on stdout" "" "$OUT"
done

echo "origin-repo: default-branch"
# spec-example: idd-close-merge-completeness / the default branch of origin
git_fixture_init "$WORK/remote.git" --bare -b trunk
D="$WORK/d1"; git_fixture_init "$D" -b trunk; git -C "$D" remote add origin "$WORK/remote.git"
echo x > "$D/x"; git -C "$D" add -A; git -C "$D" commit -q -m base; git -C "$D" push -q origin trunk
OUT=$(python3 -I "$OR" default-branch --cwd "$D" 2>/dev/null); RC=$?
assert_eq "origin's HEAD points at trunk → trunk" trunk "$OUT"
assert_exit "...exit 0" 0 "$RC"
git -C "$D" remote set-url origin "$WORK/no-such-remote.git"
OUT=$(python3 -I "$OR" default-branch --cwd "$D" 2>/dev/null); RC=$?
assert_exit "the remote does not answer → exit 1" 1 "$RC"
assert_eq "...nothing on stdout" "" "$OUT"
git -C "$D" remote remove origin
OUT=$(python3 -I "$OR" default-branch --cwd "$D" 2>/dev/null); RC=$?
assert_exit "no origin → exit 1" 1 "$RC"
git_fixture_init "$WORK/empty.git" --bare -b main
git -C "$D" remote add origin "$WORK/empty.git"
OUT=$(python3 -I "$OR" default-branch --cwd "$D" 2>/dev/null); RC=$?
assert_exit "a remote with no commit: HEAD is not a branch there yet → exit 1" 1 "$RC"
OUT=$(python3 -I "$OR" default-branch --cwd "$D" --repo o/r 2>/dev/null); RC=$?
assert_exit "default-branch takes no --repo → exit 2" 2 "$RC"

print_summary origin-repo
