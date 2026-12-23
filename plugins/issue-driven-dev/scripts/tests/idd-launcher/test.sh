#!/usr/bin/env bash
# Test: scripts/idd runs exactly the executable the plugin names, or stops with 69 (#896).
#
# The launcher runs in a copy of the plugin's layout with a PATH that holds only what a row allows: fakes of curl,
# swift, xcode-select and uname, and links to the few tools it uses. Nothing here reaches a network or a real Swift.
# Each fake writes a line to a log, so that a row can also say what was not started.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail). The launcher runs with the bash that runs this file.

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../.." && pwd)"
. "$SCRIPTS/lib/assert-helpers.sh"
. "$SCRIPTS/lib/idd-binary.sh"

T=$(mktemp -d "${TMPDIR:-/tmp}/idd-launcher-XXXXXX") || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$T"' EXIT

sum() { if type -P sha256sum >/dev/null; then sha256sum < "$1"; else shasum -a 256 < "$1"; fi | cut -d' ' -f1; }

# ── fakes ──
FAKES="$T/fakes"; mkdir -p "$FAKES"
executable() { # <file> <version> — an `idd` that tells what reached it
  mkdir -p "$(dirname "$1")"
  cat > "$1" <<EOF
#!$BASH
if [ "\${1:-}" = version ]; then echo "$2"; exit 0; fi
printf 'version %s\n' "$2"
for a in "\$@"; do printf 'arg [%s]\n' "\$a"; done
printf 'stdin [%s]\n' "\$(cat)"
printf 'from %s\n' "\$PWD"
echo 'a warning' >&2
exit 7
EOF
  chmod 755 "$1"
}
executable "$T/released" 0.1.0
printf 'an error page\n' > "$T/other-bytes"

cat > "$FAKES/curl" <<'EOF'
#!/usr/bin/env bash
out=""; url=""; prev=""
for a in "$@"; do [ "$prev" = -o ] && out="$a"; prev="$a"; url="$a"; done
echo "curl $url" >> "$LOG"
[ -n "$(cat)" ] && echo "curl was given stdin" >> "$LOG"
case "$FAKE_CURL" in
  released) cat "$FAKE_FILES/released" > "$out"; printf 200 ;;
  other-bytes) cat "$FAKE_FILES/other-bytes" > "$out"; printf 200 ;;
  404) echo 'Not Found' > "$out"; printf 404 ;;
  no-connection) echo 'curl: (7) no connection' >&2; printf 000; exit 7 ;;
  no-address) printf 000; exit 6 ;;
  after-redirect) printf 302; exit 6 ;;
  cut-off) head -c 20 "$FAKE_FILES/released" > "$out"; printf 200; exit 28 ;;
  refused-by-proxy) printf 000; exit 56 ;;
  slow) echo "started by $PPID" >> "$LOG"; (sleep 2; mkdir -p "${out%/*}"; echo late > "$out"); echo ended >> "$LOG" ;;
  together)  # answers only when a second download has begun as well
    : > "$FAKE_FILES/begun.$$"
    n=0
    while set -- "$FAKE_FILES"/begun.*; [ "$#" -lt 2 ]; do
      n=$((n + 1)); [ "$n" -lt 600 ] || { echo "the other download never began" >> "$LOG"; break; }; sleep 0.05
    done
    cat "$FAKE_FILES/released" > "$out"; printf 200 ;;
