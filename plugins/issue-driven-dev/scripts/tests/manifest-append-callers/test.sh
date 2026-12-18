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
        ok = by == skill and by in bys and kind in kinds
        print("%s %s spawned-by=%s spawn-kind=%s" % ("OK" if ok else "BAD", skill, by, kind))
PY
assert_grep "the script's lists were read" "ENUM by=idd-implement,idd-verify,idd-plan,idd-diagnose kinds=sister-bug,follow-up-finding,tangential,sister-concern,upstream-tracking" "$(cat "$WORK/calls.txt")"
require "at least one skill has a literal call to check" grep -q '^OK ' "$WORK/calls.txt"
refute_grep "no literal call passes a value outside the script's lists, or another skill's name" "BAD " "$(cat "$WORK/calls.txt")"

echo "manifest-append-callers: the reference says the same"
REF="$PLUGIN/references/spawn-manifest.md"
assert_grep "references/spawn-manifest.md says idd-close does not write the manifest" 'idd-close` does not write the manifest' "$(cat "$REF")"

print_summary manifest-append-callers
