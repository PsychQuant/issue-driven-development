#!/usr/bin/env bash
# Test: scripts/release-idd-binary.sh stops where it must, and the package keeps its rules (#896).
#
# Nothing here signs, notarizes, uploads or reaches a network. The program runs in a repository made for the test, whose
# origin is a folder, and its PATH holds only fakes and the basic tools. Each fake writes to a log, so that every row
# can also say how far the program came. The Swift package itself is built and tested by the jobs `swift-*` of CI.
#
# Usage: bash test.sh   (exit 0 = pass, 1 = fail). The program runs with the bash that runs this file.

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../.." && pwd)"
PACKAGE="$(cd "$SCRIPTS/../swift" && pwd)"
. "$SCRIPTS/lib/assert-helpers.sh"
. "$SCRIPTS/lib/git-fixture-helpers.sh"
. "$SCRIPTS/lib/idd-binary.sh"
git_fixture_setup
T=$(git_fixture_mktemp) || exit 1

rules() { OUT=$(python3 "$HERE/package-rules.py" "$@" 2>&1); RC=$?; }

echo "── the package"
rules dependencies "$PACKAGE"; assert_eq "every dependency of the package is exact" "0 []" "$RC [$OUT]"
rules text "$PACKAGE"; assert_eq "only the text layer reads text by patterns and lines" "0 []" "$RC [$OUT]"
if python3 -c 'import sys; sys.exit(sys.version_info < (3, 12))'; then
  # spec-example: port-parity / patterns and their matches
  require "the table of patterns is what Python answers" \
    python3 -W ignore "$PACKAGE/Tests/fixtures/make_python_text.py" --check "$PACKAGE/Tests/fixtures/python-text.json"
  # spec-example: swift-executable / text, JSON and paths as in Python
  require "the table of the library is what Python answers" \
    python3 "$PACKAGE/Tests/fixtures/make_python_library.py" --check "$PACKAGE/Tests/fixtures/python-library.json"
else
  echo "  (the tables need Python 3.12; not compared)"
fi
require "the licence of PCRE2 is with its sources" grep -q "BSD LICENCE\|BSD-3-Clause" "$PACKAGE/Sources/CPCRE2/LICENCE.md"
VERSION=$(sed -n 's/^let iddVersion = "\(.*\)"$/\1/p' "$PACKAGE/Sources/idd/Version.swift")
require "the package has one version" idd_is_version "$VERSION"
require "the record can be read" idd_record_read "$PACKAGE/release.txt"
SOURCE=$("$BASH" "$SCRIPTS/release-idd-binary.sh" source)
summer=$(type -P sha256sum) || summer="$(type -P shasum) -a 256"
# shellcheck disable=SC2086
assert_eq "the source is taken over the files git has, without git" \
  "$(cd "$PACKAGE" && git ls-files -z -- . ':(exclude)release.txt' | xargs -0 $summer | $summer | cut -d' ' -f1)" "$SOURCE"
assert_eq "no file of the package has a name that begins with a dot" "" "$(cd "$PACKAGE" && git ls-files -- '.*' '*/.*')"
if [ "$SOURCE" = "$idd_source" ]; then
  assert_eq "a record of this package names the version it builds" "$VERSION" "$idd_version"
fi
if [ -z "$idd_sums" ]; then
  echo "  (no executable is released yet)"
  assert_eq "before the first release the launcher builds this version" "$VERSION" "$idd_version"
fi

