#!/usr/bin/env bash
# test.sh — #628: the baseline tag goes on the commit the remote default branch
# points to, so pushing the tag uploads no commit the remote does not have.
#
# The block under test is the fenced bash block of idd-issue Step 3.6 that
# starts with `BASELINE_FMT=`. It is cut out of SKILL.md and run as written,
# in bash and (when installed) in zsh, inside a real clone with a real bare
# remote. `gh` is a stub that answers the default branch name.
#
# Since #645 the block takes this git path only when the clone's origin names the
# repository of the issue (o/r here). So origin is written as
# https://github.com/o/r.git and a `url.<path>.insteadOf` sends git to the bare
# repository. The other path (another repository, no clone) is baseline-tag-target.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$HERE/../../.."
SKILL="$PLUGIN_ROOT/skills/idd-issue/SKILL.md"
PROTOCOL="$PLUGIN_ROOT/references/config-protocol.md"
README="$PLUGIN_ROOT/README.md"

HELPERS="$HERE/../../lib/assert-helpers.sh"
[ -f "$HELPERS" ] || { echo "✗ missing $HELPERS — cannot run suite" >&2; exit 1; }
. "$HELPERS"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

TMP="$(git_fixture_mktemp)" || exit 1

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

# ── cut the block out of SKILL.md ──
BLOCK="$TMP/block.sh"
awk '
    /^```bash[[:space:]]*$/ { infence = 1; buf = ""; hit = 0; next }
    infence && /^```[[:space:]]*$/ { if (hit) { printf "%s", buf; found = 1; exit } infence = 0; next }
    infence { if ($0 ~ /^BASELINE_FMT=/) hit = 1; buf = buf $0 "\n" }
    END { exit found ? 0 : 1 }
' "$SKILL" > "$BLOCK"
assert_eq "the Step 3.6 block is found in idd-issue SKILL.md" 0 "$?"
require "the block tags and pushes" grep -q 'git push "$PUSH_REMOTE" "$TAG"' "$BLOCK"

mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# only `gh api repos/<repo> --jq .default_branch` is expected (#806)
case "$*" in
    *'--jq .default_branch'*) printf '%s\n' "${STUB_DEFAULT_BRANCH-main}" ;;
    *) echo "unexpected gh call: $*" >&2; exit 1 ;;
esac
STUB
chmod +x "$TMP/bin/gh"

# new_fixture <name>: bare remote with one commit on main, and a clone of it
new_fixture() {
    F="$TMP/$1"; mkdir -p "$F"
    git_fixture_init "$F/remote.git" --bare -b main
    git clone -q "$F/remote.git" "$F/clone" 2>/dev/null
    ( cd "$F/clone" && git checkout -q -b main 2>/dev/null; echo base > f && git add f && git commit -q -m base && git push -q origin main )
    point_origin "$F/remote.git"
    REMOTE="$F/remote.git"; CLONE="$F/clone"
    BASE=$(git -C "$CLONE" rev-parse HEAD)
    printf '{}\n' > "$F/config.json"; CONFIG="$F/config.json"
}

# point_origin <bare repository>: origin stays the GitHub URL of o/r and git reaches that bare repository for it
point_origin() {
    git -C "$F/clone" config --unset-all "url.${ORIGIN_AT:-none}.insteadOf" 2>/dev/null
    ORIGIN_AT="$1"
    git -C "$F/clone" config "url.$1.insteadOf" "https://github.com/o/r.git"
    git -C "$F/clone" remote set-url origin "https://github.com/o/r.git"
}

# has_commit <repo> <sha>: true when the repository holds that commit
has_commit() { git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null; }

# run_block <shell> <number> : runs the block in $CLONE, output to $OUT
run_block() {
    OUT="$TMP/out.$$.$RANDOM"
    local f=""; [ "$1" = zsh ] && f=-f   # zsh -f: without it zsh reads ~/.zshenv, which can put the real gh before the stub
    ( cd "$CLONE" && PATH="$TMP/bin:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" CONFIG_PATH="$CONFIG" NUMBER="$2" GITHUB_REPO=o/r "$1" $f "$BLOCK" ) > "$OUT" 2>&1
    RC=$?
}

