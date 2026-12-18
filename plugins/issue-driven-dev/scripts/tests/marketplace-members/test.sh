#!/usr/bin/env bash
# Test: scripts/marketplace-members.py — the marketplace half of idd-close Step 6.5 (#549, #574).
#
# WHY THIS EXISTS
#
# Step 6.5 decided "is this repository a plugin of some marketplace" with a jq
# filter that kept only entries whose `source` is a string. An entry with an
# object source (`git-subdir`, `github`, `url`) was dropped before it was
# looked at, so a plugin published that way got `not a distribution repo` in
# its closing comment: the check had not judged the entry, and wrote that it
# had judged it and found nothing (#549). The filter was written out four
# times (two functions in the skill, the same two in the reference, one in
# scripts/lib) and no suite ran the marketplace half of any copy.
#
# There is one implementation now, this script. The suite runs it on fixture
# repositories and checks every line it prints.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup

SCRIPT="$PLUGIN/scripts/marketplace-members.py"
W="$(git_fixture_mktemp)" || exit 1
TAB="$(printf '\t')"

# The walk upwards stops at HOME: with HOME at the fixture directory, a
# marketplace.json above the temporary directory is never read.
scan() { HOME="$W" python3 -I "$SCRIPT" scan "$@"; }
rows() { # key — the second column of the rows with that key, from $OUT
  printf '%s\n' "$OUT" | awk -F'\t' -v k="$1" '$1 == k { print $2 }'
}
row3() { # key — "name (reason)" of the three-column rows with that key
  printf '%s\n' "$OUT" | awk -F'\t' -v k="$1" '$1 == k { print $2 " (" $3 ")" }'
}

manifest() { # directory, plugins JSON (the array)
  mkdir -p "$1/.claude-plugin"
  printf '{"name":"m","plugins":%s}\n' "$2" > "$1/.claude-plugin/marketplace.json"
}

repo() { # directory [origin URL] — a git repository with one commit
  git_fixture_init "$1" -b main
  git -C "$1" commit -q --allow-empty -m init
  [ -z "${2:-}" ] || git -C "$1" remote add origin "$2"
}

# ── string sources: what worked before still works ──────────────────────────
# spec-example: distribution-detection / path sources
repo "$W/host" "https://github.com/acme/host.git"
mkdir -p "$W/host/plugins/alpha" "$W/host/plugins/beta" "$W/host/plugins/beta-extra"
manifest "$W/host" '[
  {"name":"alpha","source":"./plugins/alpha"},
  {"name":"beta","source":"./plugins/beta"},
  {"name":"beta-extra","source":"./plugins/beta-extra"},
  {"name":"gone","source":"./plugins/not-there"}
]'

OUT=$(scan --repo-root "$W/host" --cwd "$W/host"); RC=$?
assert_exit "host: exit status 0" 0 "$RC"
assert_eq "host: verdict member" "member" "$(rows verdict)"
assert_eq "host: every plugin inside the repository, in manifest order" "alpha
beta
beta-extra" "$(rows candidate)"
assert_eq "host: nothing unjudged" "" "$(rows unjudged)"

OUT=$(scan --repo-root "$W/host" --cwd "$W/host/plugins/beta")
assert_eq "host, cwd in beta: beta first" "beta
alpha
beta-extra" "$(rows candidate)"
OUT=$(scan --repo-root "$W/host" --cwd "$W/host/plugins/beta-extra")
assert_eq "host, cwd in beta-extra: beta-extra first (a name that begins with another is not inside it)" \
  "beta-extra" "$(rows candidate | head -1)"

# a plugin repository below a marketplace directory that lists it by path
mkdir -p "$W/byPath"
repo "$W/byPath/tool" "https://github.com/acme/tool.git"
manifest "$W/byPath" '[{"name":"tool","source":"./tool"},{"name":"sibling","source":"./sibling"}]'
mkdir -p "$W/byPath/sibling"
OUT=$(scan --repo-root "$W/byPath/tool")
assert_eq "path source to the repository itself: member" "member" "$(rows verdict)"
assert_eq "path source to the repository itself: its name only" "tool" "$(rows candidate)"

# no marketplace.json anywhere up to HOME
repo "$W/plain"
OUT=$(scan --repo-root "$W/plain"); RC=$?
assert_exit "no marketplace: exit status 0" 0 "$RC"
assert_eq "no marketplace: verdict none" "none" "$(rows verdict)"
assert_eq "no marketplace: the audit text is the old one" "not a distribution repo (skipped)" "$(rows detected)"
assert_eq "no marketplace: no note" "" "$(rows note)"

