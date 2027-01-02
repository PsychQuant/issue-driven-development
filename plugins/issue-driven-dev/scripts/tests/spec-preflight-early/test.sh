#!/usr/bin/env bash
# spec-preflight-early — /idd-all learns in Phase 0 that idd-implement would stop at its spec preflight (#646, #501).
# Real git, a stand-in gh and a stand-in spectra, no network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup; trap 'git_fixture_cleanup' EXIT
W=$(git_fixture_mktemp) || exit 1
unset CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED IDD_SKIP_SPECTRA_UPDATE
S="$PLUGIN/scripts/spec-preflight-early.sh"

# gh: the permission, the comments and the body of an issue, from files of the scenario
mkdir -p "$W/bin" "$W/sp"
cat > "$W/bin/gh" <<'GH'
#!/usr/bin/env python3
import json, os, subprocess, sys
a, d = sys.argv[1:], os.environ["GHD"]
path = next((x for x in a if x.startswith("repos/")), "")
jq = a[a.index("--jq") + 1] if "--jq" in a else None
if "/comments" in path:
    f = os.path.join(d, "comments-" + path.split("/")[4])
elif "/issues/" in path:
    f = os.path.join(d, "issue-" + path.split("/")[4])
elif path.count("/") == 2:
    f = os.path.join(d, "repo")
else:
    f = ""
if not os.path.exists(f):
    sys.exit(1)
text = open(f).read()
if jq:
    text = subprocess.run(["jq", "-r", "-c", jq], input=text, capture_output=True, text=True).stdout
sys.stdout.write(text)
GH
printf '#!/bin/sh\necho ok\n' > "$W/sp/spectra"
python3 -c 'import os,sys; [os.chmod(p, 0o755) for p in sys.argv[1:]]' "$W/bin/gh" "$W/sp/spectra"
# a PATH without the machine's own spectra or spxa
CLEAN=""; IFS=:; for d in $PATH; do [ -e "$d/spectra" ] || [ -e "$d/spxa" ] || CLEAN="$CLEAN:$d"; done; unset IFS
mkdir -p "$W/tools"; for t in bash python3 jq git node npm; do p=$(type -P "$t") && ln -s "$p" "$W/tools/$t"; done
PATH_NO="$W/bin:$W/tools$CLEAN"; PATH_SP="$W/sp:$PATH_NO"

# The answers that depend on what spec-change.py can do come from a stand-in of it, in a copy of the plugin's scripts:
# it prints $PF and exits $PF_RC. INIT=1 gives it an init subcommand.
P="$W/plugin"; mkdir -p "$P/scripts"; cp -R "$PLUGIN/scripts/lib" "$P/scripts/lib"
for f in spec-preflight-early.sh latest-diagnosis.py claim-tree.sh idd-tree-lock.sh idd-clone.py git-ignore-block.sh; do cp "$PLUGIN/scripts/$f" "$P/scripts/"; done
says() { # status exit install [init]
  python3 - "$P/scripts/spec-change.py" "$@" <<'PY'
import json, sys
path, status, rc, install = sys.argv[1:5]
handlers = 'handlers = {"preflight": cmd_preflight, "init": cmd_init}' if len(sys.argv) > 5 else 'handlers = {"preflight": cmd_preflight}'
row = json.dumps({"status": status, "message": "run `spectra init` at its top level", **({"install": install} if install != "-" else {})})
open(path, "w").write(f"import sys\n# {handlers}\nprint({row!r})\nsys.exit({rc})\n")
PY
  S="$P/scripts/spec-preflight-early.sh"; }
real() { S="$PLUGIN/scripts/spec-preflight-early.sh"; }

new() { # write-access [openspec] → R, GHD
  R="$(git_fixture_mktemp)" || exit 1; git_fixture_init "$R" -b main; git -C "$R" config user.email d@example.test; git -C "$R" config user.name D
  [ -z "${2:-}" ] || { mkdir -p "$R/openspec/specs"; echo x > "$R/openspec/specs/x"; }
  echo a > "$R/a"; git -C "$R" add -A; git -C "$R" commit -qm a
  export GHD="$R.gh"; mkdir -p "$GHD"
  [ "$1" = unread ] || printf '{"permissions":{"admin":false,"maintain":false,"push":%s,"triage":false,"pull":true}}' "$1" > "$GHD/repo"
}
issue() { printf '%s' "$2" | jq -Rs '{body: .}' > "$GHD/issue-$1"; [ -z "${3:-}" ] && echo '[]' > "$GHD/comments-$1" \
  || printf '%s' "$3" | jq -Rs '[{body: ., author_association: "OWNER", user: {login: "o"}}]' > "$GHD/comments-$1"; }
