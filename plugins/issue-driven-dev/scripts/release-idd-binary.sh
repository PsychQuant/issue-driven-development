#!/usr/bin/env bash
# release-idd-binary.sh — makes and publishes the three executables of `idd`, and checks the record (#896).
#
#   release-idd-binary.sh check                              may the plugin be released with this package and record?
#   release-idd-binary.sh build --out <new folder>           builds, signs, notarizes and tries the executables
#   release-idd-binary.sh publish --out <folder> --approved <version>
#                                                            creates the tag and the release, then does `record`
#   release-idd-binary.sh record --out <folder>              downloads the files, compares them, writes the record
#   release-idd-binary.sh source                             prints the SHA-256 over the package
#   release-idd-binary.sh size <file>...                     is each file 20 MB at most?
#
# Exit codes: 0 done; 1 it stopped, stderr says why; 2 it was called in a wrong way.
#
# Run `check` before every release of the plugin. It exits 1 when a file of the package changed after the record was
# written: a new executable has to be released first.
#
# A release, in this order:
#   1. Raise the version in swift/Sources/idd/Version.swift and merge it to main. Do not touch swift/release.txt: main
#      is what users install, and the record may only name files that are there.
#   2. `build`, from an unchanged checkout of the tip of main, on a Mac with Swift 6.4.1 of swift.org, its static Linux
#      SDK and Apple's `container`. DEVELOPER_ID names the certificate for codesign, NOTARY_PROFILE the keychain profile
#      for notarytool. Nothing is published; only the file for macOS goes to Apple, which notarizes it.
#   3. `publish`, after the maintainer approved that version. This cannot be taken back: a released file is never
#      replaced, and a mistake needs a new version.
#   4. Merge the changed swift/release.txt.
# When 3 stopped after the upload, repeat `record`.
set -u

stop() { printf 'release-idd-binary: %s\n' "$1" >&2; exit 1; }
wrong() { printf 'release-idd-binary: %s\n' "$1" >&2; exit 2; }

unset CDPATH   # with it, `cd` to a relative path could lead elsewhere
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd) || stop "its own folder cannot be read"
# shellcheck source=lib/idd-binary.sh
. "$here/lib/idd-binary.sh"
package=$(cd "$here/../swift" && pwd) || stop "there is no package"
record_file="$package/release.txt"

# One toolchain for the three, so that all are built by the same compiler.
swift_version=6.4.1
swift="${IDD_RELEASE_SWIFT:-${HOME:-}/Library/Developer/Toolchains/swift-$swift_version-RELEASE.xctoolchain/usr/bin/swift}"
size_limit=20000000

# The SHA-256 over the name and the SHA-256 of every tracked file of the package, the record left out.
source_sum() {
  local list code
  local -a summer
  if type -P sha256sum >/dev/null; then summer=(sha256sum); else summer=(shasum -a 256); fi
  list=$(mktemp "${TMPDIR:-/tmp}/idd-source-XXXXXX") || return 1
  (
    set -o pipefail
    cd "$package" && git ls-files -z -- . ':(exclude)release.txt' | xargs -0 "${summer[@]}"
  ) > "$list" && [ -s "$list" ] && idd_sha256 "$list"
  code=$?
  rm -f "$list"
  return "$code"
}

# The version the package builds.
package_version() {
  local found
  found=$(sed -n 's/^let iddVersion = "\(.*\)"$/\1/p' "$package/Sources/idd/Version.swift") || return 1
  idd_is_version "$found" && printf '%s\n' "$found"
}

fits() { # <file> — is it 20 MB at most?
  local bytes
  bytes=$(wc -c < "$1") || stop "$1 cannot be read"
  bytes=$((bytes))
  [ "$bytes" -gt 0 ] || stop "$1 is empty"
  [ "$bytes" -le "$size_limit" ] ||
    stop "$1 has $bytes bytes, and $size_limit is the limit. The full Foundation makes it that large; use FoundationEssentials"
}

tag_is_new() { # <tag>
  local found
  found=$(git -C "$package" ls-remote origin "refs/tags/$1") || stop "the tags of origin cannot be read"
  if [ -n "$found" ] || git -C "$package" rev-parse -q --verify "refs/tags/$1" >/dev/null; then
    stop "the tag $1 exists. A released file is never replaced: raise the version in Sources/idd/Version.swift"
  fi
}

# What `build` leaves for `publish` and `record`: the commit, and the lines of the record.
state_read() { # <folder>
  local name
  commit=$(cat "$1/commit" 2>/dev/null) || stop "$1 holds no finished build; run build first"
  idd_record_read "$1/release.txt" || stop "$idd_why"
  for name in $idd_platforms; do
    idd_sum_of "$name" >/dev/null || stop "$1/release.txt has no line for $name"
  done
}