# ── object sources ──────────────────────────────────────────────────────────
# One marketplace directory per case, the repository being closed below it.
N=0
object_case() { # origin URL (or -), plugins JSON → OUT
  N=$((N + 1))
  local d="$W/obj$N"
  mkdir -p "$d"
  if [ "$1" = - ]; then repo "$d/tool"; else repo "$d/tool" "$1"; fi
  manifest "$d" "$2"
  OUT=$(scan --repo-root "$d/tool"); RC=$?
}

# spec-example: distribution-detection / object sources that name this repository
# the reported case: git-subdir with a full URL, next to an entry for another repository
object_case "https://github.com/MacDesk/dropbox-fix.git" '[
  {"name":"dropbox-fix","source":{"source":"git-subdir","url":"https://github.com/MacDesk/dropbox-fix.git","path":"plugin"}},
  {"name":"other","source":{"source":"git-subdir","url":"https://github.com/MacDesk/other.git","path":"plugin"}}
]'
assert_eq "git-subdir URL equal to origin: member" "member" "$(rows verdict)"
assert_eq "git-subdir URL equal to origin: the entry's name, and only that one" "dropbox-fix" "$(rows candidate)"
assert_eq "an entry that names another repository is judged, not listed" "" "$(rows unjudged)"

while IFS='|' read -r label origin source; do
  [ -n "$label" ] || continue
  object_case "$origin" "[{\"name\":\"p\",\"source\":$source}]"
  assert_eq "$label: member" "member${TAB}p" "$(rows verdict)${TAB}$(rows candidate)"
done <<'EOF'
github, same repository|https://github.com/acme/tool.git|{"source":"github","repo":"acme/tool"}
github, letter case differs|https://github.com/Acme/Tool|{"source":"github","repo":"acme/tool"}
github, origin over ssh|git@github.com:acme/tool.git|{"source":"github","repo":"acme/tool","ref":"main"}
url, https without .git|https://github.com/acme/tool.git|{"source":"url","url":"https://github.com/acme/tool"}
url, ssh form against https origin|https://github.com/acme/tool|{"source":"url","url":"git@github.com:acme/tool.git"}
url, another host on both sides|https://gitlab.example.com/acme/tool.git|{"source":"url","url":"https://gitlab.example.com/acme/tool.git"}
git-subdir, owner/repo shorthand|https://github.com/acme/tool.git|{"source":"git-subdir","url":"acme/tool","path":"plugin"}
git-subdir, ssh URL|ssh://git@github.com/acme/tool.git|{"source":"git-subdir","url":"https://github.com/acme/tool.git","path":"p"}
EOF

# spec-example: distribution-detection / object sources that name another repository
while IFS='|' read -r label origin source; do
  [ -n "$label" ] || continue
  object_case "$origin" "[{\"name\":\"p\",\"source\":$source}]"
  assert_eq "$label: none, nothing unjudged" "none${TAB}${TAB}" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows unjudged)"
  assert_eq "$label: the audit text is the old one" "not a distribution repo (skipped)" "$(rows detected)"
done <<'EOF'
github, another repository|https://github.com/acme/tool.git|{"source":"github","repo":"acme/other"}
github, another owner|https://github.com/acme/tool.git|{"source":"github","repo":"else/tool"}
url, same path on another host|https://github.com/acme/tool.git|{"source":"url","url":"https://gitlab.example.com/acme/tool.git"}
git-subdir, a longer name that begins the same|https://github.com/acme/tool.git|{"source":"git-subdir","url":"acme/tool-extra","path":"p"}
EOF

# spec-example: distribution-detection / entries that are not judged
while IFS='|' read -r label origin source reason; do
  [ -n "$label" ] || continue
  object_case "$origin" "[{\"name\":\"p\",\"source\":$source}]"
  assert_eq "$label: verdict undetermined, no candidate" "undetermined${TAB}" "$(rows verdict)${TAB}$(rows candidate)"
  assert_eq "$label: the entry and the reason" "p ($reason)" "$(row3 unjudged)"
  assert_eq "$label: the audit text does not say 'not a distribution repo'" \
    "not determined: 1 marketplace entry could not be judged (skipped)" "$(rows detected)"
  assert_eq "$label: the note names the entry" "**Marketplace entries not judged**: p ($reason)" "$(rows note)"