ask() { # PATH interaction [issue…]
  local p="$1" i="$2"; shift 2; local args=(); for n in "$@"; do args+=(--issue "$n"); done
  OUT=$(PATH="$p" bash "$S" --cwd "$R" --repo o/r --interaction "$i" ${args[@]+"${args[@]}"} 2>"$W/err"); RC=$?
}
row() { assert_eq "$1: exit" "$2" "$RC"; assert_grep "$1: says" "→ Spec preflight: $3" "$OUT"; }
DIAG_M='## Diagnosis

### Type
meeting
'
DIAG_B='## Diagnosis

### Type
bug
'
# spectra-scenario: idd-pr-hitl-modes / a repository without a spec directory / what the spec preflight of Phase 0 does
new true yes; ask "$PATH_SP" unattended;         row "a spec directory" 0 "ready — go on"
new false;    ask "$PATH_SP" unattended;         row "no write access" 0 "third-party"
new unread;   ask "$PATH_SP" unattended;         row "the permission cannot be read" 0 "not known yet"
new true; issue 5 "a bug"; says init-openspec 1 -
ask "$PATH_SP" unattended 5;                     row "no spec directory, unattended" 3 "init-openspec — stop"
assert_grep "… names the command" 'init` at its top level' "$OUT"
assert_eq "… and nothing was written" "" "$(git -C "$R" status --porcelain)"
ask "$PATH_SP" attended 5;                       row "no spec directory, attended" 3 "init-openspec — stop here, or ask"
ask "$PATH_SP" unattended;                       row "no spec directory, no issue yet (from scratch)" 3 "init-openspec — stop"
OUT=$(PATH="$PATH_SP" bash "$S" --cwd "$R" --repo o/r --interaction unattended --queue yes 2>/dev/null); RC=$?
row "rest mode, before it knows its issues: a line, never a stop" 0 "init-openspec — go on; every issue is asked on its own"
issue 6 "x" "$DIAG_M"; ask "$PATH_SP" unattended 6; row "… its Diagnosis says meeting" 0 "init-openspec — go on, #6 is a meeting"
issue 7 $'## Type\n\nmeeting\n'; ask "$PATH_SP" unattended 7; row "… not diagnosed, its text says meeting" 0 "init-openspec — go on, #7 is a meeting"
issue 8 $'## Type: meeting\n' "$DIAG_B"; ask "$PATH_SP" unattended 8; row "… its text says meeting and its Diagnosis says bug" 3 "init-openspec — stop"
ask "$PATH_SP" unattended 5 6;                   row "a batch with a meeting" 0 "init-openspec — go on, #6"
says init-openspec 1 - init
for who in unattended attended; do ask "$PATH_SP" "$who" 5; row "no spec directory, and spec-change.py can make it, $who" 0 "init-openspec — go on"; done
says declined 0 -
for who in unattended attended; do ask "$PATH_SP" "$who" 5; row "the configuration says no spec, $who" 0 "declined"; done
says install-spectra 1 npm
ask "$PATH_SP" unattended 5;                     row "no Spectra, unattended" 3 "install-spectra — stop"
ask "$PATH_SP" attended 5;                       row "no Spectra, npm can install it, attended" 0 "install-spectra — go on"
says install-spectra 1 ""
ask "$PATH_SP" attended 5;                       row "no Spectra, and npm is no remedy, attended" 3 "install-spectra — stop here"
says later 0 -; ask "$PATH_SP" unattended 5;     row "a status this script does not know" 0 "not known yet"
real; new true yes; issue 5 "a bug"
ask "$PATH_NO" unattended 5;                     row "the real preflight, no Spectra, unattended" 3 "install-spectra — stop"
# #747: the run updates a command that prints no skill text before the implementation. This one is in no folder of npm, so the
# update leaves it alone: Phase 0 does not look, and goes on
mkdir -p "$W/old"; printf '#!/bin/sh\nexit 1\n' > "$W/old/spxa"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/old/spxa"
for who in unattended attended; do
  ask "$W/old:$PATH_NO" "$who" 5;                row "the real preflight, a command that is too old, $who" 0 "install-spectra — go on; the run updates the command before the implementation"
  assert_grep "… with the message of the preflight" "update Spectra: " "$OUT"; assert_eq "… in one line" 1 "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
  export IDD_SKIP_SPECTRA_UPDATE=1; ask "$W/old:$PATH_NO" "$who" 5; unset IDD_SKIP_SPECTRA_UPDATE
  row "… and updates are turned off, $who" 3 "install-spectra — stop"
done
git -C "$R" worktree add -q "$R.linked" -b side; R="$R.linked"
ask "$PATH_SP" unattended 5;                     row "a linked worktree" 3 "linked-worktree — stop"
assert_true "… it made nothing" "[ -z \"\$(git -C '$R' status --porcelain)\" ] && [ ! -e '${R%.linked}/.claude' ]"
ask "$PATH_SP" "" 5; assert_exit "a lost interaction is exit 2, not go on" 2 "$RC"
OUT=$(bash "$S" --cwd "$W/none" --repo o/r --interaction attended 2>/dev/null); assert_exit "a lost --cwd is exit 2" 2 $?

