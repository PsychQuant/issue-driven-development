#!/usr/bin/env bash
# port-parity.sh — does a program that moved to Swift still do what the old one did? (#896)
#
#   port-parity.sh --old <command> --new <command> --cases <folder>
#
# Runs both commands on every case and compares stdout, stderr, the exit code, and the files that are left: their
# names, their kind, their mode, where a link points and their bytes. Exit codes:
#   0  every case is the same
#   1  a case differs; the output names the case and what differs: stdout, stderr, exit code or files
#   2  it could not compare: no cases, a case it cannot read, a command that cannot be started, a file that is left and
#      cannot be read, a wrong option
#
# <command> is a line for bash; the arguments of the case follow it. It runs in the folder of the case's files, so a
# path in it has to be absolute: --old "python3 $PWD/scripts/x.py" --new "$PWD/scripts/idd x".
#
# A case is a folder in <folder>. Its name is the name of the case. It holds:
#   args    one argument per line; an empty file is no argument, and an empty line is an empty argument
#   stdin   optional; without it stdin is empty
#   files/  optional; what is in the working folder at the start
# Both commands run in a folder with the same path, so a program that prints its path gives the same text twice.
#
# Needs only bash 3.2. What a program writes outside its working folder is not compared.
set -u

stop() { printf 'port-parity: %s\n' "$1" >&2; exit 2; }

old="" new="" cases=""
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] && [ -n "$2" ] || stop "$1 needs a value; usage: port-parity.sh --old <command> --new <command> --cases <folder>"
  case "$1" in
    --old) old="$2" ;;
    --new) new="$2" ;;
    --cases) cases="$2" ;;
    *) stop "unknown option $1" ;;
  esac
  shift 2
done
if [ -z "$old" ] || [ -z "$new" ] || [ -z "$cases" ]; then stop "--old, --new and --cases are all needed"; fi
[ -d "$cases" ] || stop "there is no folder $cases"

T=$(mktemp -d "${TMPDIR:-/tmp}/port-parity-XXXXXX") || stop "no temporary folder can be made"
trap 'rm -rf "$T"' EXIT

# make_readable <old|new> — makes everything in $T/work readable, and notes the kind each changed one had in
# $T/<old|new>/changed. A program may leave a file of mode 0000, and `rm` needs readable folders as well.
make_readable() {
  local path code
  : > "$T/$1/changed"
  while :; do   # behind a folder that is made readable there can be more
    # From $T and not from the working folder, which can be a closed one itself; the rest of $T is readable.
    find "$T" \( -type d ! -perm -700 -o -type f ! -perm -400 \) -print0 > "$T/closed" 2>/dev/null
    code=$?
    [ -s "$T/closed" ] || break
    while IFS= read -r -d '' path; do
      printf '.%s\0%s\0' "${path#"$T/work"}" "$(kind "$path")" >> "$T/$1/changed"
      if [ -d "$path" ]; then chmod u+rwx "$path"; else chmod u+r "$path"; fi ||
        stop "a file that the $1 command left cannot be made readable: .${path#"$T/work"}"
    done < "$T/closed"
  done
  [ "$code" -eq 0 ] || stop "the files that the $1 command left cannot be read"
}

# run <old|new> <command> <case> — leaves stdout, stderr, the exit code and the files in $T/<old|new>
run() {
  local line input=/dev/null code
  local -a arguments
  arguments=()
  while IFS= read -r line || [ -n "$line" ]; do arguments+=("$line"); done < "$3/args"
  mkdir "$T/$1" "$T/work" || stop "the folder $T cannot be written to"
  if [ -d "$3/files" ]; then cp -Rp "$3/files/." "$T/work/" || stop "the files of $3 cannot be copied"; fi
  if [ -f "$3/stdin" ]; then input="$3/stdin"; fi
  (cd "$T/work" && exec bash -c "$2"' "$@"' port-parity ${arguments[@]+"${arguments[@]}"}) \
    < "$input" > "$T/$1/stdout" 2> "$T/$1/stderr"
  code=$?
  case "$code" in
    126|127) stop "the command cannot be started (exit $code): $2: $(cat "$T/$1/stderr")" ;;
  esac
  printf '%s\n' "$code" > "$T/$1/exit code"
  make_readable "$1"
  mv "$T/work" "$T/$1/files" && (cd "$T/$1/files" && find . -print0) > "$T/$1/list" ||
    stop "the files that the $1 command left cannot be kept"
}

