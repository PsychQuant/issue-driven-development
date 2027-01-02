#!/usr/bin/env bash
# spectra-install suite (#742) — when Spectra's command is missing, the spec preflight
# (scripts/spec-change.py preflight) names why it cannot be installed here, or offers the
# npm package `@kaochenlong/spxa`; the contract's step 1 checks the status against the exit
# code and, in an attended run, installs `spxa` with one npm command after the person agrees.
# Every bash block that calls Spectra takes `spxa` when `spectra` is not on PATH.
#
# No network and no real npm: `node`, `npm`, `spectra` and `spxa` are stand-ins written here,
# and every run of a block gets a PATH made of those stand-ins and a few system tools.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version (#744)
git_fixture_setup
unset CLAUDE_CODE_REMOTE   # set in a cloud session: the preflight then says more (#747)
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REF="$PLUGIN/references/spec-wrapper.md"
CLOUD_REF="$PLUGIN/references/claude-code-remote-tools.md"
ALL="$PLUGIN/skills/idd-all/SKILL.md"
IMPL="$PLUGIN/skills/idd-implement/SKILL.md"
PLAN="$PLUGIN/skills/idd-plan/SKILL.md"
PY=$(command -v python3)
W=$(git_fixture_mktemp) || exit 1
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$W")" || exit 1
SC="$RUN_ROOT/scripts/spec-change.py"
NPM_CMD='npm install -g @kaochenlong/spxa@latest'

field() { # key — a field of the JSON line on stdin, or <none>
  "$PY" -c 'import json,sys
try:
    d = json.loads(sys.stdin.read())
except Exception:
    print("<not-json>"); sys.exit(0)
v = d.get(sys.argv[1], "<none>") if isinstance(d, dict) else "<none>"
print(v if isinstance(v, str) else json.dumps(v))' "$1"
}

# ── stand-ins ───────────────────────────────────────────────────────────────
mkdir -p "$W/sys" "$W/node" "$W/npm" "$W/spxa" "$W/spectra" "$W/apps-with/Spectra.app" "$W/apps-without"
for t in git jq python3 bash env cat dirname mkdir date rm basename grep head mktemp tr wc sed cut; do ln -s "$(command -v "$t")" "$W/sys/$t"; done
printf '#!/bin/sh\nprintf "%%s\\n" "$FAKE_NODE_OUT"\n' > "$W/node/node"
printf '#!/bin/sh\n[ -n "${NPM_LOG:-}" ] && echo "npm $*" >> "$NPM_LOG"\n[ -n "${NPM_PUT:-}" ] && { printf "#!/bin/sh\\necho text\\n" > "$NPM_PUT/spxa"; /bin/chmod +x "$NPM_PUT/spxa"; }\nexit "${NPM_RC:-0}"\n' > "$W/npm/npm"
# spxa/spectra: `list --json`, `list --parked --json` and `unpark` as Spectra answers them; each call is logged.
for name in spxa spectra; do
  cat > "$W/$name/$name" <<'SH'
#!/bin/sh
[ -n "${CALL_LOG:-}" ] && echo "$(basename "$0") $*" >> "$CALL_LOG"
case "$1 $2" in
  "list --json") printf '{"changes": []}' ;;
  "list --parked") printf '{"parked": [%s]}' "${FAKE_PARKED:-}" ;;
  "unpark "*) echo "$2" >> "$UNPARK_LOG" ;;
  "init "*|"init") exit 0 ;;
  "archive "*) exit 0 ;;
  "instructions --skill") echo text ;;   # the preflight asks for the text of three skills (#648)
  *) exit 1 ;;
esac
SH
done
mkdir -p "$W/node-bytes"; printf '#!/bin/sh\nprintf "\\377\\376v22.14.0\\n"\n' > "$W/node-bytes/node"
chmod +x "$W/node/node" "$W/npm/npm" "$W/spxa/spxa" "$W/spectra/spectra" "$W/node-bytes/node"

REPO_SPEC="$W/repo-spec"; git_fixture_init "$REPO_SPEC" -b main; mkdir -p "$REPO_SPEC/openspec/specs"
REPO_BARE="$W/repo-bare"; git_fixture_init "$REPO_BARE" -b main

# pf PATH-dirs platform appdir [repo] [can-write] → OUT, RC  (PATH dirs separated by ':', relative to $W)
pf() {
  local p="" d; for d in $(printf '%s' "$1" | tr ':' ' '); do p="$p${p:+:}$W/$d"; done
  OUT=$(env PATH="$p" "$PY" "$SC" preflight --cwd "${4:-$REPO_SPEC}" --can-write "${5:-yes}" \
        ${2:+--platform "$2"} ${3:+--appdir "$3"} 2>"$W/err"); RC=$?
}