echo "── how a dependency is named"
# spec-example: swift-executable / how a dependency is named
row() { # <exit code> <a dependency, or nothing>
  local text
  mkdir -p "$T/rules"
  text=$(cat "$PACKAGE/Package.swift")
  printf '%s\n    dependencies: [%s],\n    targets: [%s\n' "${text%%    targets: \[*}" "$2" "${text#*    targets: \[}" > "$T/rules/Package.swift"
  rules dependencies "$T/rules"
  assert_exit "[$2]" "$1" "$RC"
  [ "$1" = 0 ] || assert_grep "[$2]: it is named" "no exact version and no revision: ${2#*(}" "${OUT})"
}
URL='url: "https://example.invalid/a"'
row 0 ""
row 0 ".package($URL, exact: \"1.0.3\")"
row 0 ".package($URL, revision: \"437611671145d47e6d9679761b8a5987766f4ae5\")"
row 1 ".package($URL, from: \"1.0.3\")"
row 1 ".package($URL, branch: \"main\")"
row 1 ".package($URL, \"1.0.0\"..<\"2.0.0\")"
row 1 ".package($URL, .upToNextMinor(from: \"1.0.3\"))"
row 1 ".package($URL, revision: \"main\")"
row 1 '.package(path: "../a")'
row 0 "/* .package($URL, branch: \"main\") */"
printf 'let a = [.unsafeFlags(["-O"])]\n' > "$T/rules/Package.swift"; rules dependencies "$T/rules"
assert_exit "unsafeFlags" 1 "$RC"
rules dependencies "$T/nowhere"; assert_exit "no package: exit 2" 2 "$RC"

echo "── a pattern outside the text layer"
# spec-example: port-parity / lines and equality
source_line() { # <exit code> <a line of Swift> — in a copy of the target idd
  rm -rf "$T/rules/Sources"; mkdir -p "$T/rules/Sources"
  cp -R "$PACKAGE/Sources/idd" "$PACKAGE/Sources/IDDText" "$T/rules/Sources/"
  printf '%s\n' "$2" >> "$T/rules/Sources/idd/main.swift"
  rules text "$T/rules"
  assert_exit "$2" "$1" "$RC"
  [ "$1" = 0 ] || assert_grep "$2: the file is named" "Sources/idd/main.swift:$(grep -c '' "$T/rules/Sources/idd/main.swift")" "$OUT"
}
source_line 1 'let a = try Regex("a")'
source_line 1 'let a = /a+/'
source_line 1 'let a = text.contains(/a+/)'
source_line 1 'let a = #/a+/#'
source_line 1 'for a in text.matches(of: b) {}'
source_line 1 'import RegexBuilder'
source_line 1 'let a = try NSRegularExpression(pattern: "a")'
source_line 1 'let a = text.range(of: "a", options: .regularExpression)'
source_line 1 'let a = text.split(separator: "\n")'
source_line 1 'let a = text.split(whereSeparator: \.isNewline)'
source_line 0 'let a = b / c // not a Regex: /a+/'
source_line 0 'let a = "https://example.invalid/a" + "(/a)"'
source_line 0 'let a = try pattern.matches(in: text)'

# ── the release program ──