SHELLS="bash"
command -v zsh >/dev/null 2>&1 && SHELLS="bash zsh"

for SH in $SHELLS; do
    # ── 1. The case in the issue: the local branch is ahead of the remote ──
    new_fixture "ahead-$SH"
    ( cd "$CLONE" && echo a > a && git add a && git commit -q -m "local only 1" && echo b > b && git add b && git commit -q -m "local only 2" )
    LOCAL_HEAD=$(git -C "$CLONE" rev-parse HEAD)
    run_block "$SH" 42
    assert_eq "[$SH] ahead: the block ends without an error status" 0 "$RC"
    assert_eq "[$SH] ahead: the remote has the tag on the remote's commit" "$BASE" "$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-42-baseline^{commit}' 2>/dev/null)"
    assert_eq "[$SH] ahead: the local tag is on the same commit" "$BASE" "$(git -C "$CLONE" rev-parse -q --verify 'refs/tags/idd-42-baseline^{commit}' 2>/dev/null)"
    refute "[$SH] ahead: the unpushed head commit did not reach the remote" has_commit "$REMOTE" "$LOCAL_HEAD"
    assert_eq "[$SH] ahead: the remote branch did not move" "$BASE" "$(git -C "$REMOTE" rev-parse refs/heads/main)"
    assert_output_grep "[$SH] ahead: the output says how far ahead the local branch is" "local main is 2 commit(s) ahead of origin/main" "$OUT"
    assert_output_grep "[$SH] ahead: the output names the tagged commit" "$BASE" "$OUT"

    # idempotent: a second run keeps the tag and says so
    run_block "$SH" 42
    assert_output_grep "[$SH] second run: skipped as existing" "idd-42-baseline already exists" "$OUT"
    assert_eq "[$SH] second run: the tag did not move" "$BASE" "$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-42-baseline^{commit}' 2>/dev/null)"

    # ── 2. In step with the remote: no "ahead" line ──
    new_fixture "even-$SH"
    run_block "$SH" 7
    assert_eq "[$SH] even: tag on the shared commit" "$BASE" "$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-7-baseline^{commit}' 2>/dev/null)"
    refute_output_grep "[$SH] even: no ahead line" "ahead of" "$OUT"

    # ── 3. The remote moved since the last fetch: the tag is on what the remote has NOW ──
    new_fixture "moved-$SH"
    git clone -q "$REMOTE" "$F/other" 2>/dev/null
    ( cd "$F/other" && echo n > n && git add n && git commit -q -m "pushed by someone else" && git push -q origin main )
    NEWER=$(git -C "$F/other" rev-parse HEAD)
    run_block "$SH" 8
    assert_eq "[$SH] moved: tag on the remote's current commit, not the stale one" "$NEWER" "$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-8-baseline^{commit}' 2>/dev/null)"
    refute_output_grep "[$SH] moved: a local branch that is behind prints no ahead line" "ahead of" "$OUT"

    # ── 4. Diverged: local commits the remote lacks, remote commits the clone lacks ──
    new_fixture "diverged-$SH"
    git clone -q "$REMOTE" "$F/other" 2>/dev/null
    ( cd "$F/other" && echo n > n && git add n && git commit -q -m "theirs" && git push -q origin main )
    NEWER=$(git -C "$F/other" rev-parse HEAD)
    ( cd "$CLONE" && echo mine > m && git add m && git commit -q -m "mine, not pushed" )
    LOCAL_HEAD=$(git -C "$CLONE" rev-parse HEAD)
    run_block "$SH" 9
    assert_eq "[$SH] diverged: tag on the remote's commit" "$NEWER" "$(git -C "$REMOTE" rev-parse -q --verify 'refs/tags/idd-9-baseline^{commit}' 2>/dev/null)"
    refute "[$SH] diverged: the local commit did not reach the remote" has_commit "$REMOTE" "$LOCAL_HEAD"
    assert_output_grep "[$SH] diverged: one local commit is reported" "local main is 1 commit(s) ahead" "$OUT"

    # ── 5. The remote cannot be read: no tag at all, and no fallback to the local head ──
    new_fixture "offline-$SH"
    ( cd "$CLONE" && echo a > a && git add a && git commit -q -m "local only" ) && point_origin "$F/gone.git"
    run_block "$SH" 10
    assert_eq "[$SH] unreachable remote: the block still ends without an error status" 0 "$RC"
    refute "[$SH] unreachable remote: no local tag was made" git -C "$CLONE" rev-parse -q --verify refs/tags/idd-10-baseline
    assert_output_grep "[$SH] unreachable remote: says no tag was made" "no tag (graceful-skip, continuing)" "$OUT"

    # ── 6. The default branch does not exist on the remote ──
    new_fixture "nobranch-$SH"
    STUB_DEFAULT_BRANCH=trunk run_block "$SH" 11
    refute "[$SH] branch missing on the remote: no tag" git -C "$CLONE" rev-parse -q --verify refs/tags/idd-11-baseline
    assert_output_grep "[$SH] branch missing on the remote: says which ref it could not read" "could not read origin/trunk" "$OUT"

    # ── 7. The default branch name could not be resolved (empty) ──
    new_fixture "empty-$SH"
    STUB_DEFAULT_BRANCH="" run_block "$SH" 12
    refute "[$SH] empty branch name: no tag" git -C "$CLONE" rev-parse -q --verify refs/tags/idd-12-baseline
    refute "[$SH] empty branch name: nothing pushed" git -C "$REMOTE" rev-parse -q --verify refs/tags/idd-12-baseline

    # ── 8. A configured remote and format are honoured ──
    new_fixture "config-$SH"
    git_fixture_init "$F/fork.git" --bare -b main
    ( cd "$CLONE" && git remote add mine "$F/fork.git" && git push -q mine main && echo a > a && git add a && git commit -q -m "local only" )
    LOCAL_HEAD=$(git -C "$CLONE" rev-parse HEAD)
    printf '{"auto_tag": {"push_remote": "mine", "baseline_format": "start-{N}"}}\n' > "$CONFIG"
    run_block "$SH" 13
    assert_eq "[$SH] configured remote: tag pushed there, on its commit" "$BASE" "$(git -C "$F/fork.git" rev-parse -q --verify 'refs/tags/start-13^{commit}' 2>/dev/null)"
    refute "[$SH] configured remote: nothing pushed to origin" git -C "$REMOTE" rev-parse -q --verify refs/tags/start-13
    refute "[$SH] configured remote: the unpushed commit did not reach it" has_commit "$F/fork.git" "$LOCAL_HEAD"

    # ── 9. The push is refused: the block still ends cleanly and says so ──
    new_fixture "refused-$SH"
    printf '#!/bin/sh\nexit 1\n' > "$REMOTE/hooks/pre-receive"; chmod +x "$REMOTE/hooks/pre-receive"
    run_block "$SH" 14
    assert_eq "[$SH] refused push: ends without an error status" 0 "$RC"
    assert_output_grep "[$SH] refused push: graceful-skip line" "git tag/push failed" "$OUT"
    refute "[$SH] refused push: the remote has no tag" git -C "$REMOTE" rev-parse -q --verify refs/tags/idd-14-baseline
done

# ── The prose says the same thing in the three places that state it ──
S="$(cat "$SKILL" 2>/dev/null || echo "")"
refute_grep "idd-issue: no line says the baseline is the local head" "baseline = the LOCAL default-branch HEAD" "$S"
refute_grep "idd-issue: the block no longer tags the local branch name" 'git tag "$TAG" "$DEFAULT_BRANCH"' "$S"
assert_grep "idd-issue: Step 0 task names the remote commit" "at the commit the remote default branch points to (fetched; never the local HEAD, #628)" "$S"
assert_grep "idd-issue: the reason is written down" "為什麼打在遠端的 commit，不打在本機 HEAD（#628）" "$S"
assert_output_grep "config-protocol: baseline_format says the remote commit" "never the local HEAD, so pushing the tag uploads no unpushed commit" "$PROTOCOL"
refute_output_grep "config-protocol: no longer says local default-branch HEAD" "on the local default-branch HEAD" "$PROTOCOL"
assert_output_grep "README: the baseline is the remote's commit" "on the commit the default branch points to on the remote" "$README"

print_summary "baseline-tag-remote-head"