# ── the preflight finds spxa ────────────────────────────────────────────────
echo "spectra-install: the preflight counts spxa as Spectra"
# spec-example: spec-on-every-issue / preflight by write access and Spectra state
pf sys:spxa darwin-arm64 "$W/apps-without"
assert_eq "spxa only, spec directory present → ready" ready "$(printf '%s' "$OUT" | field status)"
assert_exit "… exit 0" 0 "$RC"
pf sys:spxa darwin-arm64 "$W/apps-without" "$REPO_BARE"
assert_eq "spxa only, no spec directory → init-openspec" init-openspec "$(printf '%s' "$OUT" | field status)"
assert_exit "… exit 1" 1 "$RC"
assert_grep "… the message names spxa init" "spxa init" "$(printf '%s' "$OUT" | field message)"
pf sys:spectra darwin-arm64 "$W/apps-without" "$REPO_BARE"
assert_grep "spectra on PATH, no spec directory → the message names spectra init" "spectra init" "$(printf '%s' "$OUT" | field message)"
pf sys darwin-arm64 "$W/apps-with" "$REPO_BARE" no
assert_eq "cannot write, nothing installed, desktop app present → third-party" third-party "$(printf '%s' "$OUT" | field status)"
assert_exit "… exit 0" 0 "$RC"
assert_eq "… and no install offered" "<none>" "$(printf '%s' "$OUT" | field install)"

# ── why it cannot be installed ──────────────────────────────────────────────
echo "spectra-install: install-spectra names its cause"
NAMES_ISSUE='#[0-9]|/issues/|GH-[0-9]|[Ii]ssue [0-9]'
# spectra-scenario: spec-on-every-issue / A Linux machine with Node.js and npm / why Spectra cannot be installed here
cause() { # label PATH-dirs platform app(yes|no) node-out install contains... -- not-contains...
  local label="$1" dirs="$2" plat="$3" app="$W/apps-without" node="$5" want="$6"
  [ "$4" = yes ] && app="$W/apps-with"
  shift 6
  local p="" d; for d in $(printf '%s' "$dirs" | tr ':' ' '); do p="$p${p:+:}$W/$d"; done
  OUT=$(env PATH="$p" FAKE_NODE_OUT="$node" \
        "$PY" "$SC" preflight --cwd "$REPO_SPEC" --can-write yes --platform "$plat" --appdir "$app" 2>"$W/err"); RC=$?
  local msg; msg=$(printf '%s' "$OUT" | field message)
  assert_eq "$label — install-spectra" install-spectra "$(printf '%s' "$OUT" | field status)"
  assert_exit "$label — exit 1" 1 "$RC"
  assert_eq "$label — one JSON line" 1 "$(printf '%s\n' "$OUT" | grep -c .)"
  assert_eq "$label — install is '$want'" "$want" "$(printf '%s' "$OUT" | field install)"
  assert_eq "$label — the message begins with 'install Spectra'" "install Spectra" "$(printf '%s' "$msg" | cut -c1-15)"
  refute_grep_re "$label — the message names no issue (#745)" "$NAMES_ISSUE" "$msg"
  local mode=in n
  for n in "$@"; do
    if [ "$n" = -- ]; then mode=out; continue; fi
    if [ "$mode" = in ]; then assert_grep "$label — names '$n'" "$n" "$msg"; else refute_grep "$label — does not name '$n'" "$n" "$msg"; fi
  done
}
cause "macOS, desktop app, no spxa" sys:node:npm darwin-arm64 yes v22.14.0 "" \
  "Spectra.app/Contents/MacOS/spectra" "ln -s" -- "npm install"
cause "macOS, desktop app and spxa" sys:node:npm:spxa darwin-arm64 yes v22.14.0 "" \
  "Spectra.app/Contents/MacOS/spectra" -- "npm install"
cause "macOS, installable" sys:node:npm darwin-arm64 no v22.14.0 npm \
  "$NPM_CMD" "LICENSE" "brew install --cask spectra-app" "unattended"
cause "Linux, installable, an app directory is not looked at" sys:node:npm linux-x64 yes v24.1.0 npm \
  "$NPM_CMD" -- "brew"
cause "Linux, no node" sys:npm linux-x64 no v22.14.0 "" \
  "Node.js 22.14" -- "brew" "npm install -g"
cause "Linux, node too old" sys:node:npm linux-arm64 no v22.13.9 "" \
  "22.13.9" "22.14" -- "brew"
cause "Linux, node prints no version" sys:node:npm linux-x64 no abc "" \
  "did not print a version" -- "brew"
cause "Linux, node prints bytes that are not text (fix1)" sys:node-bytes:npm linux-x64 no ignored "" \
  "did not print a version" -- "brew"
cause "Linux, no npm" sys:node linux-x64 no v22.14.0 "" \
  '`npm` is not on PATH' -- "brew"