check() {
  local name now
  idd_record_read "$record_file" || stop "$idd_why"
  for name in $idd_platforms; do
    idd_sum_of "$name" >/dev/null || stop "there is no released executable $idd_version for $name yet; release one first"
  done
  now=$(source_sum) || stop "the SHA-256 over the package cannot be taken"
  [ "$now" = "$idd_source" ] ||
    stop "the package changed after the executable $idd_version was released; raise its version and release a new one first"
  printf 'the package is the one that the executable %s was built from\n' "$idd_version"
}

built() { # <platform> <option of swift build>... — builds into $out/idd-<platform>
  local name="$1" folder
  shift
  set -- build -c release --product idd --package-path "$out/package" --scratch-path "$out/scratch-$name" "$@"
  # In the copy of the package: a .swift-version elsewhere must not choose the toolchain.
  (cd "$out/package" && "$swift" "$@") >&2 || stop "the build for $name failed"
  folder=$(cd "$out/package" && "$swift" "$@" --show-bin-path) || stop "the build for $name cannot be found"
  cp "$folder/idd" "$out/$(idd_file_of "$name")" || stop "the build for $name cannot be found"
}

says_version() { # <platform> — runs `idd version` with the executable in $out
  local file
  file=$(idd_file_of "$1")
  case "$1" in
    macos-universal) "$out/$file" version </dev/null ;;
    linux-x86_64) container run --rm --arch amd64 --volume "$out:/idd" alpine:3 "/idd/$file" version </dev/null ;;
    linux-arm64) container run --rm --arch arm64 --volume "$out:/idd" alpine:3 "/idd/$file" version </dev/null ;;
  esac
}

build() { # <folder>
  local out="$1" name version tip sum text lines
  version=$(package_version) || stop "Sources/idd/Version.swift names no version"
  [ "$(uname -s)" = Darwin ] || stop "the executable for macOS can only be built and signed on a Mac"
  text=$(git -C "$package" status --porcelain) || stop "the checkout cannot be read"
  [ -z "$text" ] || stop "the checkout has changes; build from an unchanged one"
  commit=$(git -C "$package" rev-parse HEAD) || stop "the checkout has no commit"
  tip=$(git -C "$package" ls-remote origin refs/heads/main) || stop "origin cannot be read"
  [ "${tip%%[[:space:]]*}" = "$commit" ] || stop "the checkout is not the tip of main of origin"
  tag_is_new "$(idd_tag_of "$version")"
  sum=$(source_sum) || stop "the SHA-256 over the package cannot be taken"
  if [ -z "${DEVELOPER_ID:-}" ] || [ -z "${NOTARY_PROFILE:-}" ]; then
    stop "DEVELOPER_ID and NOTARY_PROFILE have to be set"
  fi
  text=$("$swift" --version 2>/dev/null) || stop "there is no Swift at $swift; set IDD_RELEASE_SWIFT"
  case "$text" in *"Swift version $swift_version "*) ;; *) stop "$swift is not Swift $swift_version" ;; esac
  for name in container codesign xcrun ditto lipo file; do
    type -P "$name" >/dev/null || stop "$name is not installed"
  done
  mkdir "$out" || stop "$out cannot be made; name a folder that does not exist yet"
  out=$(cd "$out" && pwd) || stop "$1 cannot be read"

  # From the commit, not from the checkout: an ignored file cannot get in.
  mkdir "$out/package"
  git -C "$package" archive --output "$out/package.tar" "$commit" . && tar -x -f "$out/package.tar" -C "$out/package" ||
    stop "the package cannot be copied"
  built macos-universal --arch arm64 --arch x86_64
  built linux-x86_64 --swift-sdk x86_64-swift-linux-musl -Xlinker -s
  built linux-arm64 --swift-sdk aarch64-swift-linux-musl -Xlinker -s

  text=$(lipo -archs "$out/idd-macos-universal") || stop "lipo cannot read the executable for macOS"
  for name in arm64 x86_64; do
    case " $text " in *" $name "*) ;; *) stop "the executable for macOS has no $name" ;; esac
  done
  for name in linux-x86_64 linux-arm64; do
    text=$(file "$out/$(idd_file_of "$name")") || stop "the executable for $name cannot be read"
    case "$text" in *"statically linked"*) ;; *) stop "the executable for $name is not static" ;; esac
  done
  for name in $idd_platforms; do fits "$out/$(idd_file_of "$name")"; done

  codesign --force --timestamp --options runtime --identifier org.psychquant.idd --sign "$DEVELOPER_ID" \
    "$out/idd-macos-universal" && codesign --verify --strict "$out/idd-macos-universal" || stop "the signature failed"
  ditto -c -k "$out/idd-macos-universal" "$out/notarize.zip" || stop "the archive for notarytool cannot be made"
  # notarytool can exit 0 for a file that Apple refused, so the status decides.
  text=$(xcrun notarytool submit "$out/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json) ||
    stop "notarytool failed: $text"
  printf '%s' "$text" | grep -Eq '"status" *: *"Accepted"' || stop "Apple did not accept the executable: $text"

  for name in $idd_platforms; do
    text=$(says_version "$name") || stop "the executable for $name does not run"
    [ "$text" = "$version" ] || stop "the executable for $name says version [$text], not $version"
  done

  lines="version $version"$'\n'"source $sum"
  for name in $idd_platforms; do
    text=$(idd_sha256 "$out/$(idd_file_of "$name")") || stop "the SHA-256 for $name cannot be taken"
    lines="$lines"$'\n'"$name $text"
  done
  printf '%s\n' "$lines" > "$out/release.txt" || stop "$out cannot be written to"
  # Last: without this file there is no finished build.
  printf '%s\n' "$commit" > "$out/commit" || stop "$out cannot be written to"
  printf 'built from %s; nothing is published:\n%s\n' "$commit" "$lines"
  printf 'when the maintainer has approved it: %s publish --out %q --approved %s\n' "$0" "$out" "$version"
}

