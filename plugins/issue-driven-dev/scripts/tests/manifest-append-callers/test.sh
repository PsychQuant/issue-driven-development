#!/usr/bin/env bash
# manifest-append-callers — who writes the chain spawn manifest, and with what (#539).
#
# idd-close Step 3.6 called scripts/manifest-append.sh with spawned-by `idd-close`
# and spawn-kind `residue-followup`. Neither is a value the script accepts, so it
# exited 2 before it read the manifest; `2>/dev/null || true` hid that, and a
# comment called it "silent skip when chain context inactive". The call is gone:
# a residue follow-up is filed when an issue is closed, after the chain that
# could have queued it has stopped. This suite keeps the callers and the script's
# two closed lists together.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
MA="$PLUGIN/scripts/manifest-append.sh"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK=$(git_fixture_mktemp) || exit 1

echo "manifest-append-callers: the script's two closed lists"
# spec-example: idd-spawn-manifest / who may write the manifest
git_fixture_init "$WORK/repo" -b main
run_ma() { bash "$MA" "$WORK/repo" 7 "$1" "a step" "$2" false false "a title" 1 >"$WORK/out.txt" 2>"$WORK/err.txt"; }
run_ma idd-close residue-followup
assert_exit "spawned-by idd-close → exit 2 (not a spawning skill)" 2 $?
assert_grep "...and the message names the value" "invalid spawned-by: 'idd-close'" "$(cat "$WORK/err.txt")"
run_ma idd-implement residue-followup
assert_exit "spawn-kind residue-followup → exit 2 (not a spawn kind)" 2 $?
assert_grep "...and the message names the value" "invalid spawn-kind: 'residue-followup'" "$(cat "$WORK/err.txt")"
for by in idd-implement idd-verify idd-plan idd-diagnose; do
  run_ma "$by" sister-bug
  assert_exit "spawned-by $by, no manifest → exit 0 (no chain is running)" 0 $?
done
for kind in sister-bug follow-up-finding tangential sister-concern upstream-tracking; do
  run_ma idd-implement "$kind"
  assert_exit "spawn-kind $kind, no manifest → exit 0" 0 $?
done

echo "manifest-append-callers: the callers in the skills"
refute "idd-close does not call manifest-append.sh (#539)" grep -qE 'bash "[^"]*manifest-append\.sh"' "$PLUGIN/skills/idd-close/SKILL.md"
refute "...and has no step that hides an exit code behind 'silent skip when chain context inactive'" grep -qF 'silent skip when chain context inactive' "$PLUGIN/skills/idd-close/SKILL.md"
# Every literal call in a skill: its spawned-by is the skill it is written in, and its spawn-kind is one the
# script accepts. A call is the line that names the script and the two lines after it.
python3 -I - "$PLUGIN" > "$WORK/calls.txt" <<'PY'
import glob, os, re, sys
plugin = sys.argv[1]
script = open(os.path.join(plugin, "scripts", "manifest-append.sh"), encoding="utf-8").read()
kinds = re.search(r'case "\$SPAWN_KIND" in\n\s*([^)]+)\)', script).group(1).split("|")
bys = re.search(r'case "\$SPAWNED_BY" in\n\s*([^)]+)\)', script).group(1).split("|")
print("ENUM by=%s kinds=%s" % (",".join(bys), ",".join(kinds)))
for path in sorted(glob.glob(os.path.join(plugin, "skills", "*", "SKILL.md"))):
    skill = os.path.basename(os.path.dirname(path))
    lines = open(path, encoding="utf-8").read().split("\n")
    for i, line in enumerate(lines):
        if not re.search(r'bash "[^"]*manifest-append\.sh"', line):
            continue
        args = re.findall(r'"([^"]*)"', " ".join(lines[i:i + 3]))[1:]      # after the script's own path
        by, kind = (args + ["", "", "", "", ""])[2], (args + ["", "", "", "", ""])[4]
        # idd-diagnose files two kinds, so the kind is the one the caller sets; unset it is refused by the script
        # the follow-up issues of a verify report are filed by Phase 4 of idd-all, as the finding of idd-verify (#457)
        ok = (by == skill or (skill, by) == ("idd-all", "idd-verify")) and by in bys and (kind in kinds or (skill == "idd-diagnose" and kind == "${SPAWN_KIND:-}"))
        print("%s %s spawned-by=%s spawn-kind=%s" % ("OK" if ok else "BAD", skill, by, kind))
        # the whole command: its continued lines joined (#812)
        j = i
        while lines[j].rstrip().endswith("\\") and j + 1 < len(lines):
            j += 1
        whole = " ".join(lines[i:j + 1])
        if re.search(r"2>\s*/dev/null|\|\|\s*(true|:)(\s|$)|&>\s*/dev/null|2>&1", whole):
            print("HIDES %s: %s" % (skill, whole))
        elif "exit $?" not in whole:
            print("SILENT %s: %s" % (skill, whole))