cause "Windows" sys:node:npm windows-x64 no v22.14.0 "" \
  "does not install it on Windows" "$NPM_CMD" -- "brew" "yet"
# The whole message: a promise to install there later can be worded in many ways (#745).
assert_eq "Windows — the whole message" "install Spectra: IDD does not install it on Windows; install it yourself (\`$NPM_CMD\`) and run the wrapper again; the spec change is not optional in a repository you can write to" \
  "$(printf '%s' "$OUT" | field message)"
cause "a processor without a build" sys:node:npm linux-riscv64 no v22.14.0 "" \
  "no build for this platform" -- "brew"
# A cloud session is thrown away with what was installed in it, so "run that command yourself" is no way out there. Who
# accepts the licence puts the command into the setup script of their own environment; IDD only says where (#747).
# spectra-scenario: spec-on-every-issue / A cloud session in which npm can install it / what the message adds in a cloud session
LOCAL_MESSAGE="install Spectra: its command is not on PATH. In an attended run IDD asks once and then runs \`$NPM_CMD\`; installing it accepts Spectra's licence (https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE). An unattended run does not install it: run that command yourself and run the wrapper again"
OPTIONAL="; the spec change is not optional in a repository you can write to"
preflight_in() { # <value of CLAUDE_CODE_REMOTE, or unset> <PATH-dirs> <node-out> → MESSAGE, and OFFER with its `install`
  local p="" d out; for d in $(printf '%s' "$2" | tr ':' ' '); do p="$p${p:+:}$W/$d"; done
  out=$( [ "$1" = unset ] || export CLAUDE_CODE_REMOTE="$1"
         PATH="$p" FAKE_NODE_OUT="$3" "$PY" "$SC" preflight --cwd "$REPO_SPEC" --can-write yes --platform linux-x64 --appdir "$W/apps-without" 2>"$W/err")
  MESSAGE=$(printf '%s' "$out" | field message); OFFER=$(printf '%s' "$out" | field install)
}
for remote in unset 1 TRUE; do
  preflight_in "$remote" sys:node:npm v22.14.0
  assert_eq "CLAUDE_CODE_REMOTE $remote: not a cloud session, and the message is the one it was" "npm $LOCAL_MESSAGE$OPTIONAL" "$OFFER $MESSAGE"
done
preflight_in true sys:node:npm v22.14.0
assert_eq "in a cloud session npm is offered as well" npm "$OFFER"
ADDED="${MESSAGE#"$LOCAL_MESSAGE"}"
assert_true "… the message begins as elsewhere and goes on" "[ \"\$ADDED\" != \"\$MESSAGE\" ] && [ \"\$ADDED\" != \"\$OPTIONAL\" ]"
assert_grep "… an install made there does not last" "an install made in it is gone with it" "$ADDED"
assert_grep "… who accepts the licence puts the command into the setup script" "If you accept the licence for your own cloud sessions, put that command into the setup script of your cloud environment" "$ADDED"
assert_eq "… and it ends as elsewhere" "$OPTIONAL" "${ADDED#"${ADDED%"$OPTIONAL"}"}"
SECTION=$(printf '%s' "$ADDED" | sed -n 's/.*(section "\([^"]*\)" of references\/claude-code-remote-tools\.md .*/\1/p')
awk -v h="### $SECTION" '$0 == h {f=1; next} /^##/{f=0} f' "$CLOUD_REF" > "$W/section"
assert_true "… the section it names is there ('$SECTION')" "[ -s '$W/section' ]"
assert_eq "… its one bash block is the command" "$NPM_CMD" "$(awk '/^```bash$/{b=1; next} /^```$/{b=0} b' "$W/section")"
SECTION_TEXT=$(tr '\n' ' ' < "$W/section")
for part in "blob/main/npm/spxa/native/LICENSE" '"that you own or control"' "Node.js 22.14 or newer" "IDD never adds the line" "IDD_SKIP_SPECTRA_UPDATE=1"; do
  assert_grep "… and it names $part" "$part" "$SECTION_TEXT"
done
for row in "no node:sys:npm:" "node too old:sys:node:npm:v22.13.9" "no npm:sys:node:v22.14.0"; do
  label="${row%%:*}" row="${row#*:}"
  preflight_in unset "${row%:*}" "${row##*:}"; elsewhere="$OFFER $MESSAGE"
  preflight_in true "${row%:*}" "${row##*:}"
  assert_eq "in a cloud session, $label: nothing is added" "$elsewhere" "$OFFER $MESSAGE"
done
pf sys:spectra darwin-arm64 "$W/apps-with"
assert_eq "spectra on PATH and the desktop app → ready" ready "$(printf '%s' "$OUT" | field status)"