kind() { # <path> — the type and the mode, and where a link points
  local listed
  listed=$(ls -ld "$1") || return 1
  printf '%s' "${listed:0:10}"
  if [ -L "$1" ]; then printf ' -> %s' "$(readlink "$1")"; fi
}

kind_left() { # <old|new> <path> — the kind of a file as the command left it
  local path was
  while IFS= read -r -d '' path && IFS= read -r -d '' was; do
    if [ "$path" = "$2" ]; then printf '%s' "$was"; return 0; fi
  done < "$T/$1/changed"
  kind "$T/$1/files/$2"
}

# files_differ — prints what differs between the files that the two commands left. It runs in a subshell, so the caller
# has to stop when this does.
files_differ() {
  local path a b kind_a kind_b
  while IFS= read -r -d '' path; do
    a="$T/old/files/$path" b="$T/new/files/$path"
    if [ ! -e "$b" ] && [ ! -L "$b" ]; then
      printf '    only the old one leaves %s\n' "$path"
      continue
    fi
    kind_a=$(kind_left old "$path") && kind_b=$(kind_left new "$path") || stop "$path cannot be read"
    if [ "$kind_a" != "$kind_b" ]; then
      printf '    %s: old %s, new %s\n' "$path" "$kind_a" "$kind_b"
    elif [ -f "$a" ] && [ ! -L "$a" ]; then
      cmp -s "$a" "$b"
      case $? in
        0) ;;
        1) printf '    %s: other bytes\n' "$path" ;;
        *) stop "$path cannot be read" ;;
      esac
    fi
  done < "$T/old/list"
  while IFS= read -r -d '' path; do
    a="$T/old/files/$path"
    if [ ! -e "$a" ] && [ ! -L "$a" ]; then printf '    only the new one leaves %s\n' "$path"; fi
  done < "$T/new/list"
}

count=0 different=0
for case_folder in "$cases"/*; do
  if [ ! -d "$case_folder" ]; then
    [ -e "$case_folder" ] || break   # the pattern itself: the folder is empty
    stop "$case_folder is not a folder; every entry of $cases is a case"
  fi
  case_folder=$(CDPATH='' cd -- "$case_folder" && pwd) || stop "$case_folder cannot be read"
  name="${case_folder##*/}"
  [ -f "$case_folder/args" ] || stop "the case $name has no file args"
  for entry in "$case_folder"/*; do
    case "${entry##*/}" in
      args|stdin) if [ ! -f "$entry" ] || [ ! -r "$entry" ]; then stop "$entry is not a readable file"; fi ;;
      files) [ -d "$entry" ] || stop "$entry is not a folder" ;;
      *) stop "the case $name has an entry with an unknown name: ${entry##*/}" ;;
    esac
  done
  rm -rf "$T/old" "$T/new"
  run old "$old" "$case_folder"
  run new "$new" "$case_folder"
  count=$((count + 1)) found=no
  for what in stdout stderr "exit code"; do
    if ! cmp -s "$T/old/$what" "$T/new/$what"; then
      found=yes
      printf '%s: %s\n' "$name" "$what"
      diff -a "$T/old/$what" "$T/new/$what" | sed -n '1,20s/^/    /p'
    fi
  done
  left=$(files_differ) || exit 2
  if [ -n "$left" ]; then found=yes; printf '%s: files\n%s\n' "$name" "$left"; fi
  if [ "$found" = yes ]; then different=$((different + 1)); fi
done
[ "$count" -gt 0 ] || stop "there are no cases in $cases"
printf '%s cases, %s differ\n' "$count" "$different"
[ "$different" -eq 0 ] || exit 1
