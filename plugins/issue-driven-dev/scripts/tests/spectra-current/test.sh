#!/usr/bin/env bash
# spectra-current suite (#747) — scripts/spectra-current.sh brings the copy of Spectra in use up to date, at most one
# check a day, and never stops a run; references/spec-wrapper.md calls it when an issue is going to leave a spec.
#
# No network, and no real npm, brew, gh, pgrep or Spectra: every run gets a PATH of stand-ins written here and a few
# system tools, and a home folder of its own.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
. "$HERE/../../lib/version-under-test.sh"  # IDD_TEST_BIN: the Swift version of spec-change.py (#744)
git_fixture_setup
W=$(git_fixture_mktemp) || exit 1; export W
RUN_ROOT="$(plugin_under_test "$PLUGIN" "$W")" || exit 1
CUR="$PLUGIN/scripts/spectra-current.sh"
REF="$PLUGIN/references/spec-wrapper.md"
PKG='@kaochenlong/spxa'

# ── stand-ins ───────────────────────────────────────────────────────────────
mkdir -p "$W/sys" "$W/fake"
for t in bash python3 jq git date mkdir rmdir uname tr cat grep mktemp mv cp find; do ln -s "$(type -P "$t")" "$W/sys/$t"; done
ln -s /bin/rm "$W/sys/rm"   # by its place: an `rm` before it on PATH can be a wrapper that looks for the next one
# put FOLDER VERSION: the npm package as npm leaves it. Its launcher prints the text of a skill, unless BROKEN names the
# version (npm did not install the package for the processor), or the version and the skill. It names the version of Spectra it
# carries as the real one does: 3.1.0, or 4.0.0 for the versions in CORE4. The licence is the one of the package for the
# processor: other terms for the versions in TERMS2, and no file for `<version>:none` in it. STOP names a version that
# sends SIGTERM to the script when it is run in the place of the installed one. Each run is a line `ran` of the log.
cat > "$W/put" <<'SH'
#!/bin/sh
/bin/mkdir -p "$1/bin" "$1/node_modules/@kaochenlong/spxa-here"
printf '{"name": "x", "version": "%s"}\n' "$2" > "$1/package.json"
terms=1; case " ${TERMS2:-} " in *" $2 "*) terms=2 ;; esac
echo MIT > "$1/LICENSE"; echo "the terms, version $terms" > "$1/node_modules/@kaochenlong/spxa-here/LICENSE"
case " ${TERMS2:-} " in *" $2:none "*) /bin/rm "$1/node_modules/@kaochenlong/spxa-here/LICENSE" ;; esac
case " ${BROKEN:-} " in *" $2 "*) /bin/rm -r "$1/node_modules" ;; esac
printf '#!/bin/sh\nv=%s\n' "$2" > "$1/bin/spxa"
/bin/cat >> "$1/bin/spxa" <<'LAUNCHER'
[ -z "${LOG:-}" ] || echo "ran $v $0" >> "$LOG"
case "${STOP:-}:$0" in "$v:"*/.idd-update.*) ;; "$v:"*) kill -TERM "$(/bin/cat "$T/run")"; exit 1 ;; esac
core=3.1.0; case " ${CORE4:-} " in *" $v "*) core=4.0.0 ;; esac
case " ${BROKEN:-} " in *" $v "*) exit 1 ;; esac
[ "$1" != --version ] || { echo "spxa $v (core $core)"; exit 0; }
[ "$1 $2" = "instructions --skill" ] || exit 1
case " ${BROKEN:-} " in *" $v:$3 "*) exit 1 ;; *" $v:blank "*) echo; exit 0 ;; *" $v:exit "*) echo "error: no text"; exit 1 ;; esac
echo "the text of $3"
LAUNCHER
/bin/chmod 755 "$1/bin/spxa"
SH
# npm: LATEST is the version it names (empty: offline), REFUSE the versions it cannot install, MOVED the one whose package
# has its launcher in another place, NPM_SAYS another global folder. Like the real one it takes an installed package away
# before it downloads the next; MEANWHILE is a command that runs at that moment ($RUN is the script), and the line
# `meanwhile:` of the log is what another run of the machine finds then. A call without -g, which would read the .npmrc of
# the repository, is an error, and noted for the whole suite.
cat > "$W/fake/npm" <<'SH'
#!/bin/sh
echo "npm $*" >> "$LOG"
echo "npm error about $HOME" >&2
case " $* " in *" -g "*) ;; *) echo "npm $*" >> "$W/without-g"; exit 9 ;; esac
case "$1 $2" in
  "prefix -g") echo "${NPM_SAYS:-$T/prefix}"; exit 0 ;;
  "config get") echo "$T/prefix/etc/npmrc"; exit 0 ;;
  "view -g") [ -n "${LATEST:-}" ] || exit 1; printf '"%s"\n' "$LATEST"; exit 0 ;;
  "install -g") ;;
  *) exit 9 ;;