PY
assert_grep "the script's lists were read" "ENUM by=idd-implement,idd-verify,idd-plan,idd-diagnose kinds=sister-bug,follow-up-finding,tangential,sister-concern,upstream-tracking" "$(cat "$WORK/calls.txt")"
require "at least one skill has a literal call to check" grep -q '^OK ' "$WORK/calls.txt"
for sk in idd-implement idd-plan idd-diagnose; do assert_grep "$sk has a literal call the suite can read (#812)" "OK $sk " "$(cat "$WORK/calls.txt")"; done
refute_grep "no literal call hides stderr or the exit code (#812)" "HIDES " "$(cat "$WORK/calls.txt")"
refute_grep "every literal call prints the exit code of a failure (#812)" "SILENT " "$(cat "$WORK/calls.txt")"
refute_grep "no literal call passes a value outside the script's lists, or another skill's name" "BAD " "$(cat "$WORK/calls.txt")"

# The blocks as written (#812): a failure prints one line and the step goes on; no manifest prints nothing.
# spec-example: idd-spawn-manifest / a failed append is reported
for sk in idd-implement idd-plan idd-diagnose; do
  awk '/^ *```bash/ { f = 1; buf = ""; next } f && /^ *```/ { if (index(buf, "manifest-append.sh")) { printf "%s", buf; exit } f = 0 } f { buf = buf $0 "\n" }' \
    "$PLUGIN/skills/$sk/SKILL.md" > "$WORK/$sk.sh"
  call() { # same-file value -> RC, err.txt
    SPAWN_KIND=upstream-tracking REPO_ROOT="$WORK/repo" NEW_ISSUE=7 NNN=1 item_same_file="$1" item_same_skill=true item_title="a title" CLAUDE_PLUGIN_ROOT="$PLUGIN" \
      bash -c '. "$0"; echo after' "$WORK/$sk.sh" > "$WORK/out.txt" 2> "$WORK/err.txt"; RC=$?
  }
  call true
  assert_eq "$sk: no manifest: nothing printed, the step goes on" "0|after|" "$RC|$(cat "$WORK/out.txt")|$(cat "$WORK/err.txt")"
  call maybe
  assert_eq "$sk: a value the script refuses: the step goes on" "0|after" "$RC|$(cat "$WORK/out.txt")"
  assert_grep "$sk: ...the script's message is shown" "same-file must be 'true' or 'false'" "$(cat "$WORK/err.txt")"
  assert_grep "$sk: ...with one line that has the exit code" "#7 was not recorded (manifest-append.sh exit 2" "$(cat "$WORK/err.txt")"
done