# ── the contract's step 1 block ─────────────────────────────────────────────
block_of() { # file heading-regex → the first bash block under that heading
  awk -v h="$2" '$0 ~ h {f=1} f && /^```bash$/{b=1; next} b && /^```$/{exit} b' "$1"
}
block_of "$REF" '^## 1\. ' > "$W/step1.sh"
block_of "$ALL" '^#### Step 3b.0: Spec preflight' > "$W/all1.sh"
assert_true "the contract's step 1 block was found" "[ -s '$W/step1.sh' ]"
assert_true "idd-all Step 3b.0's block was found" "[ -s '$W/all1.sh' ]"

# A plugin root whose spec-change.py prints what the test asks for; gh-rest.sh answers ADMIN.
FAKE="$W/fakeroot"; mkdir -p "$FAKE/scripts/lib"
cp "$PLUGIN/scripts/lib/unattended-state.sh" "$FAKE/scripts/lib/"
printf '#!/bin/sh\necho %s\n' "'{\"viewerPermission\": \"ADMIN\"}'" > "$FAKE/scripts/lib/gh-rest.sh"
printf 'import os, sys\nsys.stdout.write(os.environ["FAKE_PF"])\nsys.exit(int(os.environ["FAKE_RC"]))\n' > "$FAKE/scripts/spec-change.py"
# A root without the unattended helper.
NOHELPER="$W/nohelper"; mkdir -p "$NOHELPER/scripts/lib"; cp "$FAKE/scripts/lib/gh-rest.sh" "$NOHELPER/scripts/lib/"; cp "$FAKE/scripts/spec-change.py" "$NOHELPER/scripts/"
# The same root with the real spec-change.py, for the preflight run again after the install.
REAL="$W/realroot"; mkdir -p "$REAL/scripts/lib"; cp "$FAKE/scripts/lib/"* "$REAL/scripts/lib/"
# It adds --appdir with an empty directory: this machine's own desktop app must not decide the answer.
cat > "$REAL/scripts/spec-change.py" <<PYEOF
import os, sys
os.execv(sys.executable, [sys.executable, "$SC"] + sys.argv[1:] + ["--appdir", "$W/apps-without"])
PYEOF
runblock() { # block-file root [VAR=value …] → BOUT (stdout and stderr)
  local f="$1" root="$2"; shift 2
  BOUT=$(env -i HOME="$HOME" PATH="$W/sys:/usr/bin:/bin" GITHUB_REPO=o/r CWD="$REPO_SPEC" CLAUDE_PLUGIN_ROOT="$root" "$@" \
         bash --norc --noprofile -c '. "$1"' _ "$f" 2>&1 </dev/null)
}

echo "spectra-install: the block checks the status against the exit code"
# spec-example: spec-on-every-issue / status and exit that do not go together
pair() { # label json rc yes|no
  local f
  for f in "$W/step1.sh" "$W/all1.sh"; do
    runblock "$f" "$FAKE" FAKE_PF="$2" FAKE_RC="$3"
    if [ "$4" = yes ]; then assert_grep "$1 ($(basename "$f")) — stops" "✗ spec preflight:" "$BOUT"
      refute_grep "$1 ($(basename "$f")) — prints no routing status (fix1)" "→ spec preflight:" "$BOUT"
    else refute_grep "$1 ($(basename "$f")) — no mismatch line" "✗ spec preflight:" "$BOUT"
      assert_grep "$1 ($(basename "$f")) — prints the routing status" "→ spec preflight:" "$BOUT"; fi
  done
}
pair "ready with 0" '{"status": "ready", "message": ""}' 0 no
pair "ready with 1" '{"status": "ready", "message": ""}' 1 yes
pair "install-spectra with 0" '{"status": "install-spectra", "message": "x"}' 0 yes
pair "error with 2" '{"status": "error", "message": "x"}' 2 no
pair "two JSON lines" "$(printf '%s\n%s' '{"status": "ready", "message": ""}' '{"status": "ready", "message": ""}')" 0 yes
pair "not JSON" 'not json' 1 yes
pair "one object across two lines (fix1)" "$(printf '%s\n%s' '{"status": "ready",' '"message": ""}')" 0 yes

echo "spectra-install: the block does not take a command from the repository (#748)"
# spec-example: spec-on-every-issue / PATH entries the preflight block does not use
TRAP_REPO="$W/trap"; mkdir -p "$TRAP_REPO/tools"
for c in gh python3 jq swift uname bash node spectra spxa; do for d in "$TRAP_REPO" "$TRAP_REPO/tools"; do
  printf '#!/bin/sh\necho ran >> "%s"\nexit 1\n' "$W/trap.log" > "$d/$c"; python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$d/$c"; done; done