esac
EOF
cat > "$FAKES/swift" <<'EOF'
#!/usr/bin/env bash
echo "swift $1 in ${PWD##*/}" >> "$LOG"
[ -n "$(cat)" ] && echo "swift was given stdin" >> "$LOG"
if [ "$1" = --version ]; then echo "Apple Swift version $FAKE_SWIFT (a build)"; exit 0; fi
scratch=""; prev=""; show=no
for a in "$@"; do [ "$prev" = --scratch-path ] && scratch="$a"; [ "$a" = --show-bin-path ] && show=yes; prev="$a"; done
[ "$show" = yes ] && { echo "$scratch/out"; exit 0; }
echo "options $*" >> "$LOG"
echo "Building"; echo "a note of the build" >&2
[ "$FAKE_BUILD" = slow ] && {
  echo "started by $PPID" >> "$LOG"; (sleep 2; mkdir -p "$scratch/out"; echo late > "$scratch/out/idd"); echo ended >> "$LOG"
}
[ "$FAKE_BUILD" = fails ] && { echo "main.swift:1: error: it does not compile"; exit 1; }
mkdir -p "$scratch/out"
sed "s/0\.1\.0/$FAKE_BUILD/" "$FAKE_FILES/released" > "$scratch/out/idd"; chmod 755 "$scratch/out/idd"
EOF
cat > "$FAKES/xcode-select" <<'EOF'
#!/usr/bin/env bash
echo "xcode-select $*" >> "$LOG"
[ "$FAKE_XCODE" = yes ]
EOF
cat > "$FAKES/uname" <<'EOF'
#!/usr/bin/env bash
echo "$FAKE_UNAME"
EOF
cat > "$FAKES/idd" <<'EOF'
#!/usr/bin/env bash
echo "the idd on PATH ran" | tee -a "$LOG"
EOF
chmod 755 "$FAKES"/*

# tools <name>... — a PATH with the basic tools and these: fakes, or `hash`, the program that takes a SHA-256
tools() {
  BIN="$T/bin"; rm -rf "$BIN"; mkdir "$BIN"
  ln -s "$BASH" "$BIN/bash"
  local t
  for t in env dirname mkdir mktemp mv rm chmod cat grep head sed sleep tee find sort tr xargs ps; do ln -s "$(type -P "$t")" "$BIN/$t"; done
  ln -s "$FAKES/uname" "$BIN/uname"; ln -s "$FAKES/idd" "$BIN/idd"
  for t in "$@"; do
    if [ "$t" = hash ]; then
      t=$(type -P sha256sum) || t=$(type -P shasum); ln -s "$t" "$BIN/${t##*/}"
    else ln -s "$FAKES/$t" "$BIN/$t"; fi
  done
}

plugin() { # <folder> <record line>... — a plugin with this record
  mkdir -p "$1/scripts/lib" "$1/swift"
  cp "$SCRIPTS/idd" "$1/scripts/idd"; cp "$SCRIPTS/lib/idd-binary.sh" "$1/scripts/lib/"
  echo "the package" > "$1/swift/Package.swift"
  local d="$1"; shift
  printf '%s\n' "$@" > "$d/swift/release.txt"
}

SUM=$(sum "$T/released"); OTHER=$(sum "$T/other-bytes")
plugin "$T/first"; SOURCE=$(idd_source_of "$T/first/swift")
RELEASED="./idd/bin/0.1.0/linux-x86_64/idd" MADE="./idd/bin/0.1.0/linux-x86_64-$SOURCE/idd"
RECORD=("version 0.1.0" "source $SOURCE" "macos-universal $SUM" "linux-x86_64 $SUM" "linux-arm64 $SUM")

