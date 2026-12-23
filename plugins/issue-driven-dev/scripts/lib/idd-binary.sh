#!/usr/bin/env bash
# idd-binary.sh — what the launcher (scripts/idd) and the release program (scripts/release-idd-binary.sh) must agree
# on: the record swift/release.txt, the platforms, the address of a file, how its SHA-256 is taken and the SHA-256 over
# the sources (#896).
#
# Source it. It only defines functions and three names. Every name begins with idd_: the launcher hands its environment
# to the executable, and an assignment to a name the user exported would change it.
#
# No here-document and no here-string: bash 3.2 writes them to a temporary file, and there may be no folder for one.

# The platforms are a closed list. A platform outside it has no released executable.
# shellcheck disable=SC2034  # read by the release program
idd_platforms="macos-universal linux-x86_64 linux-arm64"
# The repository whose releases hold the executables.
idd_repository="PsychQuant/issue-driven-development"
# The process that runs in the background now.
idd_child=""

# idd_platform_of "<uname -sm>" — the name of the platform; outside the list "<system>-<machine>". Returns 1 when that
# cannot be the name of a folder.
idd_platform_of() {
  case "$1" in
    "Darwin arm64"|"Darwin x86_64") printf 'macos-universal\n' ;;
    "Linux x86_64"|"Linux amd64") printf 'linux-x86_64\n' ;;
    "Linux aarch64"|"Linux arm64") printf 'linux-arm64\n' ;;
    *)
      case "$1" in ""|.*|*[!A-Za-z0-9._\ -]*) return 1 ;; esac
      printf '%s\n' "${1// /-}" ;;
  esac
}

# Is it 64 lower-case hexadecimal digits?
idd_is_sha256() {
  [ "${#1}" -eq 64 ] || return 1
  case "$1" in *[!0123456789abcdef]*) return 1 ;; esac
}

# Is it a version, three numbers with dots?
idd_is_version() {
  local idd_form='^(0|[123456789][0123456789]*)[.](0|[123456789][0123456789]*)[.](0|[123456789][0123456789]*)$'
  [[ "$1" =~ $idd_form ]]
}

# idd_record_read <file> — sets idd_version, idd_source and idd_sums, one "<platform> <SHA-256>" per line. Before the
# first release the record has no line of a platform; that is a valid record. Returns 1 with idd_why otherwise.
idd_record_read() {
  local idd_line idd_name idd_value idd_bad=""
  idd_version="" idd_source="" idd_sums="" idd_why=""
  if [ ! -f "$1" ] || [ ! -r "$1" ]; then idd_why="there is no readable record $1"; return 1; fi
  while IFS= read -r idd_line || [ -n "$idd_line" ]; do
    idd_name="${idd_line%% *}" idd_value="${idd_line#* }"
    case "$idd_name" in
      version)
        if [ -n "$idd_version" ] || ! idd_is_version "$idd_value"; then idd_bad=yes; fi
        idd_version="$idd_value" ;;
      source)
        if [ -n "$idd_source" ] || ! idd_is_sha256 "$idd_value"; then idd_bad=yes; fi
        idd_source="$idd_value" ;;
      macos-universal|linux-x86_64|linux-arm64)
        if idd_sum_of "$idd_name" >/dev/null || ! idd_is_sha256 "$idd_value"; then idd_bad=yes; fi
        idd_sums="$idd_sums$idd_name $idd_value"$'\n' ;;
      *) idd_bad=yes ;;
    esac
    if [ -n "$idd_bad" ]; then idd_why="the record $1 has a line it must not have: [$idd_line]"; return 1; fi
  done < "$1"
  if [ -z "$idd_version" ] || [ -z "$idd_source" ]; then
    idd_why="the record $1 has no version or no source"; return 1
  fi
}