esac
to="$T/prefix"; v=""; last=""
for a in "$@"; do [ "$last" != --prefix ] || to="$a"; case "$a" in @*) v="${a##*@}" ;; esac; last="$a"; done
echo "added 2 packages to $HOME"
case " ${REFUSE:-} " in *" $v "*) exit 1 ;; esac
echo "$PPID" > "$T/run"
at="$to/lib/node_modules/@kaochenlong/spxa"; /bin/rm -rf "$at"
echo "meanwhile: $("$T/prefix/bin/spxa" --version 2>/dev/null)" >> "$LOG"
if [ -n "${MEANWHILE:-}" ]; then RUN=$PPID; export RUN; /bin/sh -c "$MEANWHILE" || exit 1; fi
"$W/put" "$at" "$v"; name=spxa; [ "${MOVED:-}" != "$v" ] || { name=launcher; /bin/mv "$at/bin/spxa" "$at/bin/launcher"; }
/bin/mkdir -p "$to/bin"; /bin/ln -sf "../lib/node_modules/@kaochenlong/spxa/bin/$name" "$to/bin/spxa"
SH
# gh: RELEASE is the tag of the newest release of the desktop app (empty: GitHub does not answer)
cat > "$W/fake/gh" <<'SH'
#!/bin/sh
echo "gh $*" >> "$LOG"
[ "$*" = "api repos/kaochenlong/spectra-app/releases/latest --jq .tag_name" ] && [ -n "${RELEASE:-}" ] || exit 1
echo "$RELEASE"
SH
# pgrep: PROCS are the command lines of the running processes; PGREP_RC a failure of pgrep itself
cat > "$W/fake/pgrep" <<'SH'
#!/bin/sh
echo "pgrep $*" >> "$LOG"
[ -z "${PGREP_RC:-}" ] || exit "$PGREP_RC"
[ "$1" = -f ] || exit 1   # no process has the name Spectra: the app's own is `app`
printf '%s\n' "${PROCS:-}" | grep -E -- "$2"
SH
# brew: CASK is the version it offers (empty: nothing newer), BREW_FAILS an upgrade that changes nothing. As Homebrew
# does, `outdated` with a name exits 1 when that cask is outdated, and an upgrade takes the app away before it puts the new
# one there; MEANWHILE is a command that runs at that moment, as for npm.
mkdir -p "$W/brew"
cat > "$W/brew/brew" <<'SH'
#!/bin/sh
echo "brew $*${HOMEBREW_NO_AUTO_UPDATE:+ (no auto-update)}${HOMEBREW_NO_INSTALL_CLEANUP:+ (no cleanup)}" >> "$LOG"
echo "brew text about $HOME" >&2
case "$*" in
  --caskroom) echo "$T/Caskroom" ;;
  "outdated --cask --greedy --json=v2 spectra-app")
    [ -n "${CASK:-}" ] || { echo '{"formulae": [], "casks": []}'; exit 0; }
    printf '{"formulae": [], "casks": [{"name": "spectra-app", "installed_versions": ["1.0.0"], "current_version": "%s"}]}\n' "$CASK"; exit 1 ;;
  "upgrade --cask spectra-app") [ -z "${BREW_FAILS:-}" ] || exit 1; /bin/rm -rf "$APP"
    if [ -n "${MEANWHILE:-}" ]; then RUN=$PPID; export RUN; /bin/sh -c "$MEANWHILE" || exit 1; fi; "$W/bundle" "$APP" "$CASK" ;;
  *) exit 9 ;;
esac
SH
# bundle FOLDER VERSION: the desktop app, as far as the script looks at it
cat > "$W/bundle" <<'SH'
#!/bin/sh
/bin/mkdir -p "$1/Contents/MacOS"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleExecutable</key><string>app</string><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>\n' "$2" > "$1/Contents/Info.plist"
"$W/put" "$1/Contents/made" "$2"; /bin/mv "$1/Contents/made/bin/spxa" "$1/Contents/MacOS/spectra"
/bin/ln -sfn MacOS "$1/Contents/Current"
SH
chmod +x "$W/put" "$W/bundle" "$W/fake/npm" "$W/fake/gh" "$W/fake/pgrep" "$W/brew/brew"

N=0
fresh() { # a new machine: T with an empty home, a repository, and nothing installed
  N=$((N + 1)); T="$W/m$N"; LOG="$T/log"; DAYS="$T/me/.cache/idd/spectra-check"; ON="$W/fake:$W/sys"; SCOPE="$T/prefix/lib/node_modules/${PKG%/*}"
  mkdir -p "$T/me" "$T/repo" "$T/apps" "$T/prefix/bin"; : > "$LOG"
}
npm_has() { # VERSION: npm installed the package
  fresh; "$W/put" "$T/prefix/lib/node_modules/$PKG" "$1"; ln -s "../lib/node_modules/$PKG/bin/spxa" "$T/prefix/bin/spxa"; ON="$T/prefix/bin:$ON"
}
app_has() { # VERSION [brew]: the desktop app is in use, its command linked onto PATH; brew: Homebrew installed it
  fresh; APP="$T/apps/Spectra.app"; "$W/bundle" "$APP" "$1"; mkdir -p "$T/bin"; ln -s "$APP/Contents/MacOS/spectra" "$T/bin/spectra"
  ON="$T/bin:$W/brew:$ON"
  [ "${2:-}" != brew ] || { mkdir -p "$T/Caskroom/spectra-app/1.0.0"; ln -s "$APP" "$T/Caskroom/spectra-app/1.0.0/Spectra.app"; }
}
PLAT=linux-x64
go() { # [VAR=value …] → OUT, RC, LINE (what follows `→ spectra update: `); the calls of the stand-ins are in $LOG
  : > "$LOG"
  OUT=$(cd "$T/repo" && env -i HOME="$T/me" PATH="$ON" W="$W" T="$T" LOG="$LOG" APP="${APP:-}" ${1+"$@"} \
        bash "$CUR" --platform "$PLAT" --appdir "$T/apps" 2>"$T/err" </dev/null); RC=$?
  LINE=$(printf '%s\n' "$OUT" | sed -n 's/^→ spectra update: //p')
}
row() { # label line [lines]: exit 0, the line, nothing else on stdout, nothing on stderr
  assert_eq "$1" "$2" "$LINE"
  assert_eq "… exit 0, ${3:-1} line(s), nothing on stderr" "0 ${3:-1} []" "$RC $(printf '%s\n' "$OUT" | grep -c .) [$(cat "$T/err")]"
}
have() { jq -r .version "$T/prefix/lib/node_modules/$PKG/package.json"; }
calls() { { grep "^$1" "$LOG" || [ "$?" = 1 ]; } | paste -s -d '|' -; }
STAY=', and set IDD_SKIP_SPECTRA_UPDATE=1 to stay there'
why() { # [skill]: the command that shows a person why 0.3.0 was not taken, and leaves the installed version alone
  printf '%s' 'To see why, in a folder of its own: d=$(mktemp -d); npm install -g --prefix "$d" --ignore-scripts '"$PKG"'@0.3.0 && "$d/bin/spxa" instructions --skill '"${1:-propose}"
}

# ── npm ─────────────────────────────────────────────────────────────────────
echo "spectra-current: the copy that npm installed"
# spectra-scenario: spec-on-every-issue / npm installed an older version / what happens to a copy that npm installed
npm_has 0.2.1; go LATEST=0.3.0
row "a newer version is installed" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
assert_eq "… it is there" 0.3.0 "$(have)"
assert_eq "… npm was asked once for the newest version" "npm view -g $PKG dist-tags.latest --json --fetch-timeout=20000 --fetch-retries=0" "$(calls 'npm v')"
assert_eq "… and told once to install that version, not the tag" "1 1" "$(grep -c '^npm i' "$LOG") $(grep -c "^npm install -g .* $PKG@0.3.0\$" "$LOG")"
for o in "--prefix $SCOPE/.idd-update." "--globalconfig $T/prefix/etc/npmrc" --ignore-scripts --fetch-timeout= --fetch-retries=; do
  assert_grep "… in a folder beside the installed one, with npm's own settings, without install scripts and with a limit ($o)" " $o" "$(calls 'npm i')"