# reset — a new plugin, an empty cache, every tool there, everything working
reset() {
  rm -rf "$T/plugin" "$T/cache" "$T/home" "$T"/begun.*; mkdir "$T/home"
  plugin "$T/plugin" "${RECORD[@]}"
  tools curl swift xcode-select hash
  LOG="$T/log"; : > "$LOG"
  MACHINE="Linux x86_64" CURL=released SWIFT=6.1 BUILD=0.1.0 XCODE=yes
  EXTRA=()
}
start() { # <plugin> <argument>... — the launcher, with nothing in its environment but this
  local d="$1"; shift
  (cd "$T/home" && env -i PATH="$BIN" HOME="$T/home" XDG_CACHE_HOME="$T/cache" LOG="$LOG" FAKE_FILES="$T" \
    FAKE_UNAME="$MACHINE" FAKE_CURL="$CURL" FAKE_SWIFT="$SWIFT" FAKE_BUILD="$BUILD" FAKE_XCODE="$XCODE" \
    ${EXTRA[@]+"${EXTRA[@]}"} "$BASH" "$d/scripts/idd" "$@")
}
run() { # <argument>... — sets RC, OUT, ERR
  printf 'the input' | start "$T/plugin" "$@" >"$T/out" 2>"$T/err"; RC=$?
  OUT=$(cat "$T/out"); ERR=$(cat "$T/err"); LOGGED=$(cat "$LOG")
}
cached() { (cd "$T/cache" 2>/dev/null && find . ! -type d | sort) || true; }
runs() { # <name> <version> — what reached the executable, and that it came back unchanged
  assert_eq "$1: stdout is that of version $2, with the arguments and the input" \
    "version $2|arg [one]|arg []|arg [two words]|arg [*]|stdin [the input]|from $(cd "$T/home" && pwd -P)|" \
    "$(sed "s|^from .*|from $(cd "$T/home" && pwd -P)|" "$T/out" | tr '\n' '|')"
  assert_exit "$1: the exit code is that of the executable" 7 "$RC"
}
ARGS=(one "" "two words" "*")
stops() { # <name> [<lines>] — 69, nothing on stdout, one line on stderr, nothing left in the cache. A build that began
  # has said so in a line before.
  assert_exit "$1: exit 69" 69 "$RC"
  assert_eq "$1: stdout is empty" "" "$OUT"
  assert_eq "$1: the number of lines on stderr" "${2:-1}" "$(grep -c '' "$T/err")"
  assert_eq "$1: the cache holds no file" "" "$(cached)"
}

echo "── where the executable is found"
# spec-example: swift-executable / the version of the record
reset; run version
assert_exit "idd version: exit 0" 0 "$RC"
printf '0.1.0\n' > "$T/want"
assert_true "idd version: stdout is the version and a line feed" 'cmp -s "$T/want" "$T/out"'
assert_eq "idd version: stderr is empty" "" "$ERR"

# spec-example: swift-executable / where the launcher finds the executable
reset; executable "$T/mine/my idd" 9.9.9; EXTRA=(IDD_BIN="$T/mine/my idd"); rm "$T/plugin/swift/release.txt"
run "${ARGS[@]}"; runs "IDD_BIN" 9.9.9
assert_eq "IDD_BIN: stderr is unchanged" "a warning" "$ERR"
assert_eq "IDD_BIN: nothing else was started" "" "$LOGGED"
: > "$T/mine/plain"
for bin in "mine/my idd" "$T/mine/plain" "$T/mine" "$T/mine/none" ""; do
  reset; EXTRA=(IDD_BIN="$bin"); run version
  stops "IDD_BIN=[$bin]"
  assert_grep "IDD_BIN=[$bin]: the message names it" "[$bin]" "$ERR"
  assert_eq "IDD_BIN=[$bin]: no network" "" "$LOGGED"
done

reset; executable "$T/cache/idd/bin/0.1.0/linux-x86_64/idd" 0.1.0
run "${ARGS[@]}"; runs "in the cache" 0.1.0
assert_eq "in the cache: stderr is unchanged" "a warning" "$ERR"
assert_eq "in the cache: no network" "" "$LOGGED"

reset; executable "$T/cache/idd/bin/0.0.9/linux-x86_64/idd" 0.0.9
run "${ARGS[@]}"; runs "another version in the cache" 0.1.0
assert_eq "another version in the cache: the address of the named one" \
  "curl https://github.com/PsychQuant/issue-driven-development/releases/download/idd-bin-v0.1.0/idd-linux-x86_64" "$LOGGED"
assert_eq "another version in the cache: both are there" \
  "./idd/bin/0.0.9/linux-x86_64/idd|./idd/bin/0.1.0/linux-x86_64/idd|" "$(cached | tr '\n' '|')"
: > "$LOG"; run version
assert_eq "the second start needs no network" "" "$LOGGED"