# idd_sum_of <platform> — its SHA-256 in the record that was read; returns 1 when the record has none.
idd_sum_of() {
  local idd_end=$'\n' idd_rest
  idd_rest="$idd_end$idd_sums"
  case "$idd_rest" in *"$idd_end$1 "*) ;; *) return 1 ;; esac
  idd_rest="${idd_rest#*"$idd_end$1 "}"
  printf '%s\n' "${idd_rest%%"$idd_end"*}"
}

# The tag of a version, and the name of the file of a platform in its release.
idd_tag_of() { printf 'idd-bin-v%s\n' "$1"; }
idd_file_of() { printf 'idd-%s\n' "$1"; }

# idd_address_of <version> <platform> — where the file is fetched. It is fetched with curl, not with gh: in a cloud session
# `gh release download` is refused, and this address is not.
idd_address_of() {
  printf 'https://github.com/%s/releases/download/%s/%s\n' "$idd_repository" "$(idd_tag_of "$1")" "$(idd_file_of "$2")"
}

# idd_sha256 <file> — returns 1 when it cannot be taken.
idd_sha256() {
  local idd_out
  if type -P sha256sum >/dev/null; then idd_out=$(sha256sum < "$1") || return 1
  elif type -P shasum >/dev/null; then idd_out=$(shasum -a 256 < "$1") || return 1
  else return 1; fi
  idd_out="${idd_out%% *}"
  idd_is_sha256 "$idd_out" || return 1
  printf '%s\n' "$idd_out"
}

# idd_source_of <folder of the package> — the SHA-256 over the name and the SHA-256 of every file of the package, the
# record left out. An installed plugin has no git, so the files are looked for. What a build or a system leaves there has a
# name that begins with a dot, and no file of the package has. Returns 1 when it cannot be taken.
idd_source_of() {
  local idd_out
  local -a idd_tool
  if type -P sha256sum >/dev/null; then idd_tool=(sha256sum)
  elif type -P shasum >/dev/null; then idd_tool=(shasum -a 256)
  else return 1; fi
  idd_out=$(
    set -o pipefail
    CDPATH='' cd -- "$1" >/dev/null && [ -f Package.swift ] &&
      find . -name '.?*' -prune -o ! -type d ! -path ./release.txt -print | sed 's|^[.]/||' | LC_ALL=C sort |
        tr '\n' '\0' | xargs -0 "${idd_tool[@]}" | "${idd_tool[@]}"
  ) || return 1
  idd_out="${idd_out%% *}"
  idd_is_sha256 "$idd_out" || return 1
  printf '%s\n' "$idd_out"
}

# idd_fetch <address> <file> — 0: fetched. 1: the server could not be reached. 2: anything else. Says why in idd_why.
# curl runs in the background, so that a trap of the caller can stop it.
idd_fetch() {
  local idd_code idd_rc
  if ! type -P curl >/dev/null; then idd_why="curl is not installed"; return 1; fi
  curl -sSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --speed-limit 1000 --speed-time 30 \
    -o "$2" -w '%{http_code}' "$1" </dev/null 2>/dev/null >"$2.http" &
  idd_child=$!
  wait "$idd_child"
  idd_rc=$?
  idd_child="" idd_code=""
  IFS= read -r idd_code 2>/dev/null < "$2.http"   # it has no line feed, so `read` returns 1
  rm -f "$2.http"
  if [ "$idd_rc" -eq 0 ] && [ "$idd_code" = 200 ]; then return 0; fi
  # Not reached is a closed list of exit codes: 5 and 6 no address for the proxy or the host, 7 no connection, 28 no
  # answer in time. With an HTTP status other than a redirect a server did answer, so that is not one of them.
  case "$idd_rc/$idd_code" in
    [567]/|[567]/000|[567]/3??|28/|28/000|28/3??)
      idd_why="$1 could not be reached (curl exit $idd_rc)"; return 1 ;;
  esac
  # shellcheck disable=SC2034  # read by the callers
  idd_why="$1 gave HTTP ${idd_code:-000} (curl exit $idd_rc)"
  return 2
}