done
assert_eq "… while npm worked, the installed version was there" "meanwhile: spxa 0.2.1 (core 3.1.0)" "$(calls meanwhile)"
assert_eq "… and no other folder is left" spxa "$(ls -A "$SCOPE")"
refute_grep "… nothing that npm printed is passed on" "$T" "$OUT"
go LATEST=0.4.0
row "the same day again" "checked today already"; assert_eq "… npm is not asked for a version" "" "$(calls 'npm [vi]')"; assert_eq "… and nothing changes" 0.3.0 "$(have)"
mv "$DAYS"/* "$DAYS/2001-01-01"; go LATEST=0.4.0
row "another day" "updated from 0.3.0 to 0.4.0. To go back: npm install -g $PKG@0.3.0$STAY"
assert_eq "… the folder of the other day is gone" "$(date -u +%Y-%m-%d)" "$(ls "$DAYS")"

npm_has 0.3.0; go LATEST=0.3.0; row "the newest version already" "0.3.0 is up to date"; assert_eq "… nothing is installed" "" "$(calls 'npm i')"
npm_has 0.3.1; go LATEST=0.3.0; row "npm names an older one" "0.3.1 is up to date"; assert_eq "… nothing is installed" "" "$(calls 'npm i')"
npm_has 0.9.9; go LATEST=0.10.0; row "0.10.0 is newer than 0.9.9" "updated from 0.9.9 to 0.10.0. To go back: npm install -g $PKG@0.9.9$STAY"
npm_has 0.2.1; go LATEST=1.0.0
row "another first number" "1.0.0 is out, 0.2.1 stays: it is another major version. To take it: npm install -g $PKG@1.0.0"
assert_eq "… nothing is installed" "" "$(calls 'npm i')"
for v in 0.3.0-beta.1 latest 00.3.0 '0.3.0 x' 'x\n0.3.0'; do
  npm_has 0.2.1; go LATEST="$v"; row "npm names $v" "failed: npm did not name a released version; 0.2.1 stays"; assert_eq "… nothing is installed" "" "$(calls 'npm i')"
done
npm_has 0.2.1; go; row "offline" "failed: npm did not name a released version; 0.2.1 stays"
go LATEST=0.3.0; row "… and not tried again that day" "checked today already"
npm_has 0.3.0-beta.1; go LATEST=0.3.0; row "a prerelease is installed" "skipped: the installed version cannot be read, or is not a released one"
assert_true "… nothing was written" "[ ! -e '$T/me/.cache' ]"

npm_has 0.2.1; go LATEST=0.3.0 REFUSE=0.3.0
row "npm cannot install it" "failed: 0.3.0 could not be installed; 0.2.1 stays. $(why)"
assert_eq "… the old one is there, and nothing is left beside it" "0.2.1 spxa" "$(have) $(ls -A "$SCOPE")"
npm_has 0.2.1; go LATEST=0.3.0 MEANWHILE="exit 1"
row "npm stops halfway" "failed: 0.3.0 could not be installed; 0.2.1 stays. $(why)"; assert_eq "… the old one is there" "0.2.1 spxa" "$(have) $(ls -A "$SCOPE")"
for b in 0.3.0 0.3.0:propose 0.3.0:verify 0.3.0:blank 0.3.0:exit; do
  npm_has 0.2.1; go LATEST=0.3.0 BROKEN="$b"; lacks=propose; [ "$b" != 0.3.0:verify ] || lacks=verify
  row "npm ends well, and the new version does not run ($b)" "failed: 0.3.0 does not run here; 0.2.1 stays. $(why "$lacks")"
  assert_eq "… the old one was never taken away, and is all there is" "0.2.1 1 spxa" "$(have) $(grep -c '^npm i' "$LOG") $(ls -A "$SCOPE")"
done
TRY="d=${LINE#*: d=}"; mkdir "$T/tmp"
for sh in bash zsh; do
  shp=$(type -P "$sh") || { echo "  - SKIP no $sh here"; continue; }
  for v in BROKEN=0.3.0:exit REFUSE=0.3.0; do
    SAID=$(cd "$T/repo" && env -i HOME="$T/me" TMPDIR="$T/tmp" PATH="$ON" W="$W" T="$T" LOG="$LOG" "$v" "$shp" -c "$TRY" 2>&1)
    want="error: no text"; [ "$v" != REFUSE=0.3.0 ] || want="added 2 packages to $T/me"   # the last line of the stand-in
    assert_eq "$sh: the command it prints shows why, and the installed version stays ($v)" "$want|0.2.1 spxa" "$(printf '%s\n' "$SAID" | tail -n 1)|$(have) $(ls -A "$SCOPE")"
  done
done
npm_has 0.2.1; mkdir "$T/stuck"; printf '#!/bin/sh\nexit 1\n' > "$T/stuck/mktemp"; chmod +x "$T/stuck/mktemp"; ON="$T/stuck:$ON"; go LATEST=0.3.0
row "npm's folder cannot be written to" "0.3.0 is out, 0.2.1 stays: nothing can be written beside it. To take it: npm install -g $PKG@0.3.0"; assert_eq "… nothing is installed" "0.2.1 " "$(have) $(calls 'npm i')"
LICENCE=https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE
for t in 0.3.0 0.3.0:none; do
  npm_has 0.2.1; go LATEST=0.3.0 TERMS2="$t"
  row "its licence is not the one of the installed version ($t)" "0.3.0 is out, 0.2.1 stays: its licence terms are not the same, and IDD accepts none for you. Read them: $LICENCE - and when you accept them, update it yourself: npm install -g $PKG@0.3.0"
  assert_eq "… nothing is replaced, and the new one did not run" "0.2.1 spxa 0" "$(have) $(ls -A "$SCOPE") $(grep -c '^ran 0.3.0' "$LOG")"
done
assert_grep "… the address is the one the preflight names" "SPXA_LICENCE = \"$LICENCE\"" "$(cat "$PLUGIN/scripts/spec-change.py")"
npm_has 0.2.1; go LATEST=0.3.0 CORE4=0.3.0
row "it carries another major version of Spectra itself" "0.3.0 is out, 0.2.1 stays: it carries another major version of Spectra. To take it: npm install -g $PKG@0.3.0"
assert_eq "… nothing is replaced" "0.2.1 spxa" "$(have) $(ls -A "$SCOPE")"
npm_has 0.2.1; go LATEST=0.3.0 CORE4="0.2.1 0.3.0"; row "… the installed one carries that version already" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
NOT_THERE="failed: 0.3.0 does not run in the place of 0.2.1"
npm_has 0.2.1; go LATEST=0.3.0 MOVED=0.3.0
row "it runs in the folder beside it and not in its place" "$NOT_THERE; 0.2.1 stays"
assert_eq "… the old one is back and runs" "0.2.1 spxa spxa 0.2.1 (core 3.1.0)" "$(have) $(ls -A "$SCOPE") $("$T/prefix/bin/spxa" --version)"
npm_has 0.2.1; mkdir "$T/stuck"; printf '#!/bin/sh\ncase "$1" in */old) exit 1 ;; esac\nexec /bin/mv "$@"\n' > "$T/stuck/mv"; chmod +x "$T/stuck/mv"; ON="$T/stuck:$ON"
go LATEST=0.3.0 MOVED=0.3.0; row "… and the old one cannot be put back" "$NOT_THERE, and 0.2.1 could not be put back. Run: npm install -g $PKG@0.2.1"
assert_true "… it is not deleted" "ls '$SCOPE'/.idd-update.*/old/package.json >/dev/null"