for row in "Darwin arm64=macos-universal" "Darwin x86_64=macos-universal" "Linux x86_64=linux-x86_64" \
  "Linux aarch64=linux-arm64" "Linux arm64=linux-arm64"; do
  reset; MACHINE="${row%%=*}"; run version
  assert_grep "$MACHINE downloads ${row#*=}" "/idd-${row#*=}" "$LOGGED"
done

reset; plugin "$T/plugin" "${RECORD[@]:0:2}"
run "${ARGS[@]}"; runs "no line for the platform, Swift 6.1" 0.1.0
refute_grep "no line for the platform: no network" "curl" "$LOGGED"
assert_grep "no line for the platform: stderr says that it builds" "Building version 0.1.0" "$ERR"
refute_grep "the output of the build is not shown" "a note of the build" "$ERR"
assert_grep "the build runs in the folder of the package" "swift build in swift" "$LOGGED"
assert_grep "on Linux the executable does not need the Swift of the user" "--static-swift-stdlib" "$LOGGED"
refute_grep "the build is not given the input" "was given stdin" "$LOGGED"
assert_eq "only the executable stays, in a folder with the source" "$MADE" "$(cached)"
assert_eq "nothing is written into the plugin" "Package.swift|release.txt|" "$(ls -A "$T/plugin/swift" | tr '\n' '|')"
: > "$LOG"; run "${ARGS[@]}"; runs "built before" 0.1.0
assert_eq "built before: nothing was started" "" "$LOGGED"
assert_eq "built before: stderr is unchanged" "a warning" "$ERR"

echo "── a build and the released file"
# spec-example: swift-executable / the sources and the record
newer() { echo "newer" >> "$T/plugin/swift/Package.swift"; }
executable "$T/old build" 0.1.0-old
reset; mkdir -p "$T/cache/idd/bin/0.1.0/linux-x86_64-$SOURCE"; cp "$T/old build" "$T/cache/$MADE"
run "${ARGS[@]}"; runs "a build in the cache and a released file: the released one" 0.1.0
assert_grep "a build in the cache and a released file: it is downloaded" "curl" "$LOGGED"
reset; mkdir -p "$T/cache/idd/bin/0.1.0/linux-x86_64-$SOURCE"; cp "$T/old build" "$T/cache/$MADE"; CURL=no-connection
run "${ARGS[@]}"; runs "a build in the cache and no connection: the build" 0.1.0-old
refute_grep "a build in the cache and no connection: nothing is built" "swift" "$LOGGED"
assert_eq "a build in the cache and no connection: the cache holds nothing else" "$MADE" "$(cached)"
reset; mkdir -p "$T/cache/idd/bin/0.1.0/linux-x86_64-$OTHER"; cp "$T/old build" "$T/cache/idd/bin/0.1.0/linux-x86_64-$OTHER/idd"
CURL=no-connection; run "${ARGS[@]}"; runs "a build from other sources in the cache: it is not used" 0.1.0

reset; newer; run version
assert_eq "newer sources and a released file: the released one" "0 0.1.0" "$RC $OUT"
not_built() { # <name>
  stops "$1"
  assert_grep "$1: the message says why" "the Swift sources of this plugin are newer than its executable 0.1.0" "$ERR"
  assert_grep "$1: and that an update corrects it" "A later update of the plugin" "$ERR"
  refute_grep "$1: it does not send the user to install again" "nstall the plugin" "$ERR"
  refute_grep "$1: swift is not started" "swift" "$LOGGED"
}
reset; newer; CURL=no-connection; run version; not_built "newer sources and no connection"
assert_grep "newer sources and no connection: the message names the network first" ". Connect to the network and run this again. A later" "$ERR"
reset; newer; tools swift hash; run version; not_built "newer sources and no curl"
assert_grep "newer sources and no curl: the message names curl first" ". Install curl and run this again. A later" "$ERR"
reset; newer; MACHINE="FreeBSD amd64"; run version; not_built "newer sources on a platform without a released file"
refute_grep "newer sources on a platform without a released file: a network would not help" "network" "$ERR"
reset; plugin "$T/plugin" "${RECORD[@]:0:2}"; newer; run version; not_built "newer sources before the first release"
reset; mkdir "$T/plugin/swift/.build"; echo x > "$T/plugin/swift/.build/x"; echo x > "$T/plugin/swift/.DS_Store"
CURL=no-connection; run version
assert_eq "what a build or macOS leaves in the package is no source" "0 0.1.0" "$RC $OUT"