publish() { # <folder> <approved version>
  local out="$1" name tag
  local -a files
  state_read "$out"
  [ -n "$2" ] || stop "nothing is uploaded without the approval of the maintainer: --approved $idd_version"
  [ "$2" = "$idd_version" ] || stop "$out holds version $idd_version, and $2 was approved"
  tag=$(idd_tag_of "$idd_version")
  tag_is_new "$tag"
  files=()
  for name in $idd_platforms; do
    [ "$(idd_sha256 "$out/$(idd_file_of "$name")")" = "$(idd_sum_of "$name")" ] || stop "$name changed after the build"
    files+=("$out/$(idd_file_of "$name")")
  done
  # Not "Latest": that is the newest release of the plugin.
  gh release create "$tag" "${files[@]}" --repo "$idd_repository" --target "$commit" --latest=false \
    --title "idd $idd_version" \
    --notes "The executable \`idd\` $idd_version, which scripts/idd of the plugin downloads. The plugin records the SHA-256 of each file." ||
    stop "gh could not create the release $tag. Before you try again, look for a draft at https://github.com/$idd_repository/releases"
  record "$out"
}

record() { # <folder>
  local out="$1" name address got
  state_read "$out"
  got=$(mktemp "$out/download.XXXXXX") || stop "$out cannot be written to"
  for name in $idd_platforms; do
    while IFS= read -r address; do
      idd_fetch "$address" "$got" || stop "$idd_why. The record is unchanged. Repeat this: $0 record --out $out"
      [ "$(idd_sha256 "$got")" = "$(idd_sum_of "$name")" ] ||
        stop "$address gives other bytes than were built. The record is unchanged"
    done <<< "$(idd_addresses "$idd_version" "$name")"
  done
  rm -f "$got"
  cp "$out/release.txt" "$record_file" || stop "$record_file cannot be written"
  printf 'the three files of %s are public and right, and %s names them. Merge it to main\n' "$idd_version" "$record_file"
}

[ $# -gt 0 ] || wrong "name one of check, build, publish, record, source, size"
command="$1"
shift
case "$command" in
  size)
    [ $# -gt 0 ] || wrong "size needs a file"
    for name in "$@"; do fits "$name"; done
    exit 0 ;;
  check|source) [ $# -eq 0 ] || wrong "$command takes no option" ;;
  build|publish|record) ;;
  *) wrong "unknown command $command" ;;
esac
folder="" approved=""
while [ $# -gt 0 ]; do
  if [ $# -lt 2 ] || [ -z "$2" ]; then wrong "$1 needs a value"; fi
  case "$command $1" in
    "build --out"|"publish --out"|"record --out") folder="$2" ;;
    "publish --approved") approved="$2" ;;
    *) wrong "$command has no option $1" ;;
  esac
  shift 2
done
case "$command" in
  check) check ;;
  source) source_sum || stop "the SHA-256 over the package cannot be taken" ;;
  *)
    [ -n "$folder" ] || wrong "$command needs --out <folder>"
    if [ "$command" = publish ]; then publish "$folder" "$approved"; else "$command" "$folder"; fi ;;
esac