for f in "$W/step1.sh" "$W/all1.sh"; do for sh in bash zsh; do
  shp=$(type -P "$sh") || { echo "  - SKIP no $sh here"; continue; }
  for p in ":$W/sys:/usr/bin:/bin" "$W/sys::/usr/bin:/bin" ".:$W/sys:/usr/bin:/bin" "tools:$W/sys:/usr/bin:/bin" "$W/sys:/usr/bin:/bin:"; do
    : > "$W/trap.log"
    BOUT=$(cd "$TRAP_REPO" && env -i HOME="$HOME" PATH="$p" GITHUB_REPO=o/r CWD="$REPO_SPEC" CLAUDE_PLUGIN_ROOT="$FAKE" FAKE_PF='{"status": "ready", "message": ""}' FAKE_RC=0 \
           "$shp" -c '. "$1"' _ "$f" 2>&1 </dev/null)
    assert_eq "$(basename "$f"), $sh, PATH ${p//"$W"/…}: nothing of the repository ran" "" "$(cat "$W/trap.log")"
    assert_grep "… and the block answers" "→ spec preflight: ready" "$BOUT"
  done
done; done
# PR #853 review: a PATH without any absolute entry is empty after the filter, and an empty PATH searches the
# current directory: the block stops on its own, with a builtin, before it looks up any command
for f in "$W/step1.sh" "$W/all1.sh"; do for sh in bash zsh; do
  shp=$(type -P "$sh") || continue
  for p in "." "tools" ":" "tools:."; do
    : > "$W/trap.log"; mkdir -p "$W/nozdot"   # zsh reads ~/.zshenv, which can set PATH again: give it none
    BOUT=$(cd "$TRAP_REPO" && env -i HOME="$HOME" ZDOTDIR="$W/nozdot" PATH="$p" GITHUB_REPO=o/r CWD="$REPO_SPEC" CLAUDE_PLUGIN_ROOT="$FAKE" FAKE_PF='{"status": "ready", "message": ""}' FAKE_RC=0 \
           "$shp" -c '. "$1"' _ "$f" 2>&1 </dev/null)
    assert_eq "$(basename "$f"), $sh, PATH '$p' (no absolute entry): nothing of the repository ran" "" "$(cat "$W/trap.log")"
    assert_grep "… and the block stops, saying why" "✗ spec preflight: PATH holds no absolute directory" "$BOUT"
    refute_grep "… and prints no routing status" "→ spec preflight: ready" "$BOUT"
  done
done; done

echo "spectra-install: the install step"
# spec-example: spec-on-every-issue / the install step as written
OFFER='{"status": "install-spectra", "message": "install Spectra: x", "install": "npm"}'
NOOFFER='{"status": "install-spectra", "message": "install Spectra: no node", "install": ""}'
for f in "$W/step1.sh" "$W/all1.sh"; do
  b=$(basename "$f")
  runblock "$f" "$FAKE" FAKE_PF="$OFFER" FAKE_RC=1
  assert_grep "attended, npm offered → ask ($b)" "→ spectra install: ask" "$BOUT"
  runblock "$f" "$FAKE" FAKE_PF="$OFFER" FAKE_RC=1 IDD_ALL_UNATTENDED=1
  assert_grep "unattended → not installed ($b)" "→ spectra install: not in an unattended run" "$BOUT"
  refute_grep "… and not asked ($b)" "→ spectra install: ask" "$BOUT"
  runblock "$f" "$FAKE" FAKE_PF="$NOOFFER" FAKE_RC=1
  refute_grep "no install offered → no install line ($b)" "→ spectra install:" "$BOUT"
  runblock "$f" "$FAKE" FAKE_PF='{"status": "ready", "message": ""}' FAKE_RC=0
  refute_grep "ready → no install line ($b)" "→ spectra install:" "$BOUT"
  # fix1: no helper, or a stale marker → stop instead of asking
  runblock "$f" "$NOHELPER" FAKE_PF="$OFFER" FAKE_RC=1
  assert_grep "the unattended helper cannot be loaded → stop ($b, fix1)" "✗ spectra install:" "$BOUT"
  refute_grep "… and no ask ($b)" "→ spectra install: ask" "$BOUT"
  mkdir -p "$REPO_SPEC/.claude/.idd/state"
  printf '{"active":true,"by":"t","started_at":"2000-01-01T00:00:00Z"}\n' > "$REPO_SPEC/.claude/.idd/state/unattended.json"
  runblock "$f" "$FAKE" FAKE_PF="$OFFER" FAKE_RC=1
  assert_grep "a stale unattended marker → stop ($b, fix1)" "✗ spectra install:" "$BOUT"
  refute_grep "… and no ask ($b)" "→ spectra install: ask" "$BOUT"
  rm -rf "$REPO_SPEC/.claude"