reset; EXTRA=(XDG_CACHE_HOME=relative); run version
assert_exit "a relative XDG_CACHE_HOME is ignored" 0 "$RC"
assert_true "and ~/.cache is used" '[ -x "$T/home/.cache/idd/bin/0.1.0/linux-x86_64/idd" ]'
reset; EXTRA=(XDG_CACHE_HOME= HOME=); run version; stops "no folder for a cache"

reset; plugin "$T/elsewhere" "version 9.9.9" "source $SOURCE" "linux-x86_64 $SUM"; executable "$T/cache/idd/bin/9.9.9/linux-x86_64/idd" 9.9.9
OUT=$(cd "$T/plugin" && env -i CDPATH="$T/elsewhere" PATH="$BIN" XDG_CACHE_HOME="$T/cache" LOG="$LOG" FAKE_FILES="$T" \
  FAKE_UNAME="$MACHINE" FAKE_CURL="$CURL" "$BASH" scripts/idd version </dev/null 2>/dev/null)
assert_eq "a CDPATH does not lead to another plugin" 0.1.0 "$OUT"

echo "── two plugins, two sessions"
reset; executable "$T/cache/idd/bin/0.0.9/linux-x86_64/idd" 0.0.9
plugin "$T/older" "version 0.0.9" "source $SOURCE" "linux-x86_64 $SUM"
run version; assert_eq "the newer plugin runs its version" 0.1.0 "$OUT"
assert_eq "the older plugin runs its own" 0.0.9 "$(start "$T/older" version </dev/null)"
run version; assert_eq "and the newer one still its own" 0.1.0 "$OUT"

reset; CURL=together
start "$T/plugin" version >"$T/out1" 2>"$T/err1" </dev/null & one=$!
start "$T/plugin" version >"$T/out2" 2>"$T/err2" </dev/null & two=$!
wait "$one"; rc1=$?; wait "$two"; rc2=$?
assert_eq "two sessions at the same time: both run" "0 0.1.0 0 0.1.0" "$rc1 $(cat "$T/out1") $rc2 $(cat "$T/out2")"
assert_eq "both did download" 2 "$(grep -c '^curl ' "$LOG")"
refute_grep "and at the same time" "never began" "$(cat "$LOG")"
assert_eq "the cache holds one file" "./idd/bin/0.1.0/linux-x86_64/idd" "$(cached)"
assert_true "and it is whole" 'cmp -s "$T/released" "$T/cache/idd/bin/0.1.0/linux-x86_64/idd"'

echo "── downloads that fail"
# spec-example: swift-executable / downloads that fail
reset; CURL=other-bytes; run version
stops "other bytes"
assert_grep "other bytes: the message has the SHA-256 that arrived" "$OTHER" "$ERR"
assert_grep "other bytes: and the recorded one" "$SUM" "$ERR"
refute_grep "other bytes: no build" "swift" "$LOGGED"
for how in 404 cut-off refused-by-proxy; do
  reset; CURL="$how"; run version
  stops "$how"
  assert_grep "$how: the message has the address" "https://github.com/" "$ERR"
  refute_grep "$how: no build" "swift" "$LOGGED"