FAKES="$T/fakes"; mkdir "$FAKES"
cat > "$FAKES/swift" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = --version ]; then echo "Swift version $FAKE_SWIFT (swift-$FAKE_SWIFT-RELEASE)"; exit 0; fi
scratch=""; prev=""
for a in "$@"; do [ "$prev" = --scratch-path ] && scratch="$a"; prev="$a"; done
case " $* " in *" --show-bin-path "*) echo "$scratch/out"; exit 0 ;; esac
echo "swift build ${scratch##*/scratch-}" >> "$LOG"
[ "${scratch##*/scratch-}" != "$FAKE_NO_BUILD" ] || exit 1
version=$(sed -n 's/^let iddVersion = "\(.*\)"$/\1/p' Sources/idd/Version.swift)
[ "${scratch##*/scratch-}" != "$FAKE_OTHER_VERSION" ] || version=9.9.9
mkdir -p "$scratch/out"
printf '#!%s\n# %s\necho %s\n' "$BASH" "${scratch##*/}" "$version" > "$scratch/out/idd"
chmod 755 "$scratch/out/idd"
[ "${scratch##*/scratch-}" != "$FAKE_LARGE" ] || head -c 20000001 /dev/zero >> "$scratch/out/idd"
EOF
cat > "$FAKES/container" <<'EOF'
#!/usr/bin/env bash
echo "container $4" >> "$LOG"
folder=""; prev=""; file=""
for a in "$@"; do [ "$prev" = --volume ] && folder="${a%:/idd}"; case "$a" in /idd/*) file="${a#/idd/}" ;; esac; prev="$a"; done
exec "$folder/$file" version
EOF
cat > "$FAKES/codesign" <<'EOF'
#!/usr/bin/env bash
echo "codesign $1" >> "$LOG"
case "$1" in --force) [ "$FAKE_SIGN" = yes ] && echo '# signed' >> "${!#}" ;; esac
EOF
cat > "$FAKES/ditto" <<'EOF'
#!/usr/bin/env bash
cp "$3" "$4"
EOF
cat > "$FAKES/xcrun" <<'EOF'
#!/usr/bin/env bash
echo "xcrun $1 $2" >> "$LOG"
echo "{\"id\":\"1\",\"status\":\"$FAKE_NOTARY\"}"
EOF
cat > "$FAKES/lipo" <<'EOF'
#!/usr/bin/env bash
echo "$FAKE_ARCHS"
EOF
cat > "$FAKES/file" <<'EOF'
#!/usr/bin/env bash
echo "$1: ELF 64-bit LSB executable, $FAKE_LINK linked"
EOF
cat > "$FAKES/uname" <<'EOF'
#!/usr/bin/env bash
echo "$FAKE_SYSTEM"
EOF
# A release on the fake GitHub: a folder per tag, and the tag in the origin of the fixture.
cat > "$FAKES/gh" <<'EOF'
#!/usr/bin/env bash
echo "gh $*" >> "$LOG"
[ "$FAKE_GH" = yes ] || exit 1
[ "$1 $2" = "release create" ] || exit 1
mkdir "$PUBLIC/$3" || exit 1
prev=""; for a in "$@"; do [ "$prev" = --target ] && commit="$a"; prev="$a"; case "$a" in /*/idd-*) cp "$a" "$PUBLIC/$3/" ;; esac; done
git -C "$ORIGIN" tag "$3" "$commit"
EOF
cat > "$FAKES/curl" <<'EOF'
#!/usr/bin/env bash
out=""; prev=""; for a in "$@"; do [ "$prev" = -o ] && out="$a"; prev="$a"; done
url="${!#}"; path="${url#https://github.com/PsychQuant/issue-driven-development/releases/download/}"
echo "curl $path" >> "$LOG"
if [ "$FAKE_PUBLIC" = unreachable ]; then printf 000; exit 7; fi
if [ ! -f "$PUBLIC/$path" ]; then printf 404; exit 0; fi
cp "$PUBLIC/$path" "$out"
[ "${path##*/idd-}" != "$FAKE_PUBLIC" ] || echo more >> "$out"
printf 200
EOF
chmod 755 "$FAKES"/*
BIN="$T/bin"; mkdir "$BIN"
ln -s "$BASH" "$BIN/bash"
for tool in env git dirname mkdir mktemp mv rm cp cat grep sed wc tar find sort tr xargs chmod head sha256sum shasum; do
  found=$(type -P "$tool") && ln -s "$found" "$BIN/$tool"
done
for tool in container codesign ditto xcrun lipo file uname gh curl; do ln -s "$FAKES/$tool" "$BIN/$tool"; done

# reset — a repository whose main is at origin, with a package of version 0.2.0 and a record of the released 0.1.0
reset() {
  rm -rf "$T/repo" "$T/origin" "$T/public" "$T/out"; mkdir "$T/public"
  git_fixture_init "$T/repo"
  P="$T/repo/plugins/x"
  mkdir -p "$P/scripts/lib" "$P/swift/Sources/idd"
  cp "$SCRIPTS/release-idd-binary.sh" "$P/scripts/"; cp "$SCRIPTS/lib/idd-binary.sh" "$P/scripts/lib/"
  printf 'let iddVersion = "0.2.0"\n' > "$P/swift/Sources/idd/Version.swift"
  printf 'package\n' > "$P/swift/Package.swift"; printf '.build/\n' > "$T/repo/.gitignore"
  record_of 0.1.0 > "$P/swift/release.txt"
  git -C "$T/repo" add -A; git -C "$T/repo" commit -q -m start; git -C "$T/repo" branch -M main
  git clone -q --bare "$T/repo" "$T/origin"; git -C "$T/repo" remote add origin "$T/origin"
  LOG="$T/log"; : > "$LOG"
  SWIFT=6.4.1 NO_BUILD="" OTHER_VERSION="" LARGE="" SIGN=yes NOTARY=Accepted ARCHS="x86_64 arm64" LINK=statically
  SYSTEM=Darwin GH=yes PUBLIC=right EXTRA=()
}
record_of() { # <version> — a complete record with the source of the package as it is now
  local zeros
  zeros=$(printf '%064d' 0)
  printf 'version %s\nsource %s\nmacos-universal %s\nlinux-x86_64 %s\nlinux-arm64 %s\n' "$1" "${2:-$zeros}" "$zeros" "$zeros" "$zeros"
}
release() { # <argument>... — sets RC, OUT and LOGGED
  # HOME is empty here, so that no toolchain and no keychain of this machine can be found.
  OUT=$(cd "$T" && env -i PATH="$BIN" HOME="$T/no-home" TMPDIR="$TMPDIR" LOG="$LOG" PUBLIC="$T/public" ORIGIN="$T/origin" \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$GIT_CONFIG_GLOBAL" GIT_CEILING_DIRECTORIES="$GIT_CEILING_DIRECTORIES" \
    IDD_RELEASE_SWIFT="$FAKES/swift" DEVELOPER_ID=nobody NOTARY_PROFILE=none \
    FAKE_SWIFT="$SWIFT" FAKE_NO_BUILD="$NO_BUILD" FAKE_OTHER_VERSION="$OTHER_VERSION" FAKE_LARGE="$LARGE" FAKE_SIGN="$SIGN" \
    FAKE_NOTARY="$NOTARY" FAKE_ARCHS="$ARCHS" FAKE_LINK="$LINK" FAKE_SYSTEM="$SYSTEM" FAKE_GH="$GH" FAKE_PUBLIC="$PUBLIC" \
    ${EXTRA[@]+"${EXTRA[@]}"} "$BASH" "$P/scripts/release-idd-binary.sh" "$@" 2>&1 </dev/null); RC=$?
  LOGGED=$(cat "$LOG")
}
unchanged() { assert_eq "$1: the record is unchanged" "$(git -C "$T/repo" show "main:plugins/x/swift/release.txt")" "$(cat "$P/swift/release.txt")"; }

echo "── a release from start to end"
reset; release build --out "$T/out"
assert_exit "build: exit 0" 0 "$RC"
assert_eq "build: every step, and nothing after them" \
  "swift build macos-universal|swift build linux-x86_64|swift build linux-arm64|codesign --force|codesign --verify|xcrun notarytool submit|container amd64|container arm64|" \
  "$(printf '%s\n' "$LOGGED" | tr '\n' '|')"
assert_grep "build: it says how to go on" "--approved 0.2.0" "$OUT"
unchanged "build"
assert_eq "build: the checkout has no new file" "" "$(git -C "$T/repo" status --porcelain)"
: > "$LOG"; release publish --out "$T/out" --approved 0.2.0
assert_exit "publish: exit 0" 0 "$RC"
assert_grep "publish: the tag is on the commit that was built" "--target $(git -C "$T/repo" rev-parse HEAD)" "$LOGGED"
assert_grep "publish: it does not become the latest release" "--latest=false" "$LOGGED"
assert_eq "publish: each file is downloaded from where the launcher looks" \
  "$(for p in $idd_platforms; do idd_address_of 0.2.0 "$p"; done | sed 's|.*/download/|curl |')" "$(printf '%s\n' "$LOGGED" | grep '^curl')"
