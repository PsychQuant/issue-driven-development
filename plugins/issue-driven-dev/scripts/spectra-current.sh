#!/usr/bin/env bash
# spectra-current.sh — bring the copy of Spectra that IDD uses up to date, at most one check a day (#747).
#
# Usage: spectra-current.sh [--platform <system>-<processor>] [--appdir <dir>]
#   Both are for tests only, as in `spec-change.py preflight`: they replace the detected platform and /Applications.
#
# references/spec-wrapper.md step 1 calls it when an issue is going to leave a spec. It prints one line that begins
# `→ spectra update: `, and exits 0 whatever happened, because a failure here stops no run (64: an argument it does not
# know). On macOS a line that begins `→ spectra desktop app: ` comes first when the desktop app is installed and the npm
# command is the one in use: the app is hidden, and nobody would know. That line has no day; it is printed every time.
#
# The copy in use is the first `spectra` on PATH, or `spxa` when there is none, as everywhere else in IDD. Two kinds are
# updated, each within the same first number of the version; any other copy is left alone, and nothing is written for it:
#   npm      the package in npm's global folder. The version npm names is installed beside it and tried there, and the two
#            change places only when it prints the skills the wrapper follows. Until then the installed one stays in use.
#            With other licence terms it is not taken: accepting them is for the person
#   desktop  Spectra.app, when Homebrew installed this very bundle and it is not open; otherwise only reported. Homebrew
#            replaces the app in its place, so a copy is made first, and put back when the new one does not run
# IDD_SKIP_SPECTRA_UPDATE=1 turns all of it off.
#
# The day is noted with an empty folder: mkdir makes it for one run only and refuses whatever has the name, so there is
# no lock and no file to read. What npm and Homebrew print is not passed on: it can hold a path of the home folder.
# npm is told how long to wait for an answer. Nothing here stops a process; the Bash tool has a time limit (the decision
# of 2026-12-17 on #742).
set -u
PLATFORM="" APPDIR=/Applications
while [ "$#" -gt 0 ]; do
  case "$#:$1" in
    1:*) echo "spectra-current: $1 needs a value, or is not known" >&2; exit 64 ;;
    *:--platform) PLATFORM="$2" ;;
    *:--appdir) APPDIR="$2" ;;
    *) echo "spectra-current: unknown argument: $1" >&2; exit 64 ;;
  esac
  shift 2
done

PKG=@kaochenlong/spxa
RELEASES=https://github.com/kaochenlong/spectra-app/releases/latest
LICENCE=https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE
LEFT_ALONE="skipped: the command leads neither to the package in npm's global folder nor into Spectra.app"
UNREAD="skipped: the installed version cannot be read, or is not a released one"
HOME="${HOME:-}"
say() { printf '→ spectra update: %s\n' "$1"; exit 0; }
stays() { say "$NEW is out, $OLD stays: $1"; }

real() { python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1" 2>/dev/null; }   # macOS before 12.3 has no readlink -f
shown() { # a path as a person can paste it into a shell, the home folder as ~
  if [ -n "$HOME" ] && [ "${1#"$HOME"/}" != "$1" ]; then printf '~/%q' "${1#"$HOME"/}"; else printf '%q' "$1"; fi
}

# Three numbers, nothing before or after them, so no prerelease; short enough that the three fit into one integer.
RELEASED='^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$'
released() { [[ "$1" =~ $RELEASED ]]; }
as_integer() { released "$1"; echo $((BASH_REMATCH[1] * 1000000000000 + BASH_REMATCH[2] * 1000000 + BASH_REMATCH[3])); }
newer() { [ "$(as_integer "$1")" -gt "$(as_integer "$2")" ]; }   # both are `released`
same_major() { [ "${1%%.*}" = "${2%%.*}" ]; }

SKILL=propose
works() { # does this command print the text of the skills the wrapper follows, and end well? The preflight asks the same (#648)
  local text   # SKILL is the one it does not print
  for SKILL in propose apply verify; do
    text=$("$1" instructions --skill "$SKILL" 2>/dev/null </dev/null) || return 1
    case "$text" in *[![:space:]]*) ;; *) return 1 ;; esac
  done
}

