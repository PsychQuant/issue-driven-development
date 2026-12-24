#!/usr/bin/env bash
# Test: plugins/idd-route/bin/idd-route-wrapper.sh installs only the version the plugin names, and only a file that is
# the recorded one (#463). It took releases/latest when the named release was missing and recorded the named version
# anyway, saved an HTTP error page as the binary (`curl` without -f), and compared nothing.
#
# A stand-in curl serves the "releases" from a directory; HOME is a new one for every case.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
ROUTE="$(cd "$HERE/../../../../idd-route" && pwd)" || exit 1
W="$(mktemp -d)" || exit 1
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin" "$W/plugin/bin" "$W/plugin/.claude-plugin" "$W/www"
cp "$ROUTE/bin/idd-route-wrapper.sh" "$W/plugin/bin/"
# curl: serves $WWW/<version>; a version that is not there is a 404, whose page is written only without -f. It refuses
# an address that is no asset of a named version, and says so in the log.
cat > "$W/bin/curl" <<'C'
#!/usr/bin/env bash
out="" url="" fail=no
while [ $# -gt 0 ]; do case "$1" in
  -o) out="$2"; shift ;; --proto|--proto-redir|--max-time) shift ;;
  --*) ;; -*) case "$1" in *f*) fail=yes ;; esac ;; *) url="$1" ;; esac; shift; done
echo "$url" >> "$CURL_LOG"
case "$url" in https://github.com/PsychQuant/idd-route-swift/releases/download/v*/idd-route) v="${url%/idd-route}"; v="${v##*/v}" ;;
  *) v=none ;; esac
if [ -f "$WWW/$v" ]; then cat "$WWW/$v" > "$out"; exit 0; fi
[ "$fail" = yes ] && exit 22
printf '<html>Not Found</html>\n' > "${out:-/dev/stdout}"
C
# gh: an API that knows a latest release; the wrapper has no reason to ask it
printf '#!/bin/sh\necho "gh $*" >> "$CURL_LOG"\necho https://github.com/PsychQuant/idd-route-swift/releases/download/v9.9.9/idd-route\n' > "$W/bin/gh"
chmod +x "$W/bin/curl" "$W/bin/gh"
export WWW="$W/www" CURL_LOG="$W/curl.log"
bin_of() { printf '#!/bin/sh\necho "idd-route %s: $*"\n' "$1"; }
bin_of 0.3.0 > "$W/www/0.3.0"; bin_of 9.9.9 > "$W/www/9.9.9"; : > "$W/www/0.3.1"
SUM="$(python3 -I -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$W/www/0.3.0")"
manifest() { # version|"" [sha256] — "" leaves the whole file without a version
  if [ -z "$1" ]; then printf '{\n  "name": "idd-route"\n}\n'
  else printf '{\n  "name": "idd-route",\n  "version": "0.2.1",\n  "binaries": {\n    "idd-route": {\n      "version": "%s",\n%s      "source": "x"\n    },\n    "other": {\n      "sha256": "of another"\n    }\n  }\n}\n' \
    "$1" "${2:+      \"sha256\": \"$2\",
}"; fi > "$W/plugin/.claude-plugin/plugin.json"
}
home() { H="$W/home"; rm -rf "$H"; mkdir -p "$H"; : > "$CURL_LOG"; } # a new home, nothing installed
old() { mkdir -p "$H/bin"; bin_of 0.2.0 > "$H/bin/idd-route"; chmod +x "$H/bin/idd-route"; echo 0.2.0 > "$H/bin/.idd-route.version"; }
run() { OUT=$(env HOME="$H" PATH="${TOOLS:-$W/bin:$PATH}" bash "$W/plugin/bin/idd-route-wrapper.sh" stats . 2>"$W/err"); RC=$?; ERR="$(cat "$W/err")"; }
ver() { cat "$H/bin/.idd-route.version" 2>/dev/null; }
left() { ls -A "$H/bin" 2>/dev/null | tr '\n' ' '; }

