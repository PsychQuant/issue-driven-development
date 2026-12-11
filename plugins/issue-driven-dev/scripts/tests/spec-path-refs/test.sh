#!/usr/bin/env bash
# spec-path-refs suite (#428) — a path `openspec/specs/<capability>/spec.md`
# written in a skill, a reference, a rule or docs/ names a file that exists.
#
# idd-clarify's SKILL.md sent readers to `openspec/specs/idd-clarify-skill/spec.md`
# (the name of the Spectra change) while the spec lives in
# `openspec/specs/idd-clarify/`. Nothing checked the path, so it stayed wrong
# from the day the change was archived.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
ROOT="$(cd "$PLUGIN/../.." && pwd)"

dangling() { # dirs… — one line `file:line path` for every named spec path that is not a file under $ROOT
  grep -rno --include='*.md' 'openspec/specs/[A-Za-z0-9_-]*/spec\.md' "$@" 2>/dev/null \
    | while IFS=: read -r file line path; do
        [ -f "$ROOT/$path" ] || printf '%s:%s %s\n' "${file#"$ROOT"/}" "$line" "$path"
      done
}

echo "spec-path-refs: the check itself"
W=$(mktemp -d "${TMPDIR:-/tmp}/idd-spr.XXXXXX"); trap 'rm -rf "$W"' EXIT
printf 'see `openspec/specs/no-such-capability-x/spec.md` and openspec/specs/idd-clarify/spec.md\n' > "$W/a.md"
assert_eq "a path to a spec that does not exist is reported, an existing one is not" \
  "no-such-capability-x" "$(dangling "$W" | sed -n 's#.*openspec/specs/\(.*\)/spec\.md$#\1#p')"
assert_file_exists "the repository has the spec the control line names" "$ROOT/openspec/specs/idd-clarify/spec.md"

echo "spec-path-refs: the documents"
SEEN=$(grep -rho --include='*.md' 'openspec/specs/[A-Za-z0-9_-]*/spec\.md' "$PLUGIN/skills" "$PLUGIN/references" "$PLUGIN/rules" "$ROOT/.claude/rules" "$ROOT/docs" 2>/dev/null | wc -l | tr -d ' ')
assert_true "the scan finds spec paths to check (found $SEEN)" "[ \"$SEEN\" -ge 5 ]"
assert_eq "skills: every named spec path exists"            "" "$(dangling "$PLUGIN/skills")"
assert_eq "references: every named spec path exists"        "" "$(dangling "$PLUGIN/references")"
assert_eq "plugin rules: every named spec path exists"      "" "$(dangling "$PLUGIN/rules")"
assert_eq "repository rules: every named spec path exists"  "" "$(dangling "$ROOT/.claude/rules")"
assert_eq "docs: every named spec path exists"              "" "$(dangling "$ROOT/docs")"
CL="$PLUGIN/skills/idd-clarify/SKILL.md"
refute_output_grep "idd-clarify no longer names the change as the spec" 'idd-clarify-skill' "$CL"

print_summary spec-path-refs