claim_day() { # the run that can make the folder of today checks; the others, and every later run of the day, do not
  local cache="" dir day old
  case "${XDG_CACHE_HOME:-}:$HOME" in /*) cache="$XDG_CACHE_HOME" ;; *:/*) cache="$HOME/.cache" ;; esac
  dir="$cache/idd/spectra-check"; day="$dir/$(date -u +%Y-%m-%d)"
  if [ -z "$cache" ] || ! mkdir -p "$dir" 2>/dev/null || ! mkdir "$day" 2>/dev/null; then
    [ -z "$cache" ] || [ ! -e "$day" ] || say "checked today already"
    say "skipped: the check cannot be noted in the cache folder"
  fi
  for old in "$dir"/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]; do [[ "$old" < "$day" ]] && rmdir "$old" 2>/dev/null; done
}

# ── the version before, until the new one runs ──────────────────────────────
STAGE="" RUNS=""
stage() { # a folder of its own beside $AT, where a rename is enough to put a version in its place
  local other
  find "${AT%/*}" -maxdepth 1 -name '.idd-update.*' -mtime +1 -exec rm -rf {} + 2>/dev/null   # of a run that was killed
  STAGE=$(mktemp -d "${AT%/*}/.idd-update.XXXXXX" 2>/dev/null) || return 1
  trap settle EXIT
  # The folder of the day does not stop a run that looks at another one: after midnight, or with its own XDG_CACHE_HOME.
  # Of two runs that both have a folder here, the later one at least sees the other's
  for other in "${AT%/*}"/.idd-update.*; do
    [ "$other" = "$STAGE" ] || say "skipped: another run is updating it, or was cut off less than two days ago"
  done
}
settle() { # however this ends, also by a signal: unless the new version was seen to run in its place, the one before is there
  if [ -z "$RUNS" ] && [ -e "$STAGE/old" ]; then
    [ ! -e "$AT" ] || mv "$AT" "$STAGE/new" 2>/dev/null || return 0
    mv "$STAGE/old" "$AT" 2>/dev/null || return 0
  fi
  rm -rf "$STAGE"
}

# ── the desktop app ─────────────────────────────────────────────────────────
app_version() {
  python3 -I -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["CFBundleShortVersionString"])' "$AT/Contents/Info.plist" 2>/dev/null
}
from_homebrew() { # is the bundle in use the one Homebrew keeps a link to?
  local link
  type -P brew >/dev/null || return 1
  for link in "$(brew --caskroom 2>/dev/null </dev/null)"/spectra-app/*/Spectra.app; do [ "$(real "$link")" != "$AT" ] || return 0; done
  return 1
}
update_app() {
  local upgrade="brew upgrade --cask spectra-app" cask got
  AT="${REAL%/Contents/MacOS/*}"
  OLD=$(app_version); released "$OLD" || say "$UNREAD"
  claim_day
  # GitHub first: Homebrew refreshes its own data to answer, which is worth the time only when there is something new
  NEW=$(gh api repos/kaochenlong/spectra-app/releases/latest --jq .tag_name 2>/dev/null </dev/null); NEW="${NEW#v}"
  released "$NEW" || say "failed: GitHub did not name a released version; $OLD stays"
  newer "$NEW" "$OLD" || say "$OLD is up to date"
  same_major "$NEW" "$OLD" || stays "it is another major version. Get it from $RELEASES"
  from_homebrew || stays "Homebrew did not install this app. Get it from $RELEASES"
  # The app updates itself as well, so Homebrew's record can be older than the app: compare with the app's own version
  cask=$(brew outdated --cask --greedy --json=v2 spectra-app 2>/dev/null </dev/null | jq -r '.casks[0].current_version | strings' 2>/dev/null)
  released "$cask" && newer "$cask" "$OLD" && same_major "$cask" "$OLD" || stays "Homebrew does not offer a newer one yet"
  # Homebrew would quit an open app. Its program is named `app`, so look for the path; 1 is pgrep's "none", nothing else is
  pgrep -f '/Spectra[.]app/Contents/MacOS/' >/dev/null 2>&1
  [ "$?" = 1 ] || stays "Spectra is open, or it cannot be told. Close it and run: $upgrade"
  # `old` only when the copy is complete: settle puts back whatever has that name
  stage && cp -RPp "$AT" "$STAGE/copy" 2>/dev/null && mv "$STAGE/copy" "$STAGE/old" 2>/dev/null ||
    stays "no copy of it can be made, and the new one may not run. To take it: $upgrade"
  # The version that was just compared, so no second refresh; and no clean-up of other packages
  HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew upgrade --cask spectra-app >/dev/null 2>&1 </dev/null
  got=$(app_version)
  released "$got" && works "$CMD" && RUNS=yes
  settle
  [ -z "$RUNS" ] || [ "$got" = "$OLD" ] || say "updated from $OLD to $got with Homebrew"
  [ "$(app_version)" = "$OLD" ] || say "failed: Spectra does not run after the update to $cask, and $OLD could not be put back. It is in $(shown "$STAGE/old")"
  [ "$got" != "$OLD" ] || say "failed: Homebrew did not install $cask; $OLD stays. To see why: $upgrade"
  say "failed: Spectra does not run after the update to $cask; $OLD is back, from a copy"
}