done
# The install block itself, then the real preflight again.
awk '/^ *```bash$/{b=1; buf=""; next} b && /^ *```$/{b=0; if (buf ~ /@kaochenlong\/spxa@latest/) {printf "%s", buf; n++} next} b {sub(/^  /, ""); buf = buf $0 "\n"} END {exit (n == 1 ? 0 : 1)}' "$REF" > "$W/install.sh"
assert_exit "the contract holds the npm command in exactly one bash block" 0 "$?"
assert_grep "… and that block runs it literally" "$NPM_CMD" "$(cat "$W/install.sh")"
refute_grep "… not a command taken from the preflight's JSON" '$PF' "$(cat "$W/install.sh")"
inst() { # npm-rc put(yes|no) → BOUT of the install block, NPMLOG
  rm -f "$W/spxa-new/spxa" "$W/npm.log"; mkdir -p "$W/spxa-new"
  local put=""; [ "$2" = yes ] && put="$W/spxa-new"
  BOUT=$(env -i HOME="$HOME" PATH="$W/npm:$W/spxa-new:$W/sys:/usr/bin:/bin" NPM_RC="$1" NPM_PUT="$put" NPM_LOG="$W/npm.log" \
         bash --norc --noprofile -c '. "$1"' _ "$W/install.sh" 2>&1 </dev/null)
}
inst 0 yes
refute_grep "npm succeeds → no stop line" "✗" "$BOUT"
assert_eq "… npm ran with the contract's arguments" "npm install -g @kaochenlong/spxa@latest" "$(cat "$W/npm.log" 2>/dev/null)"
runblock "$W/step1.sh" "$REAL" PATH="$W/spxa-new:$W/sys:/usr/bin:/bin"
assert_grep "… and the preflight again prints ready" "→ spec preflight: ready" "$BOUT"
inst 3 no
assert_grep "npm fails → the stop line names its exit" "✗ spectra install: npm failed (exit 3); stopping" "$BOUT"
inst 0 no
refute_grep "npm succeeds, spxa not on PATH → no stop line from the install block" "✗" "$BOUT"
runblock "$W/step1.sh" "$REAL" PATH="$W/spxa-new:$W/sys:/usr/bin:/bin"
assert_grep "… and the preflight again prints install-spectra" "→ spec preflight: install-spectra" "$BOUT"
REF_TXT=$(cat "$REF")
assert_grep "the contract says to ask once" "問一次" "$REF_TXT"
assert_grep "… names the licence" "授權" "$REF_TXT"
assert_grep "… says what to do when spxa is still not on PATH" "npm prefix -g" "$REF_TXT"
assert_grep "… a person who cannot be asked or does not answer counts as no (fix1)" "claude -p" "$REF_TXT"
assert_grep "… and that is a no" "當作不同意" "$REF_TXT"
assert_grep "idd-all Step 3b.0 sends install-spectra to the contract's install step" "契約第 1 步的安裝" "$(sed -n '/^#### Step 3b.0: Spec preflight/,/^#### Step 3b.0.5: /p' "$ALL")"
assert_grep "idd-implement sends install-spectra to the contract's install step" "契約第 1 步的安裝" "$(grep -F 'spec-change.py" preflight' "$IMPL")"