done
reset; CURL=404; run version; assert_grep "404: the message says so" "HTTP 404" "$ERR"
for how in no-connection no-address after-redirect; do
  reset; CURL="$how"; run "${ARGS[@]}"
  runs "$how, with Swift" 0.1.0
  assert_grep "$how, with Swift: stderr says so" "could not be reached" "$ERR"
  assert_eq "$how, with Swift: only the executable stays" "$MADE" "$(cached)"
  reset; CURL="$how"; tools curl hash; run version
  stops "$how, without Swift"
  assert_grep "$how, without Swift: the message says so" "could not be reached" "$ERR"
  assert_grep "$how, without Swift: the network is named first" ". Connect to the network and run this again. Swift 6.1 or later" "$ERR"
  assert_grep "$how, without Swift: and IDD_BIN last" "set IDD_BIN to the absolute path" "$ERR"
done
reset; tools swift hash; run version
assert_exit "no curl, with Swift: a build" 0 "$RC"
reset; tools hash; run version
stops "no curl, without Swift"
assert_grep "no curl, without Swift: curl is named first" ". Install curl and run this again. Swift 6.1 or later" "$ERR"
assert_grep "no curl, without Swift: and IDD_BIN last" "set IDD_BIN to the absolute path" "$ERR"
reset; tools curl swift; run version
stops "no program for a SHA-256"
assert_eq "no program for a SHA-256: nothing was fetched" "" "$LOGGED"

echo "── no executable"
# spec-example: swift-executable / a platform without an executable and without Swift
reset; MACHINE="FreeBSD amd64"; tools curl hash; run version
stops "FreeBSD"
assert_grep "FreeBSD: the message names the platform" "FreeBSD amd64" "$ERR"
assert_grep "FreeBSD: and the Swift that is needed" "Swift 6.1 or later" "$ERR"
refute_grep "FreeBSD: a network would not help" "network" "$ERR"
reset; MACHINE="FreeBSD amd64"; run version
assert_eq "FreeBSD with Swift: a build" 0.1.0 "$OUT"

reset; MACHINE="Darwin arm64" CURL=no-connection XCODE=no; run version
stops "a Mac without developer tools"
refute_grep "a Mac without developer tools: swift is not started" "swift" "$LOGGED"
assert_grep "a Mac without developer tools: the message says so" "developer tools" "$ERR"

for old in 5.10 6.0; do
  reset; CURL=no-connection SWIFT="$old"; run version
  stops "Swift $old"
  assert_grep "Swift $old: the message says so" "Swift $old is too old" "$ERR"
done
for new in 6.10 7.0; do reset; CURL=no-connection SWIFT="$new"; run version; assert_eq "Swift $new builds" 0.1.0 "$OUT"; done
reset; CURL=no-connection SWIFT=x; run version; stops "a Swift without a version"
reset; CURL=no-connection BUILD=fails; run version
stops "a build that fails" 2
assert_grep "a build that fails: the message has its error" "it does not compile" "$ERR"
reset; CURL=no-connection BUILD=0.2.0; run version
stops "a build of another version" 2
assert_grep "a build of another version: the message names both" "[0.2.0] instead of 0.1.0" "$ERR"
refute_grep "a build of another version: it does not send the user to install again" "nstall the plugin" "$ERR"

echo "── files the system cannot start"
# spec-example: swift-executable / files that cannot be started
: > "$T/empty"; printf '\177ELF\0\0\0' > "$T/damaged"; printf '#!/no/such/program\n' > "$T/lost"
chmod 755 "$T/empty" "$T/damaged" "$T/lost"
for file in empty damaged lost; do
  for where in IDD_BIN "the cache" "a build in the cache"; do
    reset; CURL=no-connection; bad="$T/cache/${RELEASED#./}"
    case "$where" in
      IDD_BIN) bad="$T/$file"; EXTRA=(IDD_BIN="$bad") ;;
      "a build in the cache") bad="$T/cache/${MADE#./}"; plugin "$T/plugin" "${RECORD[@]:0:2}" ;;
    esac
    [ "$bad" = "$T/$file" ] || { mkdir -p "${bad%/*}"; cp "$T/$file" "$bad"; }
    run version
    assert_exit "$file, $where: exit 69" 69 "$RC"
    assert_eq "$file, $where: stdout is empty" "" "$OUT"
    said=$(grep '^idd: ' "$T/err")
    assert_grep "$file, $where: the message names the file" "cannot start $bad" "$said"
    if [ "$where" = IDD_BIN ]; then assert_grep "$file, $where: and says what to do" "Correct IDD_BIN" "$said"
    else assert_grep "$file, $where: and says what to do" "Delete that file" "$said"; fi
  done
