#!/usr/bin/env bash
# real-build.sh (#896) — the launcher builds the package with the real Swift of this machine, and what it built runs.
# CI runs it in the jobs for Swift; test.sh does not, because it takes minutes.
#
# It works in a copy of the plugin whose record names the sources as they are now and no released file. The record in the
# repository does not fit after a change of the sources until a release is made, and nothing here may need a network.
set -eu

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$PLUGIN/scripts/lib/idd-binary.sh"

T=$(mktemp -d "${TMPDIR:-/tmp}/idd-real-build-XXXXXX")
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/scripts/lib" "$T/swift"
cp "$PLUGIN/scripts/idd" "$T/scripts/"
cp "$PLUGIN/scripts/lib/idd-binary.sh" "$T/scripts/lib/"
cp -R "$PLUGIN/swift/Package.swift" "$PLUGIN/swift/Sources" "$PLUGIN/swift/Tests" "$T/swift/"
version=$(sed -n 's/^let iddVersion = "\(.*\)"$/\1/p' "$T/swift/Sources/idd/Version.swift")
printf 'version %s\nsource %s\n' "$version" "$(idd_source_of "$T/swift")" > "$T/swift/release.txt"

unset IDD_BIN
export XDG_CACHE_HOME="$T/cache"
built=$(bash "$T/scripts/idd" version)
again=$(bash "$T/scripts/idd" version 2>&1)   # from the cache: nothing on stderr
if [ "$built" != "$version" ] || [ "$again" != "$version" ]; then
  printf 'the launcher gave [%s] and then [%s], not %s\n' "$built" "$again" "$version" >&2
  exit 1
fi
printf 'the launcher built version %s and ran it\n' "$version"