echo "idd-route-wrapper: the named version"
# spectra-scenario: idd-route-binary / the named version is not installed yet / what a download leads to
home; manifest 0.3.0 "$SUM"; run
assert_eq "the recorded file: installed and run" "0|idd-route 0.3.0: stats .|0.3.0" "$RC|$OUT|$(ver)"
assert_eq "… from the address of that version, asked once" "https://github.com/PsychQuant/idd-route-swift/releases/download/v0.3.0/idd-route" "$(cat "$CURL_LOG")"
refute_grep "… and nothing is said about an unchecked download" "not checked" "$ERR"
: > "$CURL_LOG"; run; assert_eq "the next run downloads nothing" "0|" "$RC|$(cat "$CURL_LOG")"
home; old; manifest 0.3.0 "$SUM"; run; assert_eq "an older one is replaced" "0|idd-route 0.3.0: stats .|0.3.0" "$RC|$OUT|$(ver)"

echo "idd-route-wrapper: a file that is not the recorded one"
WRONG="$(printf '%064d' 0)"
home; manifest 0.3.0 "$WRONG"; run
assert_eq "nothing installed, nothing run, no version recorded" "1|||" "$RC|$OUT|$(ver)|$(left)"
assert_grep "… and it says why" "is not the recorded one" "$ERR"
home; old; manifest 0.3.0 "$WRONG"; run
assert_eq "an older one stays as it is, and is not run in its place" "1||0.2.0|.idd-route.version idd-route " "$RC|$OUT|$(ver)|$(left)"
home; manifest 0.3.0 "$SUM"; mkdir "$W/few"; for t in bash cat mkdir mktemp awk grep head cut tr rm chmod mv dirname ls; do ln -s "$(PATH=/usr/bin:/bin; command -v "$t")" "$W/few/$t"; done
ln -s "$W/bin/curl" "$W/few/curl"; TOOLS="$W/few" run
assert_eq "no program for the SHA-256: the same" "1||" "$RC|$OUT|$(left)"; assert_grep "… with the reason" "could not be taken" "$ERR"

echo "idd-route-wrapper: no recorded SHA-256"
home; manifest 0.3.0; run
assert_eq "installed and run, as before" "0|idd-route 0.3.0: stats .|0.3.0" "$RC|$OUT|$(ver)"
assert_grep "… with one line that it was not checked" "records no SHA-256 for v0.3.0, so the download was not checked" "$ERR"

echo "idd-route-wrapper: a version that cannot be had"
home; manifest 0.4.0; run
assert_eq "the release is missing: nothing installed, no version recorded" "1|||" "$RC|$OUT|$(ver)|$(left)"
refute_grep "… and the latest release is not asked for" "latest" "$(cat "$CURL_LOG")"; refute_grep "… nor taken" "9.9.9" "$(cat "$CURL_LOG")"
home; old; manifest 0.4.0; run
assert_eq "an older one goes on, with its own version" "0|idd-route 0.2.0: stats .|0.2.0" "$RC|$OUT|$(ver)"; assert_grep "… and a warning" "WARNING" "$ERR"
home; manifest 0.3.1; run; assert_eq "an empty file is no binary" "1||" "$RC|$OUT|$(left)"
home; manifest ""; run
assert_eq "plugin.json names no version: nothing is downloaded" "1||" "$RC|$OUT|$(cat "$CURL_LOG")"; assert_grep "… and it says so" "no version of the binary can be read" "$ERR"
home; manifest '0.3.0/../../x'; run; assert_eq "a value that is no version is not put into an address" "1|" "$RC|$(cat "$CURL_LOG")"

echo "idd-route-wrapper: the plugin's own record"
PIN="$(jq -r '.binaries["idd-route"] | if has("sha256") then .sha256 else "none" end' "$ROUTE/.claude-plugin/plugin.json")"
assert_true "binaries.idd-route.sha256 is absent or 64 hexadecimal digits" "printf '%s' '$PIN' | grep -qE '^(none|[0-9a-f]{64})$'"
assert_grep "CLAUDE.md says how to record it" 'binaries.idd-route.sha256' "$(cat "$ROUTE/CLAUDE.md")"

print_summary "idd-route-wrapper"