echo "spec-preflight-early: idd-all asks before it makes anything"
SK="$PLUGIN/skills/idd-all/SKILL.md"
python3 - "$SK" "$W/notice.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8').read()
open(sys.argv[2], 'w').write(next(b for b in re.findall(r'```bash\n(.*?)\n```', text, re.S) if b.startswith('# Resolved-tuple notice')) + '\n')
PY
says init-openspec 1 -
for sh in bash zsh; do
  new true; issue 5 "a bug"; shp=$(type -P "$sh"); nf=(); [ "$sh" = bash ] || nf=(-f)   # -f: no startup file puts the machine's own tools back on PATH
  OUT=$(PATH="$PATH_SP" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r N=5 PATH_AXIS=PR INTERACTION=unattended REASON=r "$shp" ${nf[@]+"${nf[@]}"} "$W/notice.sh" 2>&1); rc=$?
  assert_exit "$sh: the block stops" 3 "$rc"
  assert_grep "$sh: … with the reason" "→ Spec preflight: init-openspec — stop" "$OUT"
  assert_true "$sh: … and made no marker, no lock and no branch" "[ ! -e '$R/.claude' ] && [ \"\$(git -C '$R' branch | wc -l | tr -d ' ')\" = 1 ]"
  OUT=$(PATH="$PATH_SP" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r N=5 IN_CHAIN=1 PATH_AXIS=direct-commit INTERACTION=unattended REASON=r "$shp" ${nf[@]+"${nf[@]}"} "$W/notice.sh" 2>&1); rc=$?
  assert_exit "$sh: a run of a chain does not ask again" 0 "$rc"
done
for sh in bash zsh; do nf=(); [ "$sh" = bash ] || nf=(-f)
  new true
  OUT=$(PATH="$PATH_SP" CLAUDE_PLUGIN_ROOT="$P" CWD="$R" GITHUB_REPO=o/r REST_MODE=yes N= PATH_AXIS=PR INTERACTION=unattended REASON=r "$(type -P "$sh")" ${nf[@]+"${nf[@]}"} "$W/notice.sh" 2>&1); rc=$?
  assert_exit "$sh: rest mode is not stopped before its start" 0 "$rc"
done

# #880: a stop in a linked worktree gives the commands that go on from it
# spectra-scenario: idd-pr-hitl-modes / An agent starts the run in its own worktree / what the stop in a linked worktree prints
echo "spec-preflight-early: the way on from a linked worktree (#880)"
real; Q="$W/it's a"; mkdir -p "$Q"   # a path the shell has to have quoted
new true yes; issue 5 "a bug"; issue 12 "a bug"; git_fixture_init "$W/o.git" --bare -b main; git -C "$R" remote add origin "$W/o.git"; git -C "$R" push -q origin main
mv "$R" "$Q/main"; MAIN="$(git -C "$Q/main" rev-parse --show-toplevel)"; git -C "$MAIN" worktree add -q "$Q/wt" -b side; R="$(git -C "$Q/wt" rev-parse --show-toplevel)"
mkdir -p "$MAIN/.claude/.idd"; printf '{"ci":{"command":"true"}}' > "$MAIN/.claude/.idd/local.json"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o600)' "$MAIN/.claude/.idd/local.json"
made() { printf '%s\n' "$OUT" | sed -n 's/^→ Make a standalone clone: //p'; }      # the command, as printed
for who in unattended attended; do
  ask "$PATH_SP" "$who" 12 5; row "$who, a batch" 3 "linked-worktree — stop"
  assert_eq "$who: four lines, every one marked" "4 4" "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ') $(printf '%s\n' "$OUT" | grep -c '^→ ')"
  assert_grep "$who: one clone for the lowest number" " create 5 --repo-root " "$(made)"
  assert_grep "$who: how to run again" "the flags you used, and add: --cwd <the folder that command prints on its last line>" "$OUT"