# ── npm ─────────────────────────────────────────────────────────────────────
name_hidden_app() { # the desktop app is installed, and the npm command is the one in use: say how to change that
  local dir app fix
  case "$PLATFORM" in darwin*) ;; *) return ;; esac
  # `spxa` is the name of the npm package's command, whoever installed it: npm, pnpm, a version manager with its shims
  case "${CMD##*/}:$REAL" in spxa:*|*/node_modules/"$PKG"/*) ;; *) return ;; esac
  for dir in "$APPDIR" "$HOME/Applications"; do
    [ -d "$dir/Spectra.app" ] || continue
    app=$(shown "$dir/Spectra.app/Contents/MacOS/spectra")
    # With only `spxa` on PATH any directory will do; a `spectra` of the user's own has the name already
    fix="ln -s $app <a directory on PATH>/spectra"; [ "${CMD##*/}" != spectra ] || fix="ln -sfn $app $(shown "$CMD")"
    printf '→ spectra desktop app: installed in %s, but IDD uses the command of the npm package. To use the app: %s\n' "$(shown "$dir")" "$fix"
    return
  done
}
npm_version() { jq -r '.version | strings' "$AT/package.json" 2>/dev/null; }
# `spxa --version` prints `spxa 0.2.1 (core 3.1.0)`: the package has a number of its own beside the version of Spectra in it
CORE='[(]core ([0-9]+)[.]'
core_major() { [[ "$("$1" --version 2>/dev/null </dev/null)" =~ $CORE ]] && echo "${BASH_REMATCH[1]}"; }
not_taken() { # the command for the person leaves the installed version alone as well: a folder of its own, and no script of the package
  say "failed: $NEW $1; $OLD stays. To see why, in a folder of its own: "'d=$(mktemp -d); npm install -g --prefix "$d" --ignore-scripts '"$PKG@$NEW"' && "$d/bin/spxa" instructions --skill '"$SKILL"
}
NATIVE="node_modules/${PKG%/*}/spxa-*"   # the package with the program for this processor; npm ends well without it too
terms() { cat "$1/LICENSE" "$1"/$NATIVE/LICENSE 2>/dev/null; }
update_npm() {
  local global settings core next new
  PREFIX="${REAL%%/lib/node_modules/"$PKG"/*}"; AT="$PREFIX/lib/node_modules/$PKG"
  # -g with every npm command: without it npm reads the .npmrc of the folder it runs in, which is the repository
  global=$(npm prefix -g 2>/dev/null </dev/null) && [ -n "$global" ] && [ "$(real "$global")" = "$PREFIX" ] || say "$LEFT_ALONE"
  OLD=$(npm_version); released "$OLD" || say "$UNREAD"
  claim_day
  NEW=$(npm view -g "$PKG" dist-tags.latest --json --fetch-timeout=20000 --fetch-retries=0 2>/dev/null </dev/null | jq -r 'strings' 2>/dev/null)
  released "$NEW" || say "failed: npm did not name a released version; $OLD stays"
  newer "$NEW" "$OLD" || say "$OLD is up to date"
  same_major "$NEW" "$OLD" || stays "it is another major version. To take it: npm install -g $PKG@$NEW"

  # npm takes the installed package away before it downloads the next one, and a run that is stopped then has none. So the
  # new one goes into a folder beside it, where a rename is enough to put it in place.
  stage || stays "nothing can be written beside it. To take it: npm install -g $PKG@$NEW"
  next="$STAGE/bin/spxa" new="$STAGE/lib/node_modules/$PKG"
  # --prefix alone would take npm's own settings, such as a registry, from that folder too. --fetch-timeout is the time
  # without an answer, so it ends a download that hangs and not one that is slow. No script of the package runs: it has none
  settings=$(npm config get globalconfig -g 2>/dev/null </dev/null) || settings="$PREFIX/etc/npmrc"   # npm's default
  npm install -g --prefix "$STAGE" --globalconfig "$settings" --ignore-scripts --fetch-timeout=60000 --fetch-retries=1 \
    "$PKG@$NEW" >/dev/null 2>&1 </dev/null || not_taken "could not be installed"
  compgen -G "$new/$NATIVE" >/dev/null || not_taken "does not run here"
  # Before it runs: whoever installs and uses it accepts its licence, and a new version can come with other terms
  [ "$(terms "$new")" = "$(terms "$AT")" ] ||
    stays "its licence terms are not the same, and IDD accepts none for you. Read them: $LICENCE - and when you accept them, update it yourself: npm install -g $PKG@$NEW"
  works "$next" || not_taken "does not run here"
  core=$(core_major "$CMD"); [ -z "$core" ] || [ "$(core_major "$next")" = "$core" ] ||
    stays "it carries another major version of Spectra. To take it: npm install -g $PKG@$NEW"

  [ "$(npm_version)" = "$OLD" ] || say "skipped: the installed version is no longer $OLD"
  mv "$AT" "$STAGE/old" 2>/dev/null && mv "$new" "$AT" 2>/dev/null && works "$CMD" && RUNS=yes &&
    say "updated from $OLD to $NEW. To go back: npm install -g $PKG@$OLD, and set IDD_SKIP_SPECTRA_UPDATE=1 to stay there"
  settle
  [ "$(npm_version)" = "$OLD" ] || say "failed: $NEW does not run in the place of $OLD, and $OLD could not be put back. Run: npm install -g $PKG@$OLD"
  say "failed: $NEW does not run in the place of $OLD; $OLD stays"
}

