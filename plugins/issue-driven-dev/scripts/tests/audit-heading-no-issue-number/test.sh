#!/usr/bin/env bash
# test.sh — #511: a heading a skill tells the model to write into a comment or an issue body carries no issue number.
#
# GitHub reads `#N` in a comment as that repo's issue N. A prescribed heading such as
# `### Sister Bugs Filed (mid-impl, v2.44.0+ #526)` therefore links an unrelated issue in every repo the plugin
# runs in. scan.py reads skills/*/SKILL.md, references/*.md and rules/*.md and prints one line per hit:
#   <file>:<line>: <kind>: <heading>
# A prescribed heading is an inline code span that starts with 2 to 6 `#` and a space, or a heading line inside a
# fenced block (a comment template). Two kinds of hit:
#   audit    one of the IC_R011 audit headings (references/ic-r011-checkpoint.md §4.1) followed by `#<digits>`
#   version  any prescribed heading with a parenthesis that holds a version tag and `#<digits>`
# A template heading that names an issue on purpose (`### #98 — {title}`, `## Verify Report — PR #123`) is not a hit.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
PLUGIN_ROOT="$(cd "$HERE/../../.." && pwd)"
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

cat > "$W/scan.py" <<'PY'
import glob, os, re, sys

AUDIT = ("Tangential Observations", "Sister Bugs Filed", "Closing Follow-ups Filed", "Sister Concerns Filed",
         "Linked-Context Siblings Filed", "Follow-up Findings Filed")
NUM = re.compile(r"#\d+")
SPAN = re.compile(r"`(#{2,6} [^`]*)`")
FENCE = re.compile(r"^\s*(```|~~~)")
HEAD = re.compile(r"^\s*(#{2,6} .*)$")
VERSIONED = re.compile(r"\([^()]*\bv\d[^()]*#\d+[^()]*\)|\([^()]*#\d+[^()]*\bv\d[^()]*\)")


def kind(heading):
    text = heading.lstrip("#").strip()
    if any(text.startswith(name) for name in AUDIT) and NUM.search(text):
        return "audit"
    if VERSIONED.search(text):
        return "version"
    return None


def scan(root):
    files = []
    for pat in ("skills/*/SKILL.md", "references/*.md", "rules/*.md"):
        files += glob.glob(os.path.join(root, pat))
    for path in sorted(files):
        fenced = False
        with open(path, encoding="utf-8") as fh:
            for i, line in enumerate(fh, 1):
                line = line.rstrip("\n")
                if FENCE.match(line):
                    fenced = not fenced
                    continue
                found = [m.group(1) for m in SPAN.finditer(line)]
                m = HEAD.match(line)
                if fenced and m:
                    found.append(m.group(1))
                for heading in found:
                    k = kind(heading)
                    if k:
                        print(f"{os.path.relpath(path, root)}:{i}: {k}: {heading}")


scan(sys.argv[1])
PY