done <<'EOF'
npm|https://github.com/acme/tool.git|{"source":"npm","package":"@acme/tool"}|source type npm names no repository to compare
archive|https://github.com/acme/tool.git|{"source":"archive","url":"https://example.com/acme/tool.zip"}|source type archive names no repository to compare
command|https://github.com/acme/tool.git|{"source":"command","command":"make plugin"}|source type command names no repository to compare
a type this check does not know|https://github.com/acme/tool.git|{"source":"svn","url":"https://github.com/acme/tool.git"}|source type svn is not a known type
the old guess at an object form|https://github.com/acme/tool.git|{"git":"https://github.com/acme/tool.git"}|source has no type
a type that is not a word|https://github.com/acme/tool.git|{"source":"a b\tc"}|source has no type
github without repo|https://github.com/acme/tool.git|{"source":"github"}|its repo could not be read as a repository
github with a URL in repo|https://github.com/acme/tool.git|{"source":"github","repo":"https://github.com/acme/tool"}|its repo could not be read as a repository
url with the shorthand|https://github.com/acme/tool.git|{"source":"url","url":"acme/tool"}|its url could not be read as a repository
url with a file URL|https://github.com/acme/tool.git|{"source":"url","url":"file:///srv/git/tool.git"}|its url could not be read as a repository
git-subdir with three path parts|https://github.com/acme/tool.git|{"source":"git-subdir","url":"https://github.com/acme/tool/extra","path":"p"}|its url could not be read as a repository
no origin|-|{"source":"github","repo":"acme/tool"}|the origin of this repository could not be read
an origin that is a local path|/srv/git/tool.git|{"source":"github","repo":"acme/tool"}|the origin of this repository could not be read
source is a number|https://github.com/acme/tool.git|7|source is neither a path nor an object
EOF

# a credential in a URL is never printed
object_case "https://github.com/acme/tool.git" \
  '[{"name":"p","source":{"source":"url","url":"https://user:s3cret@example.com/a/b/c/d"}}]'
refute_grep "an unreadable URL is not echoed" "s3cret" "$OUT"

# an entry without a usable name is still listed, by its position
object_case "https://github.com/acme/tool.git" '[{"source":{"source":"npm","package":"x"}},{"name":"q","source":{"source":"npm","package":"y"}}]'
assert_eq "unnamed entry: listed by position" "entry 1 (source type npm names no repository to compare)
q (source type npm names no repository to compare)" "$(row3 unjudged)"
assert_eq "two unjudged entries: plural, one note" \
  "not determined: 2 marketplace entries could not be judged (skipped)" "$(rows detected)"
assert_eq "two unjudged entries: one note line" "1" "$(rows note | grep -c .)"

# a member next to an entry that is not judged: member, and the note stays
object_case "https://github.com/acme/tool.git" '[
  {"name":"p","source":{"source":"github","repo":"acme/tool"}},
  {"name":"q","source":{"source":"npm","package":"y"}}
]'
assert_eq "member beside an unjudged entry: member" "member${TAB}p" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "member beside an unjudged entry: the note is still written" \
  "**Marketplace entries not judged**: q (source type npm names no repository to compare)" "$(rows note)"
assert_eq "member: no text for the n/a line" "" "$(rows detected)"

# spec-example: distribution-detection / a marketplace file that cannot be read
mkdir -p "$W/badjson"; repo "$W/badjson/tool" "https://github.com/acme/tool.git"
mkdir -p "$W/badjson/.claude-plugin"
printf '{"plugins":[{"name":"tool","source":"./tool"},]}\n' > "$W/badjson/.claude-plugin/marketplace.json"
OUT=$(scan --repo-root "$W/badjson/tool"); RC=$?
assert_exit "invalid JSON: exit status 0" 0 "$RC"
assert_eq "invalid JSON: undetermined" "undetermined" "$(rows verdict)"
assert_eq "invalid JSON: named as the file" "marketplace.json (not valid JSON)" "$(row3 unjudged)"

mkdir -p "$W/notlist"; repo "$W/notlist/tool" "https://github.com/acme/tool.git"
mkdir -p "$W/notlist/.claude-plugin"
printf '{"plugins":{"tool":"./tool"}}\n' > "$W/notlist/.claude-plugin/marketplace.json"
OUT=$(scan --repo-root "$W/notlist/tool")
assert_eq "plugins is not a list: undetermined" "undetermined${TAB}marketplace.json (plugins is not a list)" \
  "$(rows verdict)${TAB}$(row3 unjudged)"