echo "spectra-current: an update that is cut short, and a run beside it"
# spectra-scenario: spec-on-every-issue / An update is cut short / what an update that is cut short leaves
mkdir -p "$W/spec/openspec/specs"; git_fixture_init "$W/spec" -b main
pf() { env -i HOME="$T/me" PATH="$ON" BROKEN="${1:-}" python3 "$RUN_ROOT/scripts/spec-change.py" preflight --cwd "$W/spec" --can-write yes --platform linux-x64 \
  | jq -r '"\(.status) \(.message[0:15])"'; }
for s in TERM KILL; do
  npm_has 0.2.1; go LATEST=0.3.0 MEANWHILE="kill -$s \$RUN; exit 1"
  assert_eq "SIG$s while npm downloads: the run ends without a line" "yes []" "$([ "$RC" -gt 128 ] && echo yes) [$OUT]"
  assert_eq "… the installed version is there, and the preflight asked again says so" "0.2.1 ready " "$(have) $(pf)"
  [ "$s" = KILL ] || assert_eq "… and nothing is left beside it" spxa "$(ls -A "$SCOPE")"
done
BUSY="skipped: another run is updating it, or was cut off less than two days ago"
LEFT="$(ls -d "$SCOPE"/.idd-update.*)"; rm -r "$DAYS"; go LATEST=0.3.0; row "what a killed update left looks like a run that still works" "$BUSY"
assert_eq "… so nothing changes" "0.2.1 ${LEFT##*/} spxa" "$(have) $(ls -A "$SCOPE" | paste -s -d ' ' -)"
touch -t 200101010000 "$LEFT"; rm -r "$DAYS"; go LATEST=0.3.0; row "… and once it is old, it does not disturb an update" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
assert_eq "… which takes it away" spxa "$(ls -A "$SCOPE")"
npm_has 0.2.1; go LATEST=0.3.0 MEANWHILE='kill -TERM $RUN; while kill -0 $RUN 2>/dev/null; do /bin/sleep 0.1; done'
for i in $(seq 50); do [ ! -e "$(echo "$SCOPE"/.idd-update.*)/bin/spxa" ] || break; sleep 0.1; done
assert_eq "SIGTERM, and npm goes on alone: its folder is left, and the installed version works" "yes 0.2.1 ready " "$([ -e "$(echo "$SCOPE"/.idd-update.*)/bin/spxa" ] && echo yes) $(have) $(pf)"
npm_has 0.2.1; go LATEST=0.3.0 STOP=0.3.0
assert_eq "SIGTERM while the new version is tried in its place: the run ends without a line" "yes []" "$([ "$RC" -gt 128 ] && echo yes) [$OUT]"
assert_eq "… and the one before is back" "0.2.1 spxa ready " "$(have) $(ls -A "$SCOPE") $(pf)"
npm_has 0.2.1
go LATEST=0.3.0 MEANWHILE="MEANWHILE= bash '$CUR' --platform linux-x64 > '$T/beside'; python3 '$RUN_ROOT/scripts/spec-change.py' preflight --cwd '$W/spec' --can-write yes --platform linux-x64 >> '$T/beside'"
assert_eq "another run during the download: it finds the command, and its preflight is ready" '→ spectra update: checked today already|{"status": "ready", "message": ""}' "$(paste -s -d '|' - < "$T/beside")"
row "… and the first one updates" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
npm_has 0.2.1; go LATEST=0.3.0 MEANWHILE="MEANWHILE= XDG_CACHE_HOME='$T/c2' bash '$CUR' --platform linux-x64 > '$T/beside'"
assert_eq "another run that has not checked that day, such as one after midnight" "→ spectra update: $BUSY" "$(cat "$T/beside")"
row "… the first one updates" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"; assert_eq "… and that is the version that is there" "0.3.0 spxa" "$(have) $(ls -A "$SCOPE")"
npm_has 0.2.1; go LATEST=0.3.0 MEANWHILE="'$W/put' '$SCOPE/spxa' 0.2.5"; row "somebody installs another version during the download" "skipped: the installed version is no longer 0.2.1"; assert_eq "… it stays" "0.2.5 spxa" "$(have) $(ls -A "$SCOPE")"