# idd-diagnose records the kind that was chosen, and none when none was
mkdir -p "$WORK/fake/scripts"; printf 'printf "%%s\\n" "$@" > "$GOT"\n' > "$WORK/fake/scripts/manifest-append.sh"
kind_sent() { # SPAWN_KIND value -> the fifth argument the script was given
  SPAWN_KIND="$1" GOT="$WORK/got" REPO_ROOT=r NEW_ISSUE=7 NNN=1 item_same_file=true item_same_skill=true item_title="a title" CLAUDE_PLUGIN_ROOT="$WORK/fake" bash "$WORK/idd-diagnose.sh"
  sed -n 5p "$WORK/got"
}
# spec-example: idd-spawn-manifest / the kind idd-diagnose records
for k in sister-concern upstream-tracking ''; do assert_eq "idd-diagnose passes the kind that was chosen ('$k')" "$k" "$(kind_sent "$k")"; done

echo "manifest-append-callers: what an append writes"
M="$WORK/repo/.claude/.idd/state/chain-spawned-issues.json"; mkdir -p "${M%/*}"
manifest() { printf '{"schema_version": %s, "session_id": "s", "root_issues": [28], "traversal": "dfs", "in_flight": 34, "spawned": []}\n' "$1" > "$M"; }
add() { bash "$MA" "$WORK/repo" "$@" > /dev/null 2> "$WORK/err.txt"; RC=$?; }
# spectra-scenario: idd-spawn-manifest / an issue the chain runs files another one
manifest 2; add 41 idd-implement "Step 5.7" sister-bug true false "a \"title\"" 34
assert_eq "filed by the issue in flight: recorded under the root, every field" '0 [41,"idd-implement","Step 5.7","sister-bug",true,false,28,"a \"title\""]' \
  "$RC $(jq -c '.spawned[0] | [.issue_number, .spawned_by, .spawn_step, .spawn_kind, .same_file_as_root, .same_skill_as_root, .root_id, .title]' "$M")"
require "... filed_at is a UTC time" bash -c 'jq -r ".spawned[0].filed_at" "$1" | grep -qE "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$"' _ "$M"
add 42 idd-verify "Phase 4" follow-up-finding false false t 28; assert_eq "the next one is added behind it" "[41,42]" "$(jq -c '[.spawned[].issue_number]' "$M")"
# spectra-scenario: idd-spawn-manifest / write completes atomically
INODE=$(stat -c %i "$M" 2>/dev/null || stat -f %i "$M"); exec 8< "$M"   # a reader that opened the old file goes on with all of it
add 43 idd-plan "Step 2.5" tangential false false t 28
assert_eq "a reader of the old file sees all of it, a new one all of the new one" "2 3" "$(jq '.spawned | length' <&8) $(jq '.spawned | length' "$M")"; exec 8<&-
refute "... because another file took its place" test "$INODE" = "$(stat -c %i "$M" 2>/dev/null || stat -f %i "$M")"
assert_eq "... and no temporary file is left" chain-spawned-issues.json "$(ls "${M%/*}")"
# spectra-scenario: idd-spawn-manifest / helper rejects eight-argument invocation under v2
add 44 idd-verify "Phase 4" follow-up-finding false false t; assert_eq "eight arguments: refused, nothing added" "2 3" "$RC $(jq '.spawned | length' "$M")"
# spectra-scenario: idd-spawn-manifest / v1 manifest on disk causes fail-fast
manifest 1; cp "$M" "$WORK/v1"; add 44 idd-verify "Phase 4" follow-up-finding false false t 28
assert_exit "a manifest of schema 1 is refused" 1 "$RC"; require "... and stays as it was" cmp -s "$WORK/v1" "$M"
assert_grep "... both versions are named" "Expected: 2" "$(cat "$WORK/err.txt")"; assert_grep "... and the one that is there" "Actual: 1" "$(tr -s ' ' < "$WORK/err.txt")"

echo "manifest-append-callers: the reference says the same"
REF="$PLUGIN/references/spawn-manifest.md"
assert_grep "references/spawn-manifest.md says idd-close does not write the manifest" 'idd-close` does not write the manifest' "$(cat "$REF")"

print_summary manifest-append-callers