# the walk goes on past a marketplace that does not list the repository
mkdir -p "$W/outer/inner"; repo "$W/outer/inner/tool" "https://github.com/acme/tool.git"
manifest "$W/outer/inner" '[{"name":"x","source":{"source":"github","repo":"acme/x"}}]'
manifest "$W/outer" '[{"name":"tool","source":{"source":"github","repo":"acme/tool"}}]'
OUT=$(scan --repo-root "$W/outer/inner/tool")
assert_eq "an outer marketplace lists it: member" "member${TAB}tool" "$(rows verdict)${TAB}$(rows candidate)"

# names that cannot go into a command line are not candidates
object_case "https://github.com/acme/tool.git" '[{"name":"bad\nname","source":{"source":"github","repo":"acme/tool"}}]'
assert_eq "a name with a control character: not a candidate, listed by position" \
  "undetermined${TAB}${TAB}entry 1 (its name has a control character)" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(row3 unjudged)"

# ── the Step 6.5 block of idd-close, as written ─────────────────────────────
# spec-example: distribution-detection / the audit line of idd-close Step 6.5
SKILL="$PLUGIN/skills/idd-close/SKILL.md"
awk '
  /^# <<< distribution-detection[[:space:]]*$/ { exit }
  inblk { print }
  /^# >>> distribution-detection[[:space:]]*$/ { inblk = 1 }
' "$SKILL" > "$W/block.sh"
require "the Step 6.5 block is between its markers" grep -q '^infer_distribution_type() {' "$W/block.sh"
require "the block calls the one implementation" grep -qF 'scripts/marketplace-members.py" scan' "$W/block.sh"
refute_output_grep "the block has no string-only filter left" 'select(type == "string")' "$W/block.sh"
refute_output_grep "the block has no jq read of marketplace.json left" '.plugins[]' "$W/block.sh"
printf '%s\n' 'printf "TYPE=%s\nNAME=%s\n" "$DISTRIBUTION_TYPE" "$PLUGIN_NAME"' >> "$W/block.sh"

# A stand-in for gh, first on PATH.
mkdir -p "$W/stub"
cat > "$W/stub/gh" <<'STUB'
#!/bin/sh
# the closing comment: read → "BODY"; PATCH → the JSON payload is kept
case " $* " in
  *" PATCH "*)
    while [ "$#" -gt 0 ]; do
      if [ "$1" = --input ]; then cp "$2" "$GH_PATCHED"; fi
      shift
    done ;;
  *) printf 'BODY' ;;
esac
STUB
/bin/chmod u+x "$W/stub/gh"

SHELLS=("$BASH")
if command -v zsh >/dev/null 2>&1; then SHELLS+=("$(command -v zsh)"); fi

step65() { # shell, repository directory, [VAR=value …] → OUT (TYPE=/NAME= lines), BODY (the patched comment, or empty)
  local shell="$1" dir="$2" norc=""; shift 2
  # zsh -f: the user's startup files are not read (one of them can put the real gh in front of the stand-in)
  case "$shell" in */zsh) norc=-f ;; esac
  rm -f "$W/patched.json"
  OUT=$(cd "$dir" && env HOME="$W" PATH="$W/stub:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" GITHUB_REPO=acme/tool \
        CLOSING_COMMENT_ID=77 NUMBER=42 GH_PATCHED="$W/patched.json" "$@" "$shell" $norc "$W/block.sh" 2>"$W/block.err")
  BODY=""
  if [ -f "$W/patched.json" ]; then
    BODY=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["body"])' "$W/patched.json")
  fi
}

# fixtures for the block
mkdir -p "$W/e2e-member"; repo "$W/e2e-member/tool" "https://github.com/MacDesk/dropbox-fix.git"
manifest "$W/e2e-member" '[
  {"name":"dropbox-fix","source":{"source":"git-subdir","url":"https://github.com/MacDesk/dropbox-fix.git","path":"plugin"}},
  {"name":"pkg","source":{"source":"npm","package":"@acme/pkg"}}
]'
mkdir -p "$W/e2e-npm"; repo "$W/e2e-npm/tool" "https://github.com/acme/tool.git"
manifest "$W/e2e-npm" '[{"name":"pkg","source":{"source":"npm","package":"@acme/pkg"}}]'
mkdir -p "$W/e2e-mcp"; repo "$W/e2e-mcp/tool" "https://github.com/acme/tool.git"
manifest "$W/e2e-mcp" '[{"name":"tool","source":{"source":"github","repo":"acme/tool"}}]'
mkdir -p "$W/e2e-mcp/tool/bin"
printf '#!/bin/sh\ngh release download v1 --repo acme/tool\n' > "$W/e2e-mcp/tool/bin/tool-mcp-wrapper.sh"
mkdir -p "$W/empty-plugin-root"
NOTE_NPM='- **Marketplace entries not judged**: pkg (source type npm names no repository to compare)'