want="version 0.2.0"$'\n'"source $(env -i PATH="$PATH" TMPDIR="$TMPDIR" "$BASH" "$P/scripts/release-idd-binary.sh" source)"
for p in $idd_platforms; do want="$want"$'\n'"$p $(idd_sha256 "$T/public/idd-bin-v0.2.0/idd-$p")"; done
assert_eq "publish: the record names what is public" "$want" "$(cat "$P/swift/release.txt")"
release check; assert_exit "check: exit 0 after it" 0 "$RC"

echo "── what stops a release"
# spec-example: swift-executable / what stops a release
before_build() { # <name> <text of the message>
  release build --out "$T/out"
  assert_exit "$1: exit 1" 1 "$RC"
  assert_grep "$1: it says why" "$2" "$OUT"
  assert_eq "$1: nothing was built" "" "$LOGGED"
  refute "$1: no folder was made" test -e "$T/out"
}
reset; echo more >> "$P/swift/Package.swift"; before_build "a changed file" "has changes"
reset; : > "$P/swift/new"; before_build "a new file" "has changes"
reset; git -C "$T/repo" commit -q --allow-empty -m later; before_build "a commit that is not at origin" "not the tip of main"
reset; git -C "$T/repo" commit -q --allow-empty -m later; git -C "$T/repo" push -q origin main
git -C "$T/repo" checkout -q HEAD~1; before_build "an older commit" "not the tip of main"
reset; git -C "$T/origin" tag idd-bin-v0.2.0; before_build "the tag is at origin" "the tag idd-bin-v0.2.0 exists"
reset; git -C "$T/repo" tag idd-bin-v0.2.0; before_build "the tag is only here" "the tag idd-bin-v0.2.0 exists"
reset; git -C "$T/repo" remote set-url origin "$T/nowhere"; before_build "origin cannot be reached" "cannot be read"
reset; SYSTEM=Linux; before_build "no Mac" "on a Mac"
reset; SWIFT=6.4.4; before_build "another Swift" "is not Swift 6.4.1"
reset; EXTRA=(DEVELOPER_ID=); before_build "no certificate" "DEVELOPER_ID"
reset; EXTRA=(NOTARY_PROFILE=); before_build "no profile" "NOTARY_PROFILE"