# ── the scanner on a small tree: it sees what it should, and nothing else ──
mkdir -p "$W/fx/skills/a" "$W/fx/references" "$W/fx/rules"
cat > "$W/fx/skills/a/SKILL.md" <<'MD'
### Step 5.7: Sister Bug Sweep (v2.44.0+, other/repo#526)
**Audit trail target**: `### Sister Bugs Filed (mid-impl, v2.44.0+ #526)` in the comment
**Audit trail target**: `### Sister Bugs Filed (mid-impl)` in the comment (since v2.44.0, #511)
加 `### Pre-flight scan (v2.54+ #11)` section
```markdown
### Tangential Observations (filed mid-plan, v2.42.0+ #524)
### Tangential Observations (filed mid-plan)
### #98 — {issue 98 title}
## Verify Report — PR #123
```
MD
cat > "$W/fx/references/r.md" <<'MD'
| `/idd-close` | `### Closing Follow-ups Filed #527` | Closing summary comment |
| `/idd-close` | `### Closing Follow-ups Filed` | v2.45.0 | Closing summary comment |
MD
cat > "$W/fx/rules/x.md" <<'MD'
- `/idd-edit comment:NNN --replace --section "### Sister Concerns Filed" --body "..."`
- prose that names #12 and v2.0 (#13) outside any heading
MD
python3 "$W/scan.py" "$W/fx" > "$W/fx.out"
assert_eq "fixture: four headings are reported" "4" "$(wc -l < "$W/fx.out" | tr -d ' ')"
assert_output_grep "fixture: an audit heading in an inline code span" 'skills/a/SKILL.md:2: audit: ### Sister Bugs Filed (mid-impl, v2.44.0+ #526)' "$W/fx.out"
assert_output_grep "fixture: a heading with a version tag and a number" 'skills/a/SKILL.md:4: version: ### Pre-flight scan (v2.54+ #11)' "$W/fx.out"
assert_output_grep "fixture: an audit heading in a comment template" 'skills/a/SKILL.md:6: audit: ### Tangential Observations (filed mid-plan, v2.42.0+ #524)' "$W/fx.out"
assert_output_grep "fixture: an audit heading with a bare number, in a table" 'references/r.md:1: audit: ### Closing Follow-ups Filed #527' "$W/fx.out"
refute_output_grep "fixture: the skill's own step heading is not a prescribed heading" 'Step 5.7' "$W/fx.out"
refute_output_grep "fixture: a note after the code span is not part of the heading" 'SKILL.md:3:' "$W/fx.out"
refute_output_grep "fixture: a template heading that names an issue on purpose is left alone" '#98' "$W/fx.out"
refute_output_grep "fixture: a PR number in a template heading is left alone" 'PR #123' "$W/fx.out"
refute_output_grep "fixture: a heading without a number is not reported" 'rules/x.md' "$W/fx.out"

# ── the plugin ──
python3 "$W/scan.py" "$PLUGIN_ROOT" > "$W/real.out"
assert_eq "no prescribed heading in skills, references or rules carries an issue number: $(tr '\n' ' ' < "$W/real.out")" "0" "$(wc -l < "$W/real.out" | tr -d ' ')"

# The eight canonical headings are still in the §4.1 table, in the form written into comments.
IC="$PLUGIN_ROOT/references/ic-r011-checkpoint.md"
for h in 'Tangential Observations (filed mid-plan)' 'Sister Bugs Filed (mid-impl)' 'Closing Follow-ups Filed' \
         'Sister Concerns Filed (mid-diagnose)' 'Linked-Context Siblings Filed' 'Follow-up Findings Filed' \
         'Tangential Observations (post-discuss)' 'Tangential Observations (post-propose)'; do
  assert_output_grep "§4.1 lists: $h" "| \`### $h\` |" "$IC"
done

# Each skill names the same heading as the table.
assert_output_grep "idd-plan: template heading" '### Tangential Observations (filed mid-plan)' "$PLUGIN_ROOT/skills/idd-plan/SKILL.md"
assert_output_grep "idd-implement: audit trail target" '`### Sister Bugs Filed (mid-impl)`' "$PLUGIN_ROOT/skills/idd-implement/SKILL.md"
assert_output_grep "idd-close: audit trail target" '`### Closing Follow-ups Filed`' "$PLUGIN_ROOT/skills/idd-close/SKILL.md"
assert_output_grep "idd-diagnose: audit trail target" '`### Sister Concerns Filed (mid-diagnose)`' "$PLUGIN_ROOT/skills/idd-diagnose/SKILL.md"
assert_output_grep "idd-issue: audit trail target" '`### Linked-Context Siblings Filed`' "$PLUGIN_ROOT/skills/idd-issue/SKILL.md"
assert_output_grep "idd-verify: audit trail target" '`### Follow-up Findings Filed`' "$PLUGIN_ROOT/skills/idd-verify/SKILL.md"

# idd-verify collects these sections by the leading words of the heading, so the shorter headings are still read
# and so are comments posted with the older, longer ones.
assert_output_grep "idd-verify still matches the sections by name" "EW_SECTIONS='Sister Bugs Filed|Sister Concerns Filed|Follow-up Findings Filed|Closing Follow-ups Filed|Tangential Observations|Linked-Context Siblings Filed'" "$PLUGIN_ROOT/skills/idd-verify/SKILL.md"

print_summary "audit-heading-no-issue-number (#511)"