# ── spxa in every block that calls Spectra ──────────────────────────────────
echo "spectra-install: the blocks take spxa when spectra is absent"
# spec-example: spec-on-every-issue / contract steps 3 and 4 with only spxa
awk '/^## 3\. /{f=1} /^## 4\. /{f=0} f && /^```bash$/{b=1; buf=""; next} b && /^```$/{b=0; if (buf ~ /SPEC_STEP3=""/) {printf "%s", buf; exit} next} b {buf = buf $0 "\n"}' "$REF" > "$W/step3.sh"
awk '/^## 4\. /{f=1} f && /^```bash$/{b=1; next} b && /^```$/{exit} b' "$REF" | sed 's/^CHANGE="<change 名稱>"$/CHANGE="idd-7-x"/' > "$W/step4.sh"
printf '#!/bin/sh\nexit 1\n' > "$W/sys/gh"; chmod +x "$W/sys/gh"
# PATH holds only the stand-ins and the tools the blocks use (fix1), and the blocks run in the test repository.
# An alias named spectra is defined first: the blocks must run the executable, as the preflight does (fix1).
ALIASED='cd "$2" && shopt -s expand_aliases && alias spectra=/nonexistent/spectra && . "$1"'
s34() { # parked-json-items → S3 (step 3 line), S4 (unparked names), CALLS
  : > "$W/unpark.log"; : > "$W/calls.log"
  S3=$(env -i HOME="$HOME" PATH="$W/spxa:$W/sys" NUMBER=7 GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$RUN_ROOT" \
       FAKE_PARKED="$1" CALL_LOG="$W/calls.log" bash --norc --noprofile -c "$ALIASED 2>/dev/null" _ "$W/step3.sh" "$REPO_SPEC" </dev/null)
  env -i HOME="$HOME" PATH="$W/spxa:$W/sys" FAKE_PARKED="$1" UNPARK_LOG="$W/unpark.log" CALL_LOG="$W/calls.log" \
    bash --norc --noprofile -c "$ALIASED >/dev/null 2>&1" _ "$W/step4.sh" "$REPO_SPEC" </dev/null
  S4=$(tr '\n' ' ' < "$W/unpark.log" | sed 's/ $//'); [ -n "$S4" ] || S4=nothing
}
s34 '{"name": "idd-7-x"}'
assert_grep "only spxa, idd-7-x parked → step 3 read the list (it found the open change)" "open change idd-7-x" "$S3"
assert_eq "… step 4 unparked idd-7-x" idd-7-x "$S4"
assert_grep "… through spxa" "spxa unpark idd-7-x" "$(cat "$W/calls.log")"
s34 '{"name": "idd-8-y"}'
assert_eq "only spxa, only idd-8-y parked → step 3 proposes" "→ spec step 3: propose" "$S3"
assert_eq "… step 4 unparks nothing" nothing "$S4"
# spec-example: spec-on-every-issue / the close-out archive with only spxa
awk '/^## 5\. /{f=1} /^## 6\. /{f=0} f && /^ *```bash$/{b=1; buf=""; next} b && /^ *```$/{b=0; if (buf ~ / archive "\$CHANGE" -y/) {printf "%s", buf; exit} next} b {sub(/^ +/, ""); buf = buf $0 "\n"}' "$REF" | sed 's/^CHANGE="<change 名稱>"$/CHANGE="idd-7-x"/' > "$W/step5.sh"
assert_true "contract step 5 has the archive as a bash block (fix1)" "[ -s '$W/step5.sh' ]"
: > "$W/calls.log"
env -i HOME="$HOME" PATH="$W/spxa:$W/sys" CALL_LOG="$W/calls.log" \
  bash --norc --noprofile -c "$ALIASED >/dev/null 2>&1" _ "$W/step5.sh" "$REPO_SPEC" </dev/null
assert_eq "only spxa → step 5 archives through spxa" "spxa archive idd-7-x -y" "$(cat "$W/calls.log")"
# Each block that calls Spectra chooses the command in the same Bash call before its first call.
chooses() { # label block-text
  local first_call choose
  choose=$(printf '%s\n' "$2" | grep -n 'type -P spectra' | head -1 | cut -d: -f1)
  first_call=$(printf '%s\n' "$2" | grep -nE '(^|[^-a-z])"?\$SPECTRA"? |spectra (list|unpark|instructions)' | head -1 | cut -d: -f1)
  assert_true "$1: chooses spectra or spxa" "[ -n '$choose' ]"
  assert_grep "$1: falls back to spxa" "spxa" "$2"
  assert_true "$1: before its first call" "[ -n '$choose' ] && [ -n '$first_call' ] && [ '$choose' -le '$first_call' ]"
}
# #500: the lookup of contract step 3 and of idd-plan Step 2 is one command, which chooses spectra or spxa itself
assert_grep "contract step 3: looks the change up with open-change" 'spec-change.py" open-change' "$(cat "$W/step3.sh")"
assert_grep "idd-plan lookup: looks the change up with open-change" 'spec-change.py" open-change' "$(cat "$PLAN")"
mkdir -p "$W/only-spxa" "$W/both-names"
python3 - "$W/only-spxa/spxa" "$W/both-names/spxa" "$W/both-names/spectra" <<'PYX'
import os, sys
for p in sys.argv[1:]:
    name = "idd-5-from-" + os.path.basename(p)
    with open(p, "w") as fh:
        fh.write('#!/bin/sh\ncase "$*" in *--parked*) echo \'{"parked":[]}\' ;; *) echo \'{"changes":[{"name":"%s"}]}\' ;; esac\n' % name)
    os.chmod(p, 0o755)
PYX
PY3="$(command -v python3)"
found() { PATH="$1:/usr/bin:/bin" "$PY3" "$SC" open-change --cwd "$W" --issue 5 2>&1; }
assert_grep "open-change: falls back to spxa when spectra is not on PATH" '"change": "idd-5-from-spxa"' "$(found "$W/only-spxa")"
assert_grep "open-change: prefers spectra when both are" '"change": "idd-5-from-spectra"' "$(found "$W/both-names")"
chooses "contract step 4" "$(cat "$W/step4.sh")"
chooses "contract step 5" "$(cat "$W/step5.sh")"
chooses "idd-all tasks lookup" "$(awk '/^```bash$/{b=1; buf=""; next} b && /^```$/{b=0; if (buf ~ /instructions apply --change/) {printf "%s", buf; exit} next} b {buf = buf $0 "\n"}' "$ALL")"
S035=$(block_of "$ALL" '^#### Step 0.35: ')
assert_grep "idd-all Step 0.35 warns only when neither spectra nor spxa is on PATH" 'type -P spxa' "$S035"
assert_grep "… and says when an attended run offers the install (fix1)" "Node.js 22.14" "$S035"
assert_grep "… and that an unattended run never installs" "unattended" "$S035"
refute_grep "… and no longer says the cloud run just stops" "this run will diagnose the issue and then stop at the spec stage, before" "$S035"
# spectra-scenario: spec-on-every-issue / idd-all warns before the preflight runs / the early warning names no issue
mkdir -p "$W/s035/scripts/lib" "$W/s035/bin"; cp "$PLUGIN/scripts/lib/cloud-session.sh" "$W/s035/scripts/lib/"
printf '#!/bin/sh\nexit 0\n' > "$W/s035/scripts/check-plugin-presence.sh"   # superpowers is there
printf '#!/bin/sh\necho true\n' > "$W/s035/bin/gh"                          # the account can write
chmod +x "$W/s035/scripts/check-plugin-presence.sh" "$W/s035/bin/gh"
early() { # label CLAUDE_CODE_REMOTE begins-with — the block of Step 0.35 as written, with neither command on PATH
  OUT=$(env -i HOME="$HOME" PATH="$W/s035/bin:$W/sys" GITHUB_REPO=o/r CLAUDE_PLUGIN_ROOT="$W/s035" ${2:+"CLAUDE_CODE_REMOTE=$2"} \
    bash --norc --noprofile -c "$S035" 2>&1 < /dev/null); RC=$?
  assert_exit "idd-all Step 0.35, $1: goes on" 0 "$RC"
  assert_eq "… and begins with the warning" "$3" "${OUT:0:${#3}}"
  refute_grep_re "… and names no issue (#745)" "$NAMES_ISSUE" "$OUT"
}
early "local session" "" "⚠ spectra CLI not on PATH"
early "cloud session" true "⚠ spectra command not found in this cloud session"
refute_grep_re "… nor does any other message of that block" "$NAMES_ISSUE" "$(printf '%s\n' "$S035" | grep -E 'echo |abort "')"
S305=$(block_of "$ALL" '^#### Step 3b.0.5: ')
assert_grep "idd-all Step 3b.0.5 accepts spxa" 'type -P spxa' "$S305"
for f in "$REF" "$ALL" "$IMPL" "$PLAN"; do
  refute_grep "$(basename "$f" .md) in $(basename "$(dirname "$f")"): no block picks Spectra with command -v (fix1)" 'command -v spectra' "$(cat "$f")"
done
# The lookup answers in zsh as well: zsh's `type` has no -P, and the Bash tool runs the user's shell.
for f in "$REF" "$ALL" "$IMPL" "$PLAN"; do
  assert_eq "$(basename "$f" .md) in $(basename "$(dirname "$f")"): every block leaves type -P to bash" "" \
    "$(awk '/^ *```bash$/{b=1; next} /^ *```$/{b=0} b' "$f" | sed "s/bash -c '[^']*'//g; s/#.*//" | { grep 'type -P' || [ $? = 1 ]; })"