before_upload() { # <name> <text of the message> — build stops, and publish has nothing to go on with
  release build --out "$T/out"
  assert_exit "$1: exit 1" 1 "$RC"
  assert_grep "$1: it says why" "$2" "$OUT"
  release publish --out "$T/out" --approved 0.2.0
  assert_exit "$1: publish stops as well" 1 "$RC"
  refute_grep "$1: nothing was uploaded" "gh " "$LOGGED"
}
for p in $idd_platforms; do
  reset; OTHER_VERSION="$p"; before_upload "another version for $p" "the executable for $p says version [9.9.9], not 0.2.0"
  reset; NO_BUILD="$p"; before_upload "no build for $p" "the build for $p failed"
  reset; LARGE="$p"; before_upload "more than 20 MB for $p" "20000000 is the limit"
done
reset; ARCHS=arm64; before_upload "one architecture" "has no x86_64"
reset; LINK=dynamically; before_upload "not static" "is not static"
reset; SIGN=no; before_upload "no signature" "the signature failed"
reset; NOTARY=Invalid; before_upload "Apple refuses" "Apple did not accept"
refute_grep "Apple refuses: nothing ran after it" "container" "$LOGGED"

reset; release build --out "$T/out"; : > "$LOG"
release publish --out "$T/out"
assert_exit "no approval: exit 1" 1 "$RC"
assert_eq "no approval: nothing was uploaded" "" "$LOGGED"
release publish --out "$T/out" --approved 0.1.0
assert_exit "the approval of another version: exit 1" 1 "$RC"
assert_eq "the approval of another version: nothing was uploaded" "" "$LOGGED"
echo more >> "$T/out/idd-linux-arm64"; release publish --out "$T/out" --approved 0.2.0
assert_exit "a file that changed after the build: exit 1" 1 "$RC"
assert_eq "a file that changed after the build: nothing was uploaded" "" "$LOGGED"