echo "spectra-current: a copy that is left alone"
left() { # label line: the line, no call that installs or asks for a version, nothing below the home folder
  row "$1" "$2"; assert_eq "… nothing was asked or installed" "" "$(calls 'npm [vi]')$(calls gh)$(calls 'brew ')"
  assert_eq "… and nothing was written" "" "$(ls -A "$T/me")"
}
fresh; go LATEST=0.3.0; left "no command" "skipped: there is no \`spectra\` or \`spxa\` on PATH"
OTHER="the command leads neither to the package in npm's global folder nor into Spectra.app"
fresh; mkdir -p "$T/mybin"; "$W/put" "$T/own" 0.2.1; ln -s "$T/own/bin/spxa" "$T/mybin/spectra"; ON="$T/mybin:$ON"
go LATEST=0.3.0; left "a program of one's own" "skipped: $OTHER"
fresh; "$W/put" "$T/repo/node_modules/$PKG" 0.2.1; ln -s "$T/repo/node_modules/$PKG/bin/spxa" "$T/prefix/bin/spxa"; ON="$T/prefix/bin:$ON"
go LATEST=0.3.0; left "the package of a project" "skipped: $OTHER"
npm_has 0.2.1; go LATEST=0.3.0 NPM_SAYS="$T/other"; left "npm's global folder is another one" "skipped: $OTHER"
npm_has 0.2.1; go LATEST=0.3.0 IDD_SKIP_SPECTRA_UPDATE=1; left "turned off" "off (IDD_SKIP_SPECTRA_UPDATE=1)"
# spectra-scenario: spec-on-every-issue / PATH holds a folder of the repository / which command the entries of PATH lead to
TWO="skipped: PATH has a relative entry, and with it the run calls another \`spectra\` or \`spxa\` than without it"
npm_has 0.2.1; "$W/put" "$T/repo/node_modules/$PKG" 0.1.1; mkdir "$T/repo/node_modules/.bin"; ln -s "../$PKG/bin/spxa" "$T/repo/node_modules/.bin/spxa"
ON="./node_modules/.bin:$ON"; go LATEST=0.3.0; left "the project's own copy comes first, through a relative entry" "$TWO"; assert_eq "… npm's copy is as it was" 0.2.1 "$(have)"
for e in . ""; do
  npm_has 0.2.1; printf '#!/bin/sh\necho ran > "%s"\n' "$T/ran" > "$T/repo/spectra"; chmod +x "$T/repo/spectra"
  ON="$e:$ON"; go LATEST=0.3.0; left "a file of the repository comes first, through the entry [$e]" "$TWO"; assert_true "… it did not run" "[ ! -e '$T/ran' ]"
done
for e in ./node_modules/.bin ../prefix/bin; do
  npm_has 0.2.1; ON="$e:$ON"; go LATEST=0.3.0; row "the relative entry $e leads to no other file" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
done
npm_has 0.2.1; BASH_AT="$(type -P bash)"
OUT=$(cd "$T/repo" && env -i HOME="$T/me" PATH=. "$BASH_AT" "$CUR" 2>&1); RC=$?
assert_eq "a PATH without an absolute entry" "0 → spectra update: skipped: PATH holds no absolute directory" "$RC $OUT"

echo "spectra-current: one check a day, also for two runs at once"
npm_has 0.2.1; mkdir -p "$DAYS"; mkfifo "$DAYS/$(date -u +%Y-%m-%d)"; go LATEST=0.3.0
row "something else has the name of the day" "checked today already"
npm_has 0.2.1; echo x > "$T/me/.cache"; go LATEST=0.3.0; row "the day cannot be noted" "skipped: the check cannot be noted in the cache folder"
assert_eq "… and npm is not asked" "" "$(calls 'npm [vi]')"
npm_has 0.2.1; go LATEST=0.2.1 XDG_CACHE_HOME="$T/cache"; assert_true "XDG_CACHE_HOME is used" "[ -d '$T/cache/idd/spectra-check' ] && [ ! -e '$T/me/.cache' ]"
npm_has 0.2.1; go LATEST=0.2.1 XDG_CACHE_HOME=relative; assert_true "a relative one is not" "[ -d '$DAYS' ] && [ -z \"\$(ls -A '$T/repo')\" ]"
npm_has 0.2.1; go LATEST=0.3.0 HOME=; row "no home folder" "skipped: the check cannot be noted in the cache folder"
npm_has 0.2.1; mkdir -p "$DAYS/2001-01-01" "$DAYS/2001-01-02" "$DAYS/2999-01-01" "$DAYS/mine"; echo x > "$DAYS/2001-01-01/kept"; go LATEST=0.2.1
assert_eq "only empty folders of earlier days are removed" "2001-01-01 $(date -u +%Y-%m-%d) 2999-01-01 mine" "$(ls "$DAYS" | paste -s -d ' ' -)"
npm_has 0.2.1
for i in 1 2; do
  (cd "$T/repo" && env -i HOME="$T/me" PATH="$ON" W="$W" T="$T" LOG="$LOG" LATEST=0.3.0 bash "$CUR" --platform linux-x64 > "$T/out$i" 2>&1) &
done; wait
assert_eq "two runs at once: one of them asks npm" 1 "$(grep -c '^npm view' "$LOG")"
assert_eq "… and the other says so" 1 "$(cat "$T/out1" "$T/out2" | grep -c '^→ spectra update: checked today already$')"
assert_eq "… one of them updates" "1 0.3.0" "$(cat "$T/out1" "$T/out2" | grep -c '^→ spectra update: updated from 0.2.1 to 0.3.0[.]') $(have)"

# ── the desktop app ─────────────────────────────────────────────────────────
echo "spectra-current: the desktop app"
# spectra-scenario: spec-on-every-issue / The desktop app is in use / what happens to the desktop app
PLAT=darwin-arm64
appv() { python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["CFBundleShortVersionString"])' "$APP/Contents/Info.plist"; }
UP='brew upgrade --cask spectra-app'
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1
row "Homebrew installed it, it is older and closed" "updated from 3.0.0 to 3.1.1 with Homebrew"; assert_eq "… it is there" 3.1.1 "$(appv)"
assert_eq "… Homebrew may refresh itself to compare, and not again to install; it cleans up nothing" \
  "brew --caskroom|brew outdated --cask --greedy --json=v2 spectra-app|$UP (no auto-update) (no cleanup)" "$(calls brew)"