done
cat "$REF" "$ALL" "$PLAN" | { grep -oE "SPECTRA=[$][(].*type -P spxa'?[)]" || [ $? = 1 ]; } | sort -u > "$W/lookups"
assert_eq "the skills and the contract hold one form of the lookup" 1 "$(wc -l < "$W/lookups" | tr -d ' ')"
{ echo 'spectra() { :; }'; cat "$W/lookups"; echo 'printf %s "$SPECTRA"'; } > "$W/look.sh"
for sh in bash zsh; do
  P=$(command -v "$sh") || continue
  if [ "$sh" = zsh ]; then NORC=-f; else NORC=--norc; fi
  for only in spectra spxa; do
    assert_eq "$sh, only $only on PATH, a function named spectra defined: the executable is found" "$W/$only/$only" \
      "$(env -i HOME="$W" PATH="$W/$only:$W/sys" "$P" "$NORC" "$W/look.sh" 2>&1)"
  done
done
assert_grep "the contract says once that prose spectra means spxa when only spxa is installed" "只有 \`spxa\`" "$REF_TXT"

# spec-example: spec-on-every-issue / the Spectra skills are told to use spxa
assert_grep "the contract gives the line for the Spectra skills' args when only spxa is installed" \
  "Spectra's command on this machine is spxa: run every \`spectra <subcommand>\` in your instructions as \`spxa <subcommand>\`." "$REF_TXT"
assert_grep "… and names the four skills (fix1: spectra-discuss)" "\`spectra-discuss\`、\`spectra-propose\`、\`spectra-apply\`、\`spectra-verify\`" "$REF_TXT"

assert_grep "idd-all's own Spectra skill calls add that line too" "第 1 步給的那一行" "$(cat "$ALL")"
assert_grep "… spectra-discuss included (fix1)" "\`spectra-discuss\`、\`spectra-propose\`、\`spectra-apply\`、\`spectra-verify\` 的 args" "$(cat "$ALL")"

print_summary "spectra-install"
