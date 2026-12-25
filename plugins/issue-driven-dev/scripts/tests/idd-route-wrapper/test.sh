#!/usr/bin/env bash
# Test: plugins/idd-route/bin/idd-route-wrapper.sh installs only the version the plugin names, and only a file that is
# the recorded one (#463). It took releases/latest when the named release was missing and recorded the named version
# anyway, saved an HTTP error page as the binary (`curl` without -f), and compared nothing.
#
# With a recorded SHA-256 the installed file is compared too, not only a new download, and a run that is interrupted
# leaves no temporary file (found by the review of #463).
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
if [ "${SLOW:-}" = yes ]; then printf 'part' > "$out"; exec sleep 60; fi # a download that does not end by itself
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

echo "idd-route-wrapper: the installed file is compared too"
swapped() { mkdir -p "$H/bin"; bin_of swapped > "$H/bin/idd-route"; chmod +x "$H/bin/idd-route"; echo "$1" > "$H/bin/.idd-route.version"; }
home; swapped 0.3.0; manifest 0.3.0 "$SUM"; run
assert_eq "another file under the named version: downloaded again and replaced" "0|idd-route 0.3.0: stats .|0.3.0" "$RC|$OUT|$(ver)"
assert_grep "… with the reason" "the installed file was not confirmed as the recorded one" "$ERR"
home; swapped 0.4.0; manifest 0.4.0 "$SUM"; run
assert_eq "… and when the download fails it is not run" "1|" "$RC|$OUT"; assert_grep "… with the reason" "was not confirmed as the recorded one (SHA-256), so it is not run" "$ERR"
home; old; manifest 0.4.0 "$SUM"; run
assert_eq "an older version is not the recorded file either" "1||0.2.0" "$RC|$OUT|$(ver)"
home; swapped 0.3.0; cp "$W/www/0.3.0" "$H/bin/idd-route"; echo 0.2.0 > "$H/bin/.idd-route.version"; manifest 0.4.0 "$SUM"; run
assert_eq "the recorded file goes on when the download fails, whatever version was noted" "0|idd-route 0.3.0: stats ." "$RC|$OUT"
home; swapped 0.3.0; manifest 0.3.0; run
assert_eq "without a recorded value the installed file is run as before, and nothing is asked" "0|idd-route swapped: stats .|" "$RC|$OUT|$(cat "$CURL_LOG")"

echo "idd-route-wrapper: interrupted while it downloads"
# python starts it, because a background job of this shell would ignore INT; so does everything run-all-tests.sh starts
# (#466), and bash cannot trap a signal that was ignored when it started: python sets INT back to its default first
interrupted() { # signal name → "<exit> <files left in ~/bin>" (exit is negative when the signal itself ended the wrapper)
  env HOME="$H" PATH="$W/bin:$PATH" SLOW=yes python3 -I - "$1" "$W/plugin/bin/idd-route-wrapper.sh" "$H/bin" <<'P'
import os, signal, subprocess, sys, time
name, wrapper, where = sys.argv[1:]
signal.signal(signal.SIGINT, signal.SIG_DFL)
def parts():
    return [f for f in (os.listdir(where) if os.path.isdir(where) else []) if ".tmp." in f and os.path.getsize(os.path.join(where, f))]
p = subprocess.Popen(["bash", wrapper, "stats"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
end = time.time() + 20
while not parts() and time.time() < end:
    time.sleep(0.05)
started = bool(parts())
p.send_signal(getattr(signal, name))
try:
    rc = p.wait(timeout=20)
except subprocess.TimeoutExpired:
    rc = "still running"
try:
    os.killpg(p.pid, signal.SIGKILL)
    alive = " and the download goes on"
except ProcessLookupError:
    alive = ""
print("%s %s%s" % (rc if started else "never started", " ".join(sorted(os.listdir(where))), alive))
P
}
for s in TERM:143 INT:130; do
  home; old; manifest 0.3.0 "$SUM"
  assert_eq "${s%:*}: ends at once with ${s#*:}, and leaves neither a temporary file nor the download" "${s#*:} .idd-route.version idd-route" "$(interrupted "SIG${s%:*}")"
done
# Each command of the function that downloads starts half a second late here, so the signal comes when curl runs and the
# wrapper has not noted its process number yet.
echo 'set -T; trap '"'"'[ "${FUNCNAME[0]:-}" != fetch ] || sleep 0.5'"'"' DEBUG' > "$W/late.sh"
for s in TERM:143 INT:130; do
  home; old; manifest 0.3.0 "$SUM"
  assert_eq "${s%:*} just after the download was started: the same" "${s#*:} .idd-route.version idd-route" "$(BASH_ENV="$W/late.sh" interrupted "SIG${s%:*}")"
done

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
refute_grep "CLAUDE.md repeats no pinned version: plugin.json has it" 'pinned version: **v' "$(cat "$ROUTE/CLAUDE.md")"
assert_grep "CLAUDE.md says how to record it" 'binaries.idd-route.sha256' "$(cat "$ROUTE/CLAUDE.md")"

print_summary "idd-route-wrapper"