go RELEASE=v3.2.0 CASK=3.2.0; row "the same day again" "checked today already"; assert_eq "… nobody is asked" "" "$(calls gh)$(calls brew)"
app_has 3.1.1 brew; go RELEASE=v3.1.1 CASK=3.1.1; row "the app updated itself, and Homebrew does not know" "3.1.1 is up to date"; assert_eq "… Homebrew is not called" "" "$(calls brew)"
app_has 3.1.0 brew; go RELEASE=v3.1.1 CASK=3.0.9; row "Homebrew offers an older one than the app" "3.1.1 is out, 3.1.0 stays: Homebrew does not offer a newer one yet"
refute_grep "… and nothing is installed" "$UP" "$(cat "$LOG")"
app_has 3.1.0 brew; go RELEASE=v3.1.1; row "Homebrew does not have it yet" "3.1.1 is out, 3.1.0 stays: Homebrew does not offer a newer one yet"
OPEN="3.1.1 is out, 3.0.0 stays: Spectra is open, or it cannot be told. Close it and run: $UP"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 PROCS="$APP/Contents/MacOS/app"; row "the app is open" "$OPEN"; assert_eq "… it stays" 3.0.0 "$(appv)"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 PGREP_RC=3; row "pgrep fails" "$OPEN"; assert_eq "… it stays" 3.0.0 "$(appv)"
GET="Homebrew did not install this app. Get it from https://github.com/kaochenlong/spectra-app/releases/latest"
app_has 3.0.0; go RELEASE=v3.1.1 CASK=3.1.1; row "Homebrew did not install it" "3.1.1 is out, 3.0.0 stays: $GET"; refute_grep "… nothing is installed" "$UP" "$(cat "$LOG")"
app_has 3.0.0; "$W/bundle" "$T/other/Spectra.app" 3.0.0; mkdir -p "$T/Caskroom/spectra-app/3.0.0"; ln -s "$T/other/Spectra.app" "$T/Caskroom/spectra-app/3.0.0/Spectra.app"
go RELEASE=v3.1.1 CASK=3.1.1; row "Homebrew installed another copy, not the one in use" "3.1.1 is out, 3.0.0 stays: $GET"
app_has 3.0.0; ON="$T/bin:$W/fake:$W/sys"; go RELEASE=v3.1.1; row "there is no Homebrew" "3.1.1 is out, 3.0.0 stays: $GET"
app_has 3.0.0 brew; go RELEASE=v4.0.0 CASK=4.0.0; row "another first number" "4.0.0 is out, 3.0.0 stays: it is another major version. Get it from https://github.com/kaochenlong/spectra-app/releases/latest"
app_has 3.1.0 brew; go RELEASE=v3.1.1 CASK=4.0.0; row "Homebrew offers another first number" "3.1.1 is out, 3.1.0 stays: Homebrew does not offer a newer one yet"
app_has 3.0.0 brew; go CASK=3.1.1; row "GitHub does not answer" "failed: GitHub did not name a released version; 3.0.0 stays"; assert_eq "… Homebrew is not called" "" "$(calls brew)"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 BREW_FAILS=1; row "Homebrew cannot install it" "failed: Homebrew did not install 3.1.1; 3.0.0 stays. To see why: $UP"
# spectra-scenario: spec-on-every-issue / The desktop app does not run after its update / what an update of the desktop app that goes wrong leaves
appw() { echo "$(appv) $(ls -A "$T/apps" | paste -s -d ' ' -) $(readlink "$APP/Contents/Current") $("$T/bin/spectra" --version) $(pf "${1:-}")"; }
WHOLE="3.0.0 Spectra.app MacOS spxa 3.0.0 (core 3.1.0) ready "
BACK="failed: Spectra does not run after the update to 3.1.1; 3.0.0 is back, from a copy"
app_has 3.0.0 brew; assert_eq "before: the preflight is ready" "$WHOLE" "$(appw)"
go RELEASE=v3.1.1 CASK=3.1.1 BROKEN=3.1.1; row "the new version does not run" "$BACK"; assert_eq "… the one before is there, whole, and alone" "$WHOLE" "$(appw 3.1.1)"
rm -r "$DAYS"; go RELEASE=v3.1.1; row "… the next day Homebrew, which counts 3.1.1 as installed, offers nothing" "3.1.1 is out, 3.0.0 stays: Homebrew does not offer a newer one yet"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 MEANWHILE="exit 1"; row "Homebrew takes the app away and then fails" "$BACK"; assert_eq "… the one before is there" "$WHOLE" "$(appw)"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 MEANWHILE='kill -TERM $RUN; exit 1'
assert_eq "SIGTERM while Homebrew works: the run ends without a line, and the one before is there" "yes [] $WHOLE" "$([ "$RC" -gt 128 ] && echo yes) [$OUT] $(appw)"
app_has 3.0.0 brew; go RELEASE=v3.1.1 CASK=3.1.1 MEANWHILE='kill -KILL $RUN; exit 1'
assert_eq "SIGKILL: the app is as Homebrew left it, and the copy is beside it" "gone 3.0.0" "$([ -e "$APP" ] || echo gone) $(APP="$(echo "$T/apps"/.idd-update.*)/old" && appv)"
NO_COPY="3.1.1 is out, 3.0.0 stays: no copy of it can be made, and the new one may not run. To take it: $UP"
for t in cp mktemp; do
  app_has 3.0.0 brew; mkdir "$T/stuck"; ON="$T/stuck:$ON"   # cp stops halfway, as on a full disk
  printf '#!/bin/sh\n[ "$1" != -RPp ] || /bin/mkdir "$3"\nexit 1\n' > "$T/stuck/$t"; chmod +x "$T/stuck/$t"; go RELEASE=v3.1.1 CASK=3.1.1
  row "no copy can be made ($t fails)" "$NO_COPY"; refute_grep "… nothing is installed" "$UP" "$(cat "$LOG")"; assert_eq "… and nothing is left" "$WHOLE" "$(appw)"
done
app_has 3.0.0 brew; mkdir "$T/apps/.idd-update.other"; go RELEASE=v3.1.1 CASK=3.1.1; row "another run is at it" "$BUSY"; refute_grep "… nothing is installed" "$UP" "$(cat "$LOG")"
assert_eq "… the app stays, and the folder of that run" "3.0.0 .idd-update.other Spectra.app ready " "$(appv) $(ls -A "$T/apps" | paste -s -d ' ' -) $(pf)"
app_has 3.0.0 brew; mkdir "$T/stuck"; printf '#!/bin/sh\ncase "$1" in */old) exit 1 ;; esac\nexec /bin/mv "$@"\n' > "$T/stuck/mv"; chmod +x "$T/stuck/mv"; ON="$T/stuck:$ON"
go RELEASE=v3.1.1 CASK=3.1.1 BROKEN=3.1.1; KEPT="$(echo "$T/apps"/.idd-update.*)/old"
row "the one before cannot be put back" "failed: Spectra does not run after the update to 3.1.1, and 3.0.0 could not be put back. It is in $KEPT"; assert_eq "… it is there, and the preflight says what is missing" "3.0.0 install-spectra install Spectra" "$(APP="$KEPT" && appv) $(pf)"
app_has 3.0.0 brew; echo x > "$APP/Contents/Info.plist"; go RELEASE=v3.1.1 CASK=3.1.1; left "the version of the app cannot be read" "skipped: the installed version cannot be read, or is not a released one"

