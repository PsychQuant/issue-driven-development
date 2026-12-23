#!/usr/bin/env bash
# version-under-test.sh — which version of a program that moved to Swift a suite runs (#744).
#
# A suite runs the Python program. With IDD_TEST_BIN=<path of an idd executable> it runs the subcommand of that
# executable, with the same assertions:
#
#   . "$PLUGIN/scripts/lib/version-under-test.sh"
#   RUN_ROOT="$(plugin_under_test "$PLUGIN" "$WORK")" || exit 1
#   SC="$RUN_ROOT/scripts/spec-change.py"
#
# RUN_ROOT is the plugin itself, or a stand-in in the suite's own temporary folder: links to everything in the plugin,
# and in place of each program that moved a file of the same name that runs the executable. So a block of a SKILL.md
# that the suite runs with CLAUDE_PLUGIN_ROOT="$RUN_ROOT" gets the same version. What a suite reads as text, it reads
# from the plugin.
#
# The executable is named, not looked up with scripts/idd: that one runs the released version, not the one under test.

# The programs that moved, a closed list. The subcommand has the name of the file.
moved_programs="spec-change.py"

plugin_under_test() { # <plugin root> <folder of the suite> → the root to run from
  local plugin="$1" root="$2/plugin-under-test" bin="${IDD_TEST_BIN:-}" item program
  if [ -z "$bin" ]; then printf '%s\n' "$plugin"; return 0; fi
  case "$bin" in /*) ;; *) echo "IDD_TEST_BIN must be an absolute path: $bin" >&2; return 1 ;; esac
  if ! "$bin" version >&2; then echo "IDD_TEST_BIN is not an idd executable: $bin" >&2; return 1; fi
  mkdir -p "$root/scripts" || return 1
  for item in "$plugin"/* "$plugin"/scripts/*; do
    case "$item" in "$plugin/scripts") continue ;; esac
    ln -s "$item" "$root/${item#"$plugin"/}" || return 1
  done
  for program in $moved_programs; do
    rm "$root/scripts/$program" || return 1
    printf 'import os, sys\nos.execv("%s", ["idd", "%s"] + sys.argv[1:])\n' "$bin" "${program%.py}" \
      > "$root/scripts/$program" || return 1
  done
  printf '%s\n' "$root"
}