done

echo "── a signal"
stopped() { # <name> <signal> <exit code> — the launcher alone gets it, when curl or swift has begun
  local job by n=0
  start "$T/plugin" version >"$T/out" 2>"$T/err" </dev/null & job=$!
  until by=$(sed -n 's/^started by //p' "$LOG") && [ -n "$by" ]; do
    n=$((n + 1)); [ "$n" -lt 600 ] || break; sleep 0.05
  done
  kill -s "$2" "$by"; wait "$job" 2>/dev/null
  assert_exit "$1, $2: the exit code" "$3" $?
  assert_eq "$1, $2: nothing stays in the cache" "" "$(cd "$T/cache" && find . -name '.?*' ! -path .)"
  sleep 2.5
  assert_eq "$1, $2: and nothing comes later" "" "$(cd "$T/cache" && find . -name '.?*' ! -path . ; cached)"
  refute_grep "$1, $2: what was started was stopped" "ended" "$(cat "$LOG")"
}
for signal in "TERM 143" "HUP 129"; do
  # shellcheck disable=SC2086
  { reset; CURL=slow; stopped "a download" $signal; reset; CURL=no-connection BUILD=slow; stopped "a build" $signal; }
done

reset; mkdir -p "$T/cache/idd/bin/0.1.0/linux-x86_64/idd"; run version
stops "a folder where the executable belongs"
reset; : > "$T/cache"; run version
assert_exit "a cache that is no folder: exit 69" 69 "$RC"

echo "── the record"
bad() { # <name> <record line>...
  local name="$1"; shift
  reset; plugin "$T/plugin" "$@"; run version
  stops "$name"
  assert_eq "$name: nothing was started" "" "$LOGGED"
}
bad "an empty record" ""
bad "no version" "${RECORD[@]:1}"
bad "no source" "${RECORD[0]}" "${RECORD[@]:2}"
bad "two versions" "version 0.0.9" "${RECORD[@]}"
bad "a version that is a path" "version ../0.1.0" "${RECORD[@]:1}"
bad "a version of two numbers" "version 0.1" "${RECORD[@]:1}"
bad "a short SHA-256" "${RECORD[@]:0:2}" "linux-x86_64 abc"
bad "a SHA-256 in capitals" "${RECORD[@]:0:2}" "linux-x86_64 $(printf '%s' "$SUM" | tr 'a-f' 'A-F')"
bad "a platform twice" "${RECORD[@]}" "linux-x86_64 $SUM"
bad "a name that is not in the list" "${RECORD[@]}" "windows-x86_64 $SUM"
bad "two spaces" "version  0.1.0" "${RECORD[@]:1}"
bad "a carriage return" "version 0.1.0"$'\r' "${RECORD[@]:1}"
reset; rm "$T/plugin/swift/release.txt"; run version; stops "no record"

echo "── no temporary file of bash"
# bash 3.2 writes a here-document or a here-string to a file. Without a folder for it, each start had more on stderr.
assert_eq "no here-document in the launcher" "" "$(grep -n '<<' "$SCRIPTS/idd" "$SCRIPTS/lib/idd-binary.sh")"
idd_sums="linux-x86_64 one"$'\n'"linux-arm64 two"$'\n'
assert_eq "each platform has its own value" "one two" "$(idd_sum_of linux-x86_64) $(idd_sum_of linux-arm64)"
for name in x86_64 linux linux-x86_64-more one ""; do
  refute "[$name] has no value" idd_sum_of "$name"
done

echo "── the plugin's own record"
require "swift/release.txt can be read" idd_record_read "$SCRIPTS/../swift/release.txt"

print_summary "idd-launcher"