# ── a desktop app that is installed and not used ────────────────────────────
echo "spectra-current: the desktop app is installed, and the npm command is used"
# spectra-scenario: spec-on-every-issue / The desktop app is installed and the npm command is used / when the hidden desktop app is named
hint() { printf '%s\n' "$OUT" | sed -n 's/^→ spectra desktop app: //p'; }
npm_has 0.3.0; "$W/bundle" "$T/me/Applications/Spectra.app" 3.1.1; go LATEST=0.3.0
row "only spxa, the app in the Applications folder of the home folder" "0.3.0 is up to date" 2
assert_eq "… named, with the command" "installed in ~/Applications, but IDD uses the command of the npm package. To use the app: ln -s ~/Applications/Spectra.app/Contents/MacOS/spectra <a directory on PATH>/spectra" "$(hint)"
assert_grep "… before the line about the update" "→ spectra desktop app: " "$(printf '%s\n' "$OUT" | sed -n 1p)"
go LATEST=0.3.0; row "… and on every run, not once a day" "checked today already" 2
npm_has 0.3.0; "$W/bundle" "$T/apps/Spectra.app" 3.1.1; mkdir -p "$T/me/my bin"; ln -s "$T/prefix/bin/spxa" "$T/me/my bin/spectra"; ON="$T/me/my bin:$ON"
go LATEST=0.3.0; row "a link \`spectra\` of one's own to spxa" "0.3.0 is up to date" 2
assert_grep "… the command replaces that link" "ln -sfn " "$(hint)"; assert_grep "… and names it" ' ~/my\ bin/spectra' "$(hint)"
CMD="$(hint)"; CMD="${CMD#*To use the app: }"; HOME="$T/me" bash -c "$CMD"
assert_eq "… and works when it is run" "$T/apps/Spectra.app/Contents/MacOS/spectra" "$(readlink "$T/me/my bin/spectra")"
go LATEST=0.3.0 RELEASE=v3.1.1; row "… afterwards the app is the one in use" "checked today already"
IN_MY_APPS="installed in ~/Applications, but IDD uses the command of the npm package. To use the app: ln -s ~/Applications/Spectra.app/Contents/MacOS/spectra <a directory on PATH>/spectra"
fresh; "$W/put" "$T/pnpm/5/node_modules/$PKG" 0.3.0; mkdir "$T/pn"; ln -s "$T/pnpm/5/node_modules/$PKG/bin/spxa" "$T/pn/spxa"; ON="$T/pn:$ON"; "$W/bundle" "$T/me/Applications/Spectra.app" 3.1.1
go LATEST=0.3.0; row "spxa from another package manager" "skipped: $OTHER" 2; assert_eq "… the app is named as well" "$IN_MY_APPS" "$(hint)"
npm_has 0.3.0; mkdir "$T/shims"; printf '#!/bin/sh\nexec "%s" "$@"\n' "$T/prefix/bin/spxa" > "$T/shims/spxa"; chmod +x "$T/shims/spxa"; ON="$T/shims:$ON"; "$W/bundle" "$T/me/Applications/Spectra.app" 3.1.1
go LATEST=0.3.0; row "the shim of a version manager" "skipped: $OTHER" 2; assert_eq "… the app is named as well" "$IN_MY_APPS" "$(hint)"
fresh; mkdir "$T/mybin"; "$W/put" "$T/own" 0.2.1; ln -s "$T/own/bin/spxa" "$T/mybin/spectra"; ON="$T/mybin:$ON"; "$W/bundle" "$T/apps/Spectra.app" 3.1.1
go LATEST=0.3.0; row "a \`spectra\` of one's own that is no npm package: no such line" "skipped: $OTHER"
PLAT=linux-x64; npm_has 0.3.0; "$W/bundle" "$T/apps/Spectra.app" 3.1.1; go LATEST=0.3.0; row "not on macOS: no such line" "0.3.0 is up to date"
PLAT=darwin-arm64; npm_has 0.3.0; go LATEST=0.3.0; row "no desktop app: no such line" "0.3.0 is up to date"
npm_has 0.3.0; "$W/bundle" "$T/apps/Spectra.app" 3.1.1; go LATEST=0.3.0 IDD_SKIP_SPECTRA_UPDATE=1; row "turned off: no such line" "off (IDD_SKIP_SPECTRA_UPDATE=1)"
app_has 3.1.1; go RELEASE=v3.1.1; row "the app is the one in use: no such line" "3.1.1 is up to date"

fresh; for a in "--what x" "--platform" "x"; do
  OUT=$(env -i HOME="$T/me" PATH="$ON" bash "$CUR" $a 2>/dev/null); RC=$?; assert_eq "[$a] is exit 64, with nothing on stdout" "64 []" "$RC [$OUT]"
done

# ── the contract ────────────────────────────────────────────────────────────
echo "spectra-current: a command that prints no skill text is updated, and the preflight asked again"
# spectra-scenario: spec-on-every-issue / The command in use is too old for the wrapper / the preflight after the update
PLAT=linux-x64; npm_has 0.2.1
assert_eq "before: the preflight asks for an update" "install-spectra update Spectra:" "$(pf 0.2.1)"
go LATEST=0.3.0 BROKEN=0.2.1; row "the update" "updated from 0.2.1 to 0.3.0. To go back: npm install -g $PKG@0.2.1$STAY"
assert_eq "after: ready" "ready " "$(pf 0.2.1)"
npm_has 0.2.1; go LATEST=0.2.1 BROKEN=0.2.1; row "there is no newer version" "0.2.1 is up to date"
assert_eq "… the preflight answers the same" "install-spectra update Spectra:" "$(pf 0.2.1)"
npm_has 0.2.1; go LATEST=0.3.0 BROKEN="0.2.1 0.3.0"; row "the new one does not run either" "failed: 0.3.0 does not run here; 0.2.1 stays. $(why)"
assert_eq "… the preflight answers the same" "install-spectra update Spectra:" "$(pf 0.2.1)"