[ "${IDD_SKIP_SPECTRA_UPDATE:-}" != 1 ] || say "off (IDD_SKIP_SPECTRA_UPDATE=1)"
AS_IS=$(type -P spectra || type -P spxa)   # what the run calls next, with PATH as it is
# #748: only the absolute entries of PATH: an empty or relative one is the repository, and a file in it would run
P_LEFT="$PATH:"; P_ABS=""; while [ -n "$P_LEFT" ]; do case "$P_LEFT" in /*) P_ABS="${P_ABS:+$P_ABS:}${P_LEFT%%:*}" ;; esac; P_LEFT="${P_LEFT#*:}"; done
[ -n "$P_ABS" ] || say "skipped: PATH holds no absolute directory"
export PATH="$P_ABS"
[ -n "$PLATFORM" ] || PLATFORM=$(uname -s | tr '[:upper:]' '[:lower:]')
CMD=$(type -P spectra || type -P spxa) || say 'skipped: there is no `spectra` or `spxa` on PATH'
[ "$AS_IS" -ef "$CMD" ] || say 'skipped: PATH has a relative entry, and with it the run calls another `spectra` or `spxa` than without it'
REAL=$(real "$CMD")
case "$REAL" in
  */Spectra.app/Contents/MacOS/*) update_app ;;
  */lib/node_modules/"$PKG"/*) name_hidden_app; update_npm ;;
  *) name_hidden_app; say "$LEFT_ALONE" ;;
esac