done
assert_grep "it names the place" "It goes to $MAIN/.claude/worktrees/clone-5." "$OUT"
assert_true "… and made nothing itself" "[ ! -e \"\$MAIN/.claude/worktrees\" ] && [ ! -e \"\$R/.claude\" ]"
CMD="$(made)"; PLACE="$(printf '%s\n' "$OUT" | sed -n "s/.*or inside this worktree: \\(--dir .*clone-5'*\\) (it goes.*/\\1/p")"
AT="$(eval "$CMD $PLACE" 2>"$W/err" | tail -1)"
assert_eq "the command with its --dir, as printed, makes the clone in the worktree" "$R/.claude/worktrees/clone-5" "$AT"
assert_true "… the main folder got no clone" "[ ! -e \"\$MAIN/.claude/worktrees\" ]"
assert_true "… and git shows it in neither" "[ -z \"\$(git -C \"\$R\" status --porcelain)\" ] && [ -z \"\$(git -C \"\$MAIN\" status --porcelain -- .claude/worktrees)\" ]"
assert_true "… it has the settings of the main folder" "cmp -s \"\$MAIN/.claude/.idd/local.json\" \"\$AT/.claude/.idd/local.json\""
ask "$PATH_SP" unattended 5
assert_grep "… asked again, it names the clone that is there" "→ #5 has a clone already, at $AT: the command makes none" "$OUT"
assert_eq "… in as many lines, and with no other place" "4 0" "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ') $(printf '%s\n' "$OUT" | grep -c -e '--dir')"
assert_eq "… and the command prints that one" "$AT" "$(eval "$(made)" 2>/dev/null | tail -1)"
mv "$AT" "$AT.away"; ask "$PATH_SP" unattended 5; assert_grep "… and when it is not there now, it says so" "→ #5 had its clone at $AT, and it is not there now" "$OUT"; mv "$AT.away" "$AT"
assert_eq "… cleanup from the main folder takes it away" "removed $AT" "$(python3 "$PLUGIN/scripts/idd-clone.py" cleanup 5 --repo-root "$MAIN" 2>/dev/null)"
AT="$(eval "$CMD" 2>"$W/err" | tail -1)"
assert_eq "the command alone, as printed, makes it below the main folder" "$MAIN/.claude/worktrees/clone-5" "$AT"
ask "$PATH_SP" unattended 5; assert_grep "… and it is named from then on" "→ #5 has a clone already, at $AT:" "$OUT"
KEEP="$R"; R="$AT"; ask "$PATH_SP" unattended 5; row "the run started again with --cwd <the clone>" 0 "ready — go on"
R="$KEEP"; ask "$PATH_SP" unattended; row "from scratch" 3 "linked-worktree — stop"
assert_grep "… no number yet: file the issue first" "file the issue first with /idd-issue" "$OUT"
assert_grep "… and a place for the number" " create <N> --repo-root " "$(made)"
OUT=$(PATH="$PATH_SP" bash "$S" --cwd "$R" --repo o/r --interaction unattended --queue yes 2>/dev/null); RC=$?
row "rest mode before its queue" 0 "linked-worktree — go on"; assert_eq "… one line" 1 "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
git clone -q --bare "$W/o.git" "$W/bare.git"; git -C "$W/bare.git" worktree add -q "$W/ofbare" -b side main; R="$W/ofbare"; ask "$PATH_SP" unattended 5
row "a worktree of a bare repository" 3 "linked-worktree — stop"
assert_grep "… says that no command makes the clone" "Clone the repository by hand" "$OUT"; assert_eq "… and prints none" "" "$(made)"
mkdir -p "$W/plant"; echo 'open("ran", "w")' > "$W/plant/shlex.py"; R="$KEEP"
OUT=$(cd "$W/plant" && PATH="$PATH_SP" bash "$S" --cwd "$R" --repo o/r --interaction unattended --issue 5 2>/dev/null)
assert_true "no module of the current directory runs" "[ ! -e '$W/plant/ran' ] && [ -n \"\$(made)\" ]"
S="$P/scripts/spec-preflight-early.sh"; says init-openspec 1 -; new true; issue 5 "a bug"; ask "$PATH_SP" unattended 5
assert_eq "another stop prints one line, as before" 1 "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')"
assert_grep "idd-all copies the lines into its report and makes no clone itself" "unattended 的 run 自己不建 clone" "$(cat "$SK")"
CH="$(cat "$PLUGIN/skills/idd-all-chain/SKILL.md")"
assert_grep "the chain asks once, before its branch" 'scripts/spec-preflight-early.sh' "$CH"
echo "spec-preflight-early: a PATH without an absolute entry (PR #853 review)"
TR="$W/trapdir"; mkdir -p "$TR"
for c in bash jq python3 gh git; do printf '#!/bin/sh\necho ran >> "%s"\n' "$W/trap2.log" > "$TR/$c"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$TR/$c"; done
: > "$W/trap2.log"; BASH_BIN=$(type -P bash)
OUT=$(cd "$TR" && env -i HOME="$HOME" PATH="." "$BASH_BIN" "$PLUGIN/scripts/spec-preflight-early.sh" --cwd "$TR" --repo o/r --interaction attended 2>&1); RC=$?
assert_eq "nothing of the working directory ran" "" "$(cat "$W/trap2.log")"
assert_eq "… it stops (exit 3)" 3 "$RC"; assert_grep "… and says why" "PATH holds no absolute directory" "$OUT"
print_summary "spec-preflight-early"