echo "spectra-current: where it is called"
# spectra-scenario: spec-on-every-issue / An issue that needs no spec / where the update is called
NAME='保持 Spectra 最新'
awk -v h="### $NAME" 'index($0, h) == 1 {f=1; next} f && /^##/ {exit} f' "$REF" > "$W/section"
awk '/^```bash$/{b=1; n++; next} b && /^```$/{b=0} b; END {exit n != 1}' "$W/section" > "$W/block.sh"
assert_exit "the contract has one bash block for it, in a section of its own" 0 "$?"
for sh in bash zsh; do
  shp=$(type -P "$sh") || { echo "  - SKIP no $sh here"; continue; }
  npm_has 0.2.1; : > "$LOG"
  block() { OUT=$(cd "$T" && env -i HOME="$T/me" PATH="$ON" W="$W" T="$T" LOG="$LOG" LATEST=0.3.0 CLAUDE_PLUGIN_ROOT="$PLUGIN" CWD="$T/repo" "$shp" "$W/block.sh" 2>&1); RC=$?; }
  block; assert_eq "$sh: the block, as written, does it" "0 0.3.0 1" "$RC $(have) $(printf '%s\n' "$OUT" | grep -c '^→ spectra update: updated from 0.2.1 to 0.3.0')"
  npm_has 0.2.1; "$W/put" "$T/repo/node_modules/$PKG" 0.1.1; mkdir "$T/repo/node_modules/.bin"; ln -s "../$PKG/bin/spxa" "$T/repo/node_modules/.bin/spxa"; ON="./node_modules/.bin:$ON"
  block; assert_eq "$sh: … a relative entry of PATH is seen from the folder of the run, not of the session" "0 0.2.1 → spectra update: $TWO" "$RC $(have) $OUT"
done
# Whole sentences: a word of each would still be there when the sentence says the opposite
says() { assert_eq "$1" 1 "$(grep -cF -- "$2" <<< "$3")"; }   # label sentence text
SEC="$(cat "$W/section")"
says "the contract says when it is run, and with which time limit" "第 2 步決定要寫規格之後跑一次，在 propose 之前，也在下面的「建立規格目錄」之前（Bash 工具的 timeout 600000）：" "$SEC"
says "… that the run goes on without a question" "把它印的行轉給人，然後照原來的流程往下，不停下，也不問人。" "$SEC"
says "… the two cases in which the preflight is asked again first" "下面兩種情況先重跑一次本步的 preflight 區塊，照它的答案做：印了 \`→ spectra update: failed:\`，或沒有印出 \`→ spectra update:\` 就結束（例如時限到了）。正在用的那一份還能用時，答案和原來一樣，照樣往下。" "$SEC"
says "… that an unattended run does it too, and not the first install" "無人值守的 run 也跑：安裝那一題說過之後會自動更新；人自己裝的，README 寫了怎麼關掉。第一次安裝仍照上一段，無人值守時不裝。" "$SEC"
says "… how often" "- 一天最多檢查一次，記在 \`~/.cache/idd/spectra-check/\`（有設 \`XDG_CACHE_HOME\` 時在它底下）以日期為名的空資料夾。" "$SEC"
says "… what is updated, and what is not" "只更新正在用的那一份：npm 全域安裝的 \`spxa\`，或 Homebrew 裝的桌面版，而且版本的第一個數字相同（\`spxa\` 裡的 Spectra 也一樣）；其他情況只說一聲，\`spxa\` 新版的授權條款不同時也是，由人自己讀過再更新。" "$SEC"
says "… what is left when the new version does not run" "npm 的新版先裝在原來那一份旁邊，印得出 skill 內文才換上；桌面版先留一份複本，新版不能用就放回去。" "$SEC"
says "… how to turn it off" "人可以設 \`IDD_SKIP_SPECTRA_UPDATE=1\` 整個關掉。" "$SEC"
says "… when it is not run" "- 不必寫規格、preflight 回 \`third-party\` 或 \`declined\`、或照上表要停下的 status，都不跑。" "$SEC"
says "… what to do with a message that asks for an update" "- 例外是 \`install-spectra\` 而 \`message\` 以 \`update Spectra:\` 開頭：要寫規格就先跑這一段，再重跑一次本步的 preflight 區塊，照它的答案做；仍然是這個答案就停下。只做一次。" "$SEC"
says "… what Phase 0 of /idd-all does with that message" "印一行就往下走，留到這裡更新；它不查那一份更新得了嗎，所以更新不了的也會往下走，到這裡才停。更新關掉時就停在那裡。" "$SEC"
says "… that the person decides about the hidden app" "由人決定，不替人改連結。" "$SEC"
says "the table of step 1 sends that message there" "\`update Spectra:\` 開頭的，是找到的指令印不出它的 skill 內文，要更新，#648；先照「$NAME」更新，再跑一次 preflight，仍然這樣才停下，#747" "$(grep -F '| `install-spectra` |' "$REF")"
says "the question before the first install says what follows from a yes, and how to turn it off" "也說明 IDD 之後一天最多檢查一次有沒有新版並自動更新，無人值守的 run 也會，設 \`IDD_SKIP_SPECTRA_UPDATE=1\` 可以關掉（#747）。" "$(grep -F -- '- `→ spectra install: ask`' "$REF")"
for s in idd-implement idd-plan idd-all; do
  f="$PLUGIN/skills/$s/SKILL.md"
  assert_eq "$s points to the section once, and holds no copy of the call" "1 0" "$(grep -c "$NAME" "$f") $(grep -c 'spectra-current' "$f")"
done
at_step() { sed -n "/^$2/,/^$3/p" "$PLUGIN/skills/$1/SKILL.md"; }
says "idd-all does it in its own spec preflight, and looks the table up with the new status" "這個 tier 一定寫規格：回 \`ready\`、\`init-openspec\`，或 \`message\` 以 \`update Spectra:\` 開頭的 \`install-spectra\` 時，照下表做之前先照契約第 1 步的「$NAME」跑一次（#747）；那一段說要重跑 preflight 時，重跑上面的區塊，用新的 status 查下表。" "$(at_step idd-all '#### Step 3b.0: ' '#### Step 3b.0.5: ')"
IMPL="$(at_step idd-implement '### Step 0.6: ' '### Step 1: ')"
says "idd-implement does it in Step 0.6, when the issue leaves a spec" "會改變行為就寫規格（change 名稱 \`idd-<N>-<slug>\`），先照契約第 1 步的「$NAME」跑一次，接著照那一段往下，不停下來問（#747）；" "$IMPL"
says "… and before it stops for a command that is too old" "其他的 \`install-spectra\` 停下（\`message\` 以 \`update Spectra:\` 開頭時先照契約更新一次，#747）。" "$IMPL"
says "idd-plan does it in Step 2, when the issue leaves a spec" "再決定這張 issue 留下什麼，要寫規格就照契約第 1 步的「$NAME」跑一次（#747）。" "$(at_step idd-plan '### Step 2: ' '### Step 2.5: ')"

# npm_has … go: every stand-in of npm in this suite noted a call without -g
assert_eq "every call of npm had -g, so no .npmrc of the repository was read" "" "$(cat "$W/without-g" 2>/dev/null)"

print_summary "spectra-current"