for p in $idd_platforms; do
  reset; PUBLIC="$p"; release build --out "$T/out"; release publish --out "$T/out" --approved 0.2.0
  assert_exit "other bytes at the address of $p: exit 1" 1 "$RC"
  assert_grep "other bytes at the address of $p: it says so" "gives other bytes" "$OUT"
  unchanged "other bytes at the address of $p"
done
reset; PUBLIC=unreachable; release build --out "$T/out"; release publish --out "$T/out" --approved 0.2.0
assert_exit "the download does not work yet: exit 1" 1 "$RC"
unchanged "the download does not work yet"
: > "$LOG"; release publish --out "$T/out" --approved 0.2.0
assert_exit "publish again: exit 1" 1 "$RC"
refute_grep "publish again: a release is never replaced" "gh " "$LOGGED"
PUBLIC=right; release record --out "$T/out"
assert_exit "record again, later: exit 0" 0 "$RC"
assert_grep "record again, later: the record names the version" "version 0.2.0" "$(cat "$P/swift/release.txt")"
reset; GH=no; release build --out "$T/out"; release publish --out "$T/out" --approved 0.2.0
assert_exit "gh fails: exit 1" 1 "$RC"
refute_grep "gh fails: nothing is downloaded" "curl" "$LOGGED"
unchanged "gh fails"

echo "── the check before a release of the plugin"
# spec-example: swift-executable / what the check says
reset
release source; record_of 0.2.0 "$OUT" > "$P/swift/release.txt"; git -C "$T/repo" commit -q -a -m record
release check; assert_exit "nothing changed" 0 "$RC"
echo more >> "$T/repo/README"; mkdir "$P/swift/.build"; : > "$P/swift/.build/x"; git -C "$T/repo" add -A
release check; assert_exit "only files outside the package changed" 0 "$RC"
cp "$P/swift/Package.swift" "$T/keep"; echo more >> "$P/swift/Package.swift"
release check; assert_exit "a file of the package changed" 1 "$RC"
assert_grep "a file of the package changed: it says what to do" "release a new one first" "$OUT"
cp "$T/keep" "$P/swift/Package.swift"; release check; assert_exit "and changed back" 0 "$RC"
git -C "$T/repo" mv plugins/x/swift/Package.swift plugins/x/swift/Other.swift
release check; assert_exit "a file of the package has another name" 1 "$RC"
git -C "$T/repo" mv plugins/x/swift/Other.swift plugins/x/swift/Package.swift; rm "$P/swift/Package.swift"
release check; assert_exit "a file of the package is gone" 1 "$RC"
cp "$T/keep" "$P/swift/Package.swift"; sed -i.old '/^linux-arm64/d' "$P/swift/release.txt"
release check; assert_exit "a platform without an executable" 1 "$RC"
assert_grep "a platform without an executable: it is named" "for linux-arm64 yet" "$OUT"

sed -i.old '/^linux/d; /^macos/d' "$P/swift/release.txt"
release check; assert_exit "no executable was released yet" 1 "$RC"

echo "── called in a wrong way"
for arguments in "" "make" "build" "build --out" "build --approved 0.2.0 --out x" "check --out x" "size"; do
  # shellcheck disable=SC2086
  release $arguments; assert_exit "[$arguments]: exit 2" 2 "$RC"
done
head -c 20000000 /dev/zero > "$T/fits"; head -c 20000001 /dev/zero > "$T/large"; : > "$T/empty"
release size "$T/fits"; assert_exit "20,000,000 bytes fit" 0 "$RC"
release size "$T/fits" "$T/large"; assert_exit "one more does not" 1 "$RC"
release size "$T/empty"; assert_exit "an empty file does not" 1 "$RC"

print_summary "idd-binary-release"
