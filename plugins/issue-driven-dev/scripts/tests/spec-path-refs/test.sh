#!/usr/bin/env bash
# spec-path-refs suite (#428) — a path `openspec/specs/<capability>/spec.md`
# written in a skill, a reference, a rule or docs/ names a file that exists.
#
# idd-clarify's SKILL.md sent readers to `openspec/specs/idd-clarify-skill/spec.md`
# (the name of the Spectra change) while the spec lives in
# `openspec/specs/idd-clarify/`. Nothing checked the path, so it stayed wrong
# from the day the change was archived.
#
# The same for the folder of a Spectra change, `openspec/changes/<change>/…`, in the files of the plugin (#952): a
# change that is archived moves to `openspec/changes/archive/<date>-<change>/`, and a pointer to it has to follow.
# Names with a placeholder (`<name>`, `*`) are not paths, and CHANGELOG.md tells what was true at the time.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
ROOT="$(cd "$PLUGIN/../.." && pwd)"

dangling() { # dirs… — one line `file:line path` for every named spec path that is not a file under $ROOT
  local found rc
  found=$(grep -rno --include='*.md' 'openspec/specs/[A-Za-z0-9_-]*/spec\.md' "$@" 2>&1); rc=$?
  # grep's 2 is a read error, not "nothing found": a scan that could not read is not a clean result
  [ "$rc" -le 1 ] || { printf 'the scan could not read (grep exit %s): %s\n' "$rc" "$found"; return; }
  [ -n "$found" ] || return 0
  printf '%s\n' "$found" | while IFS=: read -r file line path; do
    [ -f "$ROOT/$path" ] || printf '%s:%s %s\n' "${file#"$ROOT"/}" "$line" "$path"
  done
}

dangling_changes() { # dirs… — the same for the folder of a change
  local found rc
  found=$(grep -rnoE --include='*.md' --include='*.sh' --include='*.py' --exclude=CHANGELOG.md --exclude-dir=tests 'openspec/changes/[A-Za-z0-9_./<*-]+' "$@" 2>&1); rc=$?
  [ "$rc" -le 1 ] || { printf 'the scan could not read (grep exit %s): %s\n' "$rc" "$found"; return; }
  [ -n "$found" ] || return 0
  printf '%s\n' "$found" | grep -v '[<*]' | while IFS=: read -r file line path; do
    [ -e "$ROOT/${path%.}" ] || printf '%s:%s %s\n' "${file#"$ROOT"/}" "$line" "$path"
  done
}

echo "spec-path-refs: the check itself"
W=$(mktemp -d "${TMPDIR:-/tmp}/idd-spr.XXXXXX") || { echo "spec-path-refs: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$W"' EXIT
printf 'see `openspec/specs/no-such-capability-x/spec.md` and openspec/specs/idd-clarify/spec.md\n' > "$W/a.md"
assert_eq "a path to a spec that does not exist is reported, an existing one is not" \
  "no-such-capability-x" "$(dangling "$W" | sed -n 's#.*openspec/specs/\(.*\)/spec\.md$#\1#p')"
assert_file_exists "the repository has the spec the control line names" "$ROOT/openspec/specs/idd-clarify/spec.md"
mkdir "$W/changes" && printf '%s\n' 'openspec/changes/no-such-change/design.md' 'openspec/changes/<name>/tasks.md, openspec/changes/archive/.' > "$W/changes/a.sh"
assert_eq "a folder of a change that does not exist is reported, a placeholder and the archive are not" \
  "openspec/changes/no-such-change/design.md" "$(dangling_changes "$W/changes" | sed 's/.* //')"
mkdir "$W/locked" && printf 'openspec/specs/idd-clarify/spec.md\n' > "$W/locked/a.md" && chmod 000 "$W/locked/a.md"
if [ -r "$W/locked/a.md" ]; then   # root reads it anyway: there is no unreadable file to test with
  echo "  - skipped: a file this account cannot read (the account reads every file)"
else
  assert_true "a scan that cannot read a file is reported, not read as no dangling path" "[ -n \"\$(dangling '$W/locked')\" ]"
fi
chmod 600 "$W/locked/a.md"

echo "spec-path-refs: the documents"
SEEN=$(grep -rho --include='*.md' 'openspec/specs/[A-Za-z0-9_-]*/spec\.md' "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN/rules" "$ROOT/.claude/rules" "$ROOT/docs" 2>/dev/null | wc -l | tr -d ' ')
assert_true "the scan finds spec paths to check (found $SEEN)" "[ \"$SEEN\" -ge 5 ]"
assert_eq "skills: every named spec path exists"            "" "$(dangling "$PLUGIN/skills")"
assert_eq "references: every named spec path exists"        "" "$(dangling "$PLUGIN/references")"
assert_eq "plugin rules: every named spec path exists"      "" "$(dangling "$PLUGIN/rules")"
assert_eq "repository rules: every named spec path exists"  "" "$(dangling "$ROOT/.claude/rules")"
assert_eq "docs: every named spec path exists"              "" "$(dangling "$ROOT/docs")"
assert_eq "the plugin: every named folder of a change exists" "" "$(dangling_changes "$PLUGIN")"
CL="$PLUGIN/skills/idd-clarify/SKILL.md"
refute_output_grep "idd-clarify no longer names the change as the spec" 'idd-clarify-skill' "$CL"

print_summary spec-path-refs