for shell in "${SHELLS[@]}"; do
  sh_name="${shell##*/}"

  # the reported case: a git-subdir entry that is this repository
  step65 "$shell" "$W/e2e-member/tool"
  assert_eq "$sh_name: git-subdir member → plugin, with the entry's name" "TYPE=plugin
NAME=dropbox-fix" "$OUT"
  assert_eq "$sh_name: git-subdir member → the block leaves the audit to the prompt" "" "$BODY"

  # with the prompt switched off, the audit carries the note about the other entry
  step65 "$shell" "$W/e2e-member/tool" IDD_DISTRIBUTION_SYNC_PROMPT=false
  assert_grep "$sh_name: prompt off → Detected: plugin" "- **Detected**: plugin" "$BODY"
  assert_grep "$sh_name: prompt off → the unjudged entry is on record" "$NOTE_NPM" "$BODY"

  # an entry that is not judged, and no member
  step65 "$shell" "$W/e2e-npm/tool"
  assert_eq "$sh_name: unjudged only → n/a" "TYPE=n/a
NAME=" "$OUT"
  assert_grep "$sh_name: unjudged only → not determined" \
    "- **Detected**: not determined: 1 marketplace entry could not be judged (skipped)" "$BODY"
  assert_grep "$sh_name: unjudged only → the entry is named" "$NOTE_NPM" "$BODY"
  refute_grep "$sh_name: unjudged only → never 'not a distribution repo'" "not a distribution repo" "$BODY"
  assert_eq "$sh_name: unjudged only → the comment keeps what it had, and the lines are in order" \
    "BODY|### Distribution Sync|- **Detected**|- **Marketplace entries not judged**|- **At**" \
    "$(printf '%s\n' "$BODY" | awk 'NF { sub(/: .*/, ""); printf "%s%s", sep, $(0); sep = "|" }')"

  # no marketplace at all: the old text
  step65 "$shell" "$W/plain"
  assert_eq "$sh_name: no marketplace → n/a" "TYPE=n/a
NAME=" "$OUT"
  assert_grep "$sh_name: no marketplace → not a distribution repo" \
    "- **Detected**: not a distribution repo (skipped)" "$BODY"
  refute_grep "$sh_name: no marketplace → no note" "not judged" "$BODY"

  # the scan cannot run: not "not a distribution repo"
  step65 "$shell" "$W/e2e-member/tool" CLAUDE_PLUGIN_ROOT="$W/empty-plugin-root"
  assert_eq "$sh_name: the scan did not run → n/a" "TYPE=n/a
NAME=" "$OUT"
  assert_grep "$sh_name: the scan did not run → not determined" \
    "- **Detected**: not determined: the marketplace check gave no answer (skipped)" "$BODY"
  refute_grep "$sh_name: the scan did not run → never 'not a distribution repo'" "not a distribution repo" "$BODY"

  # a member with a wrapper: the wrapper half is as before
  step65 "$shell" "$W/e2e-mcp/tool"
  assert_eq "$sh_name: github member with an MCP wrapper → plugin+mcp" "TYPE=plugin+mcp
NAME=tool" "$OUT"

  # several plugins in a host: every candidate, the first one as the name
  step65 "$shell" "$W/host"
  assert_eq "$sh_name: host → plugin, first candidate" "TYPE=plugin
NAME=alpha" "$OUT"
done

# ── usage ───────────────────────────────────────────────────────────────────
OUT=$(scan 2>/dev/null); assert_exit "no --repo-root: exit status 2" 2 "$?"
assert_eq "no --repo-root: nothing on stdout" "" "$OUT"
OUT=$(scan --repo-root "$W/no-such-directory" 2>/dev/null); assert_exit "a repository root that is not a directory: exit status 2" 2 "$?"
assert_eq "not a directory: nothing on stdout" "" "$OUT"

print_summary "marketplace-members"
exit $?
