#!/usr/bin/env bash
# idd-binary.sh — what the launcher (scripts/idd) and the release program (scripts/release-idd-binary.sh) must agree
# on: the record swift/release.txt, the platforms, the address of a file and how its SHA-256 is taken (#896).
#
# Source it. It only defines functions and two names. Every name begins with idd_: the launcher hands its environment to
# the executable, and an assignment to a name the user exported would change it.

# The platforms are a closed list. A platform outside it has no released executable.
# shellcheck disable=SC2034  # read by the release program
idd_platforms="macos-universal linux-x86_64 linux-arm64"
# The repository whose releases hold the executables.
idd_repository="PsychQuant/issue-driven-development"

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
  local idd_name idd_value
  while read -r idd_name idd_value; do
    if [ "$idd_name" = "$1" ]; then printf '%s\n' "$idd_value"; return 0; fi
  done <<< "$idd_sums"
  return 1
}

# The tag of a version, and the name of the file of a platform in its release.
idd_tag_of() { printf 'idd-bin-v%s\n' "$1"; }
idd_file_of() { printf 'idd-%s\n' "$1"; }

# idd_addresses <version> <platform> — where the file can be fetched, one address per line, in the order to try them.
# A second source is one more line here: the file of every source is checked against the same SHA-256.
idd_addresses() {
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

# idd_fetch <address> <file> — 0: fetched. 1: the server could not be reached. 2: anything else. Says why in idd_why.
idd_fetch() {
  local idd_code idd_rc
  if ! type -P curl >/dev/null; then idd_why="curl is not installed"; return 1; fi
  idd_code=$(curl -sSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --speed-limit 1000 --speed-time 30 \
    -o "$2" -w '%{http_code}' "$1" </dev/null 2>/dev/null)
  idd_rc=$?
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
