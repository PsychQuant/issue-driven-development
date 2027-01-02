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
#   npm      the package in npm's global folder. The version npm names is the one that is installed; when it does not
#            print the skills the wrapper follows, the one before is installed again
#   desktop  Spectra.app, when Homebrew installed this very bundle and it is not open; otherwise only reported
# IDD_SKIP_SPECTRA_UPDATE=1 turns all of it off.
#
# The day is noted with an empty folder: mkdir makes it for one run only and refuses whatever has the name, so there is
# no lock and no file to read. What npm and Homebrew print is not passed on: it can hold a path of the home folder.
# There is no time limit here; the Bash tool has one (the decision of 2026-12-17 on #742).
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
LEFT_ALONE="skipped: npm did not install it into its global folder, and it is not the command of Spectra.app"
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

works() { # does the command print the text of the skills the wrapper follows? The preflight asks the same (#648)
  local skill
  for skill in propose apply verify; do
    "$CMD" instructions --skill "$skill" 2>/dev/null </dev/null | grep -q '[^[:space:]]' || return 1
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
  for old in "$dir"/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]; do [ "$old" = "$day" ] || rmdir "$old" 2>/dev/null; done
}

# ── the desktop app ─────────────────────────────────────────────────────────
app_version() {
  python3 -I -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["CFBundleShortVersionString"])' "$APP/Contents/Info.plist" 2>/dev/null
}
from_homebrew() { # is the bundle in use the one Homebrew keeps a link to?
  local link
  type -P brew >/dev/null || return 1
  for link in "$(brew --caskroom 2>/dev/null </dev/null)"/spectra-app/*/Spectra.app; do [ "$(real "$link")" != "$APP" ] || return 0; done
  return 1
}
update_app() {
  local upgrade="brew upgrade --cask spectra-app" cask got
  APP="${REAL%/Contents/MacOS/*}"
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
  # The version that was just compared, so no second refresh; and no clean-up of other packages
  HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 brew upgrade --cask spectra-app >/dev/null 2>&1 </dev/null
  got=$(app_version)
  [ "$got" != "$OLD" ] || say "failed: Homebrew did not install $cask; $OLD stays. To see why: $upgrade"
  released "$got" && works || say "failed: Spectra does not run after the update to $cask. Run: brew reinstall --cask spectra-app"
  say "updated from $OLD to $got with Homebrew"
}

# ── npm ─────────────────────────────────────────────────────────────────────
name_hidden_app() { # the desktop app is installed, and the npm command is the one in use: say how to change that
  local dir app fix
  case "$PLATFORM" in darwin*) ;; *) return ;; esac
  for dir in "$APPDIR" "$HOME/Applications"; do
    [ -d "$dir/Spectra.app" ] || continue
    app=$(shown "$dir/Spectra.app/Contents/MacOS/spectra")
    # With only `spxa` on PATH any directory will do; a `spectra` of the user's own has the name already
    fix="ln -s $app <a directory on PATH>/spectra"; [ "${CMD##*/}" != spectra ] || fix="ln -sfn $app $(shown "$CMD")"
    printf '→ spectra desktop app: installed in %s, but IDD uses the command of the npm package. To use the app: %s\n' "$(shown "$dir")" "$fix"
    return
  done
}
npm_version() { jq -r '.version | strings' "$PREFIX/lib/node_modules/$PKG/package.json" 2>/dev/null; }
as_before() { [ "$(npm_version)" = "$OLD" ] && { [ -z "$1" ] || works; }; }
update_npm() {
  local global ran="" why back
  name_hidden_app
  PREFIX="${REAL%%/lib/node_modules/"$PKG"/*}"
  # -g with every npm command: without it npm reads the .npmrc of the folder it runs in, which is the repository
  global=$(npm prefix -g 2>/dev/null </dev/null) && [ -n "$global" ] && [ "$(real "$global")" = "$PREFIX" ] || say "$LEFT_ALONE"
  OLD=$(npm_version); released "$OLD" || say "$UNREAD"
  claim_day
  NEW=$(npm view -g "$PKG" dist-tags.latest --json --fetch-timeout=20000 --fetch-retries=0 2>/dev/null </dev/null | jq -r 'strings' 2>/dev/null)
  released "$NEW" || say "failed: npm did not name a released version; $OLD stays"
  newer "$NEW" "$OLD" || say "$OLD is up to date"
  same_major "$NEW" "$OLD" || stays "it is another major version. To take it: npm install -g $PKG@$NEW"

  ! works || ran=yes   # the contract also sends a command here that does not print the skills
  npm install -g "$PKG@$NEW" >/dev/null 2>&1 </dev/null
  if [ "$(npm_version)" = "$NEW" ]; then
    ! works || say "updated from $OLD to $NEW. To go back: npm install -g $PKG@$OLD, and set IDD_SKIP_SPECTRA_UPDATE=1 to stay there"
    why="$NEW was installed and does not run"
  else
    why="$NEW could not be installed"; back="stays. To see why: npm install -g $PKG@$NEW"
  fi
  if ! as_before "$ran"; then npm install -g "$PKG@$OLD" >/dev/null 2>&1 </dev/null; back="is back"; fi
  as_before "$ran" || say "failed: $why, and $OLD could not be put back. Run: npm install -g $PKG@$OLD"
  say "failed: $why; $OLD $back"
}

[ "${IDD_SKIP_SPECTRA_UPDATE:-}" != 1 ] || say "off (IDD_SKIP_SPECTRA_UPDATE=1)"
# #748: only the absolute entries of PATH: an empty or relative one is the repository, and a file in it would run
P_LEFT="$PATH:"; P_ABS=""; while [ -n "$P_LEFT" ]; do case "$P_LEFT" in /*) P_ABS="${P_ABS:+$P_ABS:}${P_LEFT%%:*}" ;; esac; P_LEFT="${P_LEFT#*:}"; done
[ -n "$P_ABS" ] || say "skipped: PATH holds no absolute directory"
export PATH="$P_ABS"
[ -n "$PLATFORM" ] || PLATFORM=$(uname -s | tr '[:upper:]' '[:lower:]')
CMD=$(type -P spectra || type -P spxa) || say 'skipped: there is no `spectra` or `spxa` on PATH'
REAL=$(real "$CMD")
case "$REAL" in
  */Spectra.app/Contents/MacOS/*) update_app ;;
  */lib/node_modules/"$PKG"/*) update_npm ;;
  *) say "$LEFT_ALONE" ;;
esac
