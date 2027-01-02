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
assert_eq "host: the entry whose path names no directory is not judged (#815), the others are" \
  "gone (its path names no directory in the marketplace)" "$(row3 unjudged)"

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

# ── bare names under metadata.pluginRoot (#815) ─────────────────────────────
# spec-example: distribution-detection / bare names under pluginRoot
# Claude Code reads a source without a `/` under metadata.pluginRoot when the marketplace sets one.
rooted() { # directory, metadata JSON, plugins JSON
  mkdir -p "$1/.claude-plugin"
  printf '{"name":"m","metadata":%s,"plugins":%s}\n' "$2" "$3" > "$1/.claude-plugin/marketplace.json"
}
repo "$W/bare" "https://github.com/acme/bare.git"
mkdir -p "$W/bare/plugins/formatter" "$W/bare/plugins/linter" "$W/bare/tools/extra" "$W/bare/legacy"
rooted "$W/bare" '{"pluginRoot":"./plugins"}' '[
  {"name":"formatter","source":"formatter"},
  {"name":"linter","source":"./plugins/linter"},
  {"name":"extra","source":"./tools/extra"},
  {"name":"legacy","source":"legacy"}
]'
OUT=$(scan --repo-root "$W/bare" --cwd "$W/bare")
assert_eq "pluginRoot: a bare name is read under it, a ./ path from the marketplace root, and a bare name found only at the root still counts" \
  "member${TAB}formatter
linter
extra
legacy" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "pluginRoot: nothing unjudged" "" "$(rows unjudged)"
OUT=$(scan --repo-root "$W/bare" --cwd "$W/bare/plugins/formatter")
assert_eq "pluginRoot: cwd inside the bare-name plugin puts it first" "formatter" "$(rows candidate | head -1)"

# the reported case: the bare name is the only entry for the repository
repo "$W/bare1" "https://github.com/acme/bare1.git"
mkdir -p "$W/bare1/plugins/formatter"
rooted "$W/bare1" '{"pluginRoot":"plugins"}' '[{"name":"formatter","source":"formatter"}]'
OUT=$(scan --repo-root "$W/bare1")
assert_eq "pluginRoot without ./ and one bare name: member" "member${TAB}formatter" "$(rows verdict)${TAB}$(rows candidate)"

# a directory of the same name at the marketplace root does not win over the one under pluginRoot
repo "$W/bare2"
mkdir -p "$W/bare2/plugins/tool" "$W/bare2/tool"
rooted "$W/bare2" '{"pluginRoot":"./plugins"}' '[{"name":"tool","source":"tool"}]'
git -C "$W/bare2" add -A; git -C "$W/bare2" commit -q -m "base"
echo x > "$W/bare2/tool/x"; git -C "$W/bare2" add -A; git -C "$W/bare2" commit -q -m "chore: the root directory of the same name (#7)"
OUT=$(scan --repo-root "$W/bare2" --issue 7)
assert_eq "pluginRoot: a change in the root directory of the same name did not touch the plugin" "untouched" "$(rows verdict)"
echo y > "$W/bare2/plugins/tool/y"; git -C "$W/bare2" add -A; git -C "$W/bare2" commit -q -m "feat: the plugin (#8)"
OUT=$(scan --repo-root "$W/bare2" --issue 8)
assert_eq "pluginRoot: a change under pluginRoot touched the plugin" "member${TAB}tool" "$(rows verdict)${TAB}$(rows candidate)"

# spec-example: distribution-detection / a path that names no directory
# A string source that names no existing directory by either rule is not judged; before #815 it read as "not a member".
mkdir -p "$W/stale"
repo "$W/stale/tool" "https://github.com/acme/tool.git"
rooted "$W/stale" '{"pluginRoot":"./plugins"}' '[{"name":"formatter","source":"formatter"},{"name":"old","source":"./gone"},{"name":"blank","source":""}]'
OUT=$(scan --repo-root "$W/stale/tool")
assert_eq "no directory by either rule: undetermined, not none" "undetermined" "$(rows verdict)"
assert_eq "no directory by either rule: each entry is named with the reason" \
  "formatter (its path names no directory in the marketplace)
old (its path names no directory in the marketplace)
blank (its path is empty)" "$(row3 unjudged)"
assert_eq "no directory by either rule: the audit text" "not determined: 3 marketplace entries could not be judged (skipped)" "$(rows detected)"

# an existing directory outside the repository is judged, and is not a member: as before
mkdir -p "$W/outside/plugins/formatter"
repo "$W/outside/tool"
rooted "$W/outside" '{"pluginRoot":"./plugins"}' '[{"name":"formatter","source":"formatter"}]'
OUT=$(scan --repo-root "$W/outside/tool")
assert_eq "a bare name that is a directory outside the repository: none, nothing unjudged" "none${TAB}" "$(rows verdict)${TAB}$(rows unjudged)"

# a pluginRoot that cannot be used: the bare names are not judged, the ./ paths are
while IFS='|' read -r label metadata; do
  [ -n "$label" ] || continue
  d="$W/badroot-$(printf '%s' "$label" | tr -c 'a-z0-9' '-')"
  repo "$d"; mkdir -p "$d/plugins/formatter" "$d/formatter" "$d/other"
  rooted "$d" "$metadata" '[{"name":"formatter","source":"formatter"},{"name":"other","source":"./other"}]'
  OUT=$(scan --repo-root "$d")
  assert_eq "$label: the ./ path is a member, the bare name is not judged" \
    "member${TAB}other${TAB}formatter (metadata.pluginRoot is not a directory path inside the marketplace)" \
    "$(rows verdict)${TAB}$(rows candidate)${TAB}$(row3 unjudged)"
done <<'EOF'
pluginroot is a number|{"pluginRoot":7}
pluginroot is empty|{"pluginRoot":""}
pluginroot is absolute|{"pluginRoot":"/tmp"}
pluginroot leaves the marketplace|{"pluginRoot":"../elsewhere"}
metadata is not an object|"./plugins"
EOF

# without pluginRoot a bare name is read from the marketplace root, as before
repo "$W/noroot"; mkdir -p "$W/noroot/formatter"
manifest "$W/noroot" '[{"name":"formatter","source":"formatter"}]'
OUT=$(scan --repo-root "$W/noroot")
assert_eq "no pluginRoot: a bare name from the marketplace root, as before" "member${TAB}formatter" "$(rows verdict)${TAB}$(rows candidate)"
# a source with a / is not a bare name: pluginRoot does not apply to it
repo "$W/slash"; mkdir -p "$W/slash/plugins/team/formatter"
rooted "$W/slash" '{"pluginRoot":"./plugins"}' '[{"name":"formatter","source":"team/formatter"}]'
OUT=$(scan --repo-root "$W/slash")
assert_eq "a source with a / is not read under pluginRoot" "undetermined${TAB}formatter (its path names no directory in the marketplace)" "$(rows verdict)${TAB}$(row3 unjudged)"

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

# "plugins": null is a value that is not a list, like any other (review of PR #809): not "no marketplace"
mkdir -p "$W/nulllist"; repo "$W/nulllist/tool" "https://github.com/acme/tool.git"
mkdir -p "$W/nulllist/.claude-plugin"
printf '{"plugins":null}\n' > "$W/nulllist/.claude-plugin/marketplace.json"
OUT=$(scan --repo-root "$W/nulllist/tool")
assert_eq "plugins is null: undetermined, not 'none'" "undetermined${TAB}marketplace.json (plugins is not a list)" \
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

# ── a marketplace host: only the plugins the issue's commits touched (#574) ──
# A repository that holds its own marketplace.json and its plugins was `plugin`
# for every close, also for an issue whose commits changed no plugin at all.
# The number is matched with the bounded rule of scripts/lib/issuerefs.py (#348, #816): `#3` does not find `#31`.
# Issue numbers below are not prefixes of one another all the same.
commit_files() { # repository, message, file…
  local r="$1" m="$2" f; shift 2
  for f in "$@"; do
    mkdir -p "$r/$(dirname "$f")"
    case "$f" in
      *.json) [ -e "$r/$f" ] || printf '{}\n' > "$r/$f" ;;   # a JSON file is changed by the caller, not appended to
      *) printf 'x\n' >> "$r/$f" ;;
    esac
    git -C "$r" add -- "$f"
  done
  git -C "$r" commit -q -m "$m"
}
H="$W/h2"
repo "$H" "https://github.com/acme/h2.git"
mkdir -p "$H/plugins/alpha" "$H/plugins/beta"
manifest "$H" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"beta","source":"./plugins/beta"}]'
commit_files "$H" "chore: marketplace and plugins" .claude-plugin/marketplace.json plugins/alpha/plugin.json plugins/beta/plugin.json
commit_files "$H" "feat: a CLI flag (#31)" cli/main.swift tests/cli-test.sh
commit_files "$H" "test: more of the CLI (#31)" tests/baseline.txt
commit_files "$H" "feat: alpha learns a trick (#42)" plugins/alpha/skills/trick.md README.md
manifest "$H" '[{"name":"alpha","source":"./plugins/alpha","description":"d"},{"name":"beta","source":"./plugins/beta"}]'
commit_files "$H" "docs: marketplace description (#53)" .claude-plugin/marketplace.json
commit_files "$H" "feat: both plugins (#64)" plugins/alpha/a.md plugins/beta/b.md
commit_files "$H" "docs: a file beside the plugins (#75)" plugins/alphabet/notes.md plugins/alpha.md
git -C "$H" commit -q --allow-empty -m "chore: nothing changed (#86)"
# a file moved out of a plugin: git names the new path only, unless renames are switched off
git -C "$H" mv plugins/alpha/a.md docs-a.md
git -C "$H" commit -q -m "docs: move a file out of alpha (#208)"
# a merge that brings a change of beta made by a commit that does not cite the issue, and a second
# commit that cites it and changed only a README
git -C "$H" checkout -q -b side
commit_files "$H" "wip: beta" plugins/beta/c.md
git -C "$H" checkout -q main
git -C "$H" merge -q --no-ff -m "Merge the beta change (#529)" side
commit_files "$H" "docs: readme (#529)" README.md

host_case() { OUT=$(scan --repo-root "$H" --cwd "$H" "$@"); RC=$?; }

# spectra-scenario: distribution-detection / the local default branch was not updated after a squash merge / a host whose issue touched no plugin
host_case --issue 31
assert_exit "#31 (CLI and tests only): exit status 0" 0 "$RC"
assert_eq "#31: verdict untouched, no candidate" "untouched${TAB}" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "#31: the audit text" "no plugin touched (skipped)" "$(rows detected)"
SHAS=$(git -C "$H" log --grep="#31" --format=%h | tr '\n' ' ' | sed 's/ $//; s/ /, /g')
assert_eq "#31: the note counts and names the commits it read" \
  "**Commits read**: the 2 commits citing #31 ($SHAS) changed no plugin source directory and not .claude-plugin/marketplace.json" \
  "$(rows note)"
host_case --issue 75
assert_eq "#75 (a directory and a file whose names begin like a plugin's): untouched" "untouched${TAB}" \
  "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "#75: one commit, singular" "1" "$(rows note | grep -c 'the 1 commit citing #75 (')"

# spectra-scenario: distribution-detection / the local default branch was not updated after a squash merge / a host whose issue touched some plugins
host_case --issue 42
assert_eq "#42 (alpha and a README): member, alpha only" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "#42: the note says which plugins, of how many" \
  "**Plugins touched by the commits citing #42**: alpha (of 2 in this marketplace)" "$(rows note)"
assert_eq "#42: no text for the n/a line" "" "$(rows detected)"
host_case --issue 64
assert_eq "#64 (both plugins): member, both, no note" "member${TAB}alpha
beta${TAB}" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue 53
assert_eq "#53 (marketplace.json only): member, every plugin, no note" "member${TAB}alpha
beta${TAB}" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"

# spectra-scenario: distribution-detection / the local default branch was not updated after a squash merge / every changed path of every commit is read
host_case --issue 208
assert_eq "#208 (a file moved out of alpha): alpha is touched" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"
host_case --issue 529
assert_eq "#529 (a merge that changed beta, and a README commit): beta is touched" "member${TAB}beta" \
  "$(rows verdict)${TAB}$(rows candidate)"

# spectra-scenario: distribution-detection / the local default branch was not updated after a squash merge / no positive evidence keeps the answer
ALL="member${TAB}alpha
beta${TAB}"
host_case
assert_eq "no --issue: every plugin" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue 97
assert_eq "#97 (no commit cites it): every plugin" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue 86
assert_eq "#86 (a commit that changed no file): every plugin" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue ""
assert_eq "an empty issue number: every plugin" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue "31 --all"
assert_eq "an issue number that is not a number: every plugin" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"

# spec-example: distribution-detection / a host that installs its plugins from tags
# the same host and the same commits; now the entries name released versions of this repository (#998)
subdir() { printf '{"source":"git-subdir","url":"%s","path":"%s","ref":"v1"}' "$1" "$2"; }
HOST_URL=https://github.com/acme/h2.git
cp "$H/.claude-plugin/marketplace.json" "$W/h2.json"
manifest "$H" "[{\"name\":\"alpha\",\"source\":$(subdir "$HOST_URL" plugins/alpha)},{\"name\":\"beta\",\"source\":$(subdir acme/h2 ./plugins/beta/)}]"
host_case --issue 31
assert_eq "tags, #31 (CLI and tests only): untouched" "untouched${TAB}${TAB}no plugin touched (skipped)" \
  "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows detected)"
host_case --issue 42
assert_eq "tags, #42 (alpha): alpha only, with the note" \
  "member${TAB}alpha${TAB}**Plugins touched by the commits citing #42**: alpha (of 2 in this marketplace)" \
  "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
host_case --issue 64
assert_eq "tags, #64 (both plugins): both" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
OUT=$(scan --repo-root "$H" --cwd "$H/plugins/beta")
assert_eq "tags: the plugin that holds the working directory comes first" "beta
alpha" "$(rows candidate)"
manifest "$H" "[{\"name\":\"alpha\",\"source\":$(subdir "$HOST_URL" plugins/alpha)},{\"name\":\"beta\",\"source\":\"./plugins/beta\"}]"
host_case --issue 529
assert_eq "a tag beside a path: read the same way" "member${TAB}beta" "$(rows verdict)${TAB}$(rows candidate)"
manifest "$H" "[{\"name\":\"alpha\",\"source\":$(subdir "$HOST_URL" plugins/alpha)},{\"name\":\"other\",\"source\":$(subdir https://github.com/acme/other.git plugins/beta)}]"
host_case --issue 529
assert_eq "the same path in another repository is not a plugin of this one: nothing here was touched" "untouched${TAB}" \
  "$(rows verdict)${TAB}$(rows candidate)"
mkdir -p "$W/h3" "$H/plugins/gamma/__pycache__"; : > "$H/plugins/gamma/__pycache__/x.pyc"   # h3 is outside; git tracks nothing in gamma
for path in plugins/gone ../h3 "$H/plugins/alpha" "" plugins/gamma; do
  manifest "$H" "[{\"name\":\"alpha\",\"source\":$(subdir "$HOST_URL" plugins/alpha)},{\"name\":\"beta\",\"source\":$(subdir "$HOST_URL" "$path")}]"
  host_case --issue 31
  assert_eq "tags, a path that is no directory of this repository ('${path#"$W"}'): nothing is narrowed" "$ALL" \
    "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
done
rm -rf "$W/h3" "$H/plugins/gamma"
cp "$W/h2.json" "$H/.claude-plugin/marketplace.json"

# git cannot read the commits: a host directory that is not a repository
mkdir -p "$W/nogit/plugins/alpha"
manifest "$W/nogit" '[{"name":"alpha","source":"./plugins/alpha"}]'
OUT=$(scan --repo-root "$W/nogit" --issue 31)
assert_eq "not a git repository: the plugin stays" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"

# the root given is a directory inside a larger repository: git paths are not from this root
repo "$W/big"
mkdir -p "$W/big/sub/plugins/alpha"
manifest "$W/big/sub" '[{"name":"alpha","source":"./plugins/alpha"}]'
commit_files "$W/big" "feat: elsewhere (#31)" other/file.txt
OUT=$(scan --repo-root "$W/big/sub" --issue 31)
assert_eq "a root that is not the top of the working tree: the plugin stays" "member${TAB}alpha" \
  "$(rows verdict)${TAB}$(rows candidate)"

# not a host: the marketplace.json is above the repository
mkdir -p "$W/above"
repo "$W/above/tool" "https://github.com/acme/tool.git"
mkdir -p "$W/above/tool/plugin"
manifest "$W/above" '[{"name":"tool","source":"./tool/plugin"}]'
commit_files "$W/above/tool" "docs: readme (#31)" README.md
OUT=$(scan --repo-root "$W/above/tool" --issue 31)
assert_eq "the marketplace is above the repository: the plugin stays" "member${TAB}tool" "$(rows verdict)${TAB}$(rows candidate)"

# not a host: a repository entry (the plugin is the repository itself)
mkdir -p "$W/remote"
repo "$W/remote/tool" "https://github.com/acme/tool.git"
manifest "$W/remote" '[{"name":"tool","source":{"source":"github","repo":"acme/tool"}}]'
commit_files "$W/remote/tool" "docs: readme (#31)" README.md
OUT=$(scan --repo-root "$W/remote/tool" --issue 31)
assert_eq "a repository entry: the plugin stays" "member${TAB}tool" "$(rows verdict)${TAB}$(rows candidate)"

# a plugin at the root of the host (source "./"): every file is inside it
repo "$W/rootplugin" "https://github.com/acme/rootplugin.git"
manifest "$W/rootplugin" '[{"name":"whole","source":"./"}]'
commit_files "$W/rootplugin" "docs: readme (#31)" README.md
OUT=$(scan --repo-root "$W/rootplugin" --issue 31)
assert_eq "a plugin at the root: any change touches it" "member${TAB}whole" "$(rows verdict)${TAB}$(rows candidate)"

# No plugin touched, but the host's marketplace has an entry that is not accounted for: the commits may
# be about that one, so nothing is narrowed to none and the question stays.
repo "$W/h3" "https://github.com/acme/h3.git"
mkdir -p "$W/h3/plugins/alpha" "$W/h3/bin"
manifest "$W/h3" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"pkg","source":{"source":"npm","package":"@acme/pkg"}}]'
printf '#!/bin/sh\ngh release download v1 --repo acme/h3\n' > "$W/h3/bin/h3"
commit_files "$W/h3" "feat: the tool (#31)" src/main.swift
OUT=$(scan --repo-root "$W/h3" --issue 31)
assert_eq "no plugin touched, an entry that was not judged: the plugin stays" "member${TAB}alpha" \
  "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "no plugin touched, an entry that was not judged: the one note is about that entry" \
  "**Marketplace entries not judged**: pkg (source type npm names no repository to compare)" "$(rows note)"

repo "$W/h5" "https://github.com/acme/h5.git"
mkdir -p "$W/h5/plugins/alpha"
manifest "$W/h5" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"formatter","source":"formatter"}]'
commit_files "$W/h5" "feat: the tool (#31)" plugins/formatter/skill.md
OUT=$(scan --repo-root "$W/h5" --issue 31)
assert_eq "no plugin touched, a path entry that names no directory here: the plugin stays, and the entry is on record (#815)" \
  "member${TAB}alpha${TAB}**Marketplace entries not judged**: formatter (its path names no directory in the marketplace)" \
  "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
commit_files "$W/h5" "feat: alpha (#42)" plugins/alpha/skill.md
OUT=$(scan --repo-root "$W/h5" --issue 42)
assert_eq "the same host, a touched plugin: member as usual" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"

# a host with a wrapper and nothing else unaccounted for
repo "$W/h4" "https://github.com/acme/h4.git"
mkdir -p "$W/h4/plugins/alpha" "$W/h4/bin"
manifest "$W/h4" '[{"name":"alpha","source":"./plugins/alpha"}]'
printf '#!/bin/sh\ngh release download v1 --repo acme/h4\n' > "$W/h4/bin/h4"
commit_files "$W/h4" "feat: the tool (#31)" src/main.swift

# ── the issue's merged pull request is read first (#816) ─────────────────────
# spectra-scenario: distribution-detection / the local default branch was not updated after a squash merge / the merged pull request is read before the local history
# The local history may lack the issue's commits (a squash merge on GitHub, a default branch not updated), and an
# older commit that only mentions the number then stood for the issue. With --github-repo the files of the merged
# pull requests that declare the issue are read from GitHub; the local commits are added to them.
GHFIX="$W/ghfix"; mkdir -p "$GHFIX"
cat > "$W/gh-rest-stub" <<'STUB'
#!/bin/sh
# gh api <path> [--hostname H] → the file named after the path, or a failure
[ "$1" = api ] || { echo "unexpected gh call" >&2; exit 1; }
f="$GHFIX/$(printf '%s' "$2" | tr -c 'A-Za-z0-9' '_')"
printf '%s\n' "$2" >> "$GHFIX/calls.log"
[ -f "$f" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$f"
STUB
/bin/chmod u+x "$W/gh-rest-stub"
gh_put() { # path, JSON
  printf '%s\n' "$2" > "$GHFIX/$(printf '%s' "$1" | tr -c 'A-Za-z0-9' '_')"
}
gh_reset() { rm -rf "$GHFIX"; mkdir -p "$GHFIX"; }
MERGED='pulls?state=closed&sort=created&direction=desc&per_page=100&page=1'
pr_json() { # number, created, body, [merged_at]
  printf '{"number":%s,"created_at":"%s","merged_at":%s,"body":"%s","html_url":"https://github.com/acme/h2/pull/%s","merge_commit_sha":"%040d","head":{"ref":"idd/x","sha":"%040d"}}' \
    "$1" "$2" "${4:-\"2026-02-02T00:00:00Z\"}" "$3" "$1" "$1" "$1"
}
scan_gh() { HOME="$W" GHFIX="$GHFIX" IDD_GH_BIN="$W/gh-rest-stub" python3 -I "$SCRIPT" scan "$@"; }
LOCAL31='**Commits read**: the 2 commits citing #31 ('

# the local commits of #31 touched no plugin; the merged pull request that declares it touched beta
gh_reset
gh_put "repos/acme/h2/issues/31" '{"created_at":"2026-01-01T00:00:00Z"}'
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 12 2026-01-02T00:00:00Z 'Refs #31')]"
gh_put "repos/acme/h2/pulls/12" '{"changed_files":2}'
gh_put "repos/acme/h2/pulls/12/files?per_page=100&page=1" '[{"filename":"cli/main.swift"},{"filename":"plugins/beta/skill.md"}]'
OUT=$(scan_gh --repo-root "$H" --issue 31 --github-repo acme/h2)
assert_eq "the pull request touched beta, the local commits none: beta is the candidate" "member${TAB}beta" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "...and the note names both sources" \
  "**Plugins touched by merged PR #12 of acme/h2 (2 files) and the 2 commits citing #31 in the local history**: beta (of 2 in this marketplace)" "$(rows note)"

# no local commit cites the issue (the branch was squash-merged on GitHub): the pull request alone is the evidence
gh_put "repos/acme/h2/issues/97" '{"created_at":"2026-01-01T00:00:00Z"}'
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 13 2026-01-03T00:00:00Z 'text\nCloses #97')]"
gh_put "repos/acme/h2/pulls/13" '{"changed_files":1}'
gh_put "repos/acme/h2/pulls/13/files?per_page=100&page=1" '[{"filename":"cli/main.swift"}]'
OUT=$(scan_gh --repo-root "$H" --issue 97 --github-repo acme/h2)
assert_eq "no local commit, the pull request touched no plugin: untouched" "untouched" "$(rows verdict)"
assert_eq "...the note says the pull request was read and the local history has no commit" \
  "**Commits read**: merged PR #13 of acme/h2 (1 file; no commit citing #97 in the local history) changed no plugin source directory and not .claude-plugin/marketplace.json" "$(rows note)"

# a file moved out of a plugin counts at its old path
gh_put "repos/acme/h2/pulls/13/files?per_page=100&page=1" '[{"filename":"cli/skill.md","previous_filename":"plugins/alpha/skill.md"}]'
OUT=$(scan_gh --repo-root "$H" --issue 97 --github-repo acme/h2)
assert_eq "a file moved out of alpha: alpha was touched" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"
# the marketplace.json itself: every candidate is kept
gh_put "repos/acme/h2/pulls/13/files?per_page=100&page=1" '[{"filename":".claude-plugin/marketplace.json"}]'
OUT=$(scan_gh --repo-root "$H" --issue 97 --github-repo acme/h2)
assert_eq "the pull request changed marketplace.json: every plugin" "member${TAB}alpha
beta" "$(rows verdict)${TAB}$(rows candidate)"

# the file list was not read whole: nothing is narrowed, and the audit says why
gh_put "repos/acme/h2/pulls/13" '{"changed_files":5}'
gh_put "repos/acme/h2/pulls/13/files?per_page=100&page=1" '[{"filename":"cli/main.swift"}]'
OUT=$(scan_gh --repo-root "$H" --issue 97 --github-repo acme/h2)
assert_eq "the pull request lists 5 files and 1 was read: every plugin" "member${TAB}alpha
beta" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "...and the note says the candidates were not narrowed" \
  "**Commits read**: the files of merged PR #13 of acme/h2 could not be read whole; the candidates were not narrowed" "$(rows note)"

# a pull request that only mentions the issue, and one created before it, are not the issue's: the local history is read
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 14 2026-01-03T00:00:00Z 'the rest is recorded in #31'),$(pr_json 9 2025-12-01T00:00:00Z 'Refs #31')]"
OUT=$(scan_gh --repo-root "$H" --issue 31 --github-repo acme/h2)
assert_eq "only a mention: the local commits decide, untouched" "untouched" "$(rows verdict)"
assert_grep "...the note keeps its text and says why the local history was read" \
  "${LOCAL31}" "$(rows note)"
assert_grep "...the reason" "; read from the local history (no merged pull request declares #31)" "$(rows note)"
assert_eq "...the files of a pull request that only mentions the issue are not asked for" "0" "$(grep -c 'pulls/14' "$GHFIX/calls.log")"

# the local history cannot be read (here: a repository without a commit, where git log fails): a declaring pull request
# alone does not narrow, because the local commits may touch another plugin (review of PR #860)
H0="$W/h0"; git_fixture_init "$H0" -b main; git -C "$H0" remote add origin "https://github.com/acme/h2.git"
mkdir -p "$H0/plugins/alpha" "$H0/plugins/beta"
manifest "$H0" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"beta","source":"./plugins/beta"}]'
gh_put "repos/acme/h2/issues/97" '{"created_at":"2026-01-01T00:00:00Z"}'
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 13 2026-01-03T00:00:00Z 'Closes #97')]"
gh_put "repos/acme/h2/pulls/13" '{"changed_files":1}'
gh_put "repos/acme/h2/pulls/13/files?per_page=100&page=1" '[{"filename":"plugins/beta/skill.md"}]'
OUT=$(scan_gh --repo-root "$H0" --issue 97 --github-repo acme/h2)
assert_eq "the local history cannot be read: every plugin stays" "member${TAB}alpha
beta" "$(rows verdict)${TAB}$(rows candidate)"
assert_grep "...and the note says why" "the local history could not be read" "$(rows note)"

# spectra-scenario: distribution-detection / the change names the issue with its repository in front / the issue's repository written in front of the number
# A local commit that names the issue with the issue's own repository in front is one of its commits, as the commit
# lookup of Step 1.6 has it (#993); with another repository in front it is not.
H131="$W/h131"
repo "$H131" "https://github.com/acme/h2.git"
mkdir -p "$H131/plugins/alpha" "$H131/plugins/beta"
manifest "$H131" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"beta","source":"./plugins/beta"}]'
commit_files "$H131" "chore: marketplace and plugins" .claude-plugin/marketplace.json plugins/alpha/plugin.json plugins/beta/plugin.json
commit_files "$H131" "docs: a note for beta (acme/h2#131)" plugins/beta/note.md
gh_put "repos/acme/h2/issues/131" '{"created_at":"2026-01-01T00:00:00Z"}'
gh_put "repos/acme/h2/$MERGED" '[]'
OUT=$(scan_gh --repo-root "$H131" --issue 131 --github-repo acme/h2)
assert_eq "acme/h2#131 in the local history is a commit of #131: beta only" "member${TAB}beta" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "...and the note names the plugin, the number of the issue and what was read" \
  "**Plugins touched by the commits citing #131**: beta (of 2 in this marketplace); read from the local history (no merged pull request declares #131)" "$(rows note)"
OUT=$(scan_gh --repo-root "$H131" --issue 131)
assert_eq "...without --github-repo nobody said whose issue it is: every plugin stays" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
H132="$W/h132"
repo "$H132" "https://github.com/acme/h2.git"
mkdir -p "$H132/plugins/alpha" "$H132/plugins/beta"
manifest "$H132" '[{"name":"alpha","source":"./plugins/alpha"},{"name":"beta","source":"./plugins/beta"}]'
commit_files "$H132" "chore: marketplace and plugins" .claude-plugin/marketplace.json plugins/alpha/plugin.json plugins/beta/plugin.json
commit_files "$H132" "docs: a note for beta (x/other#131)" plugins/beta/note.md
OUT=$(scan_gh --repo-root "$H132" --issue 131 --github-repo acme/h2)
assert_eq "only x/other#131 in the local history: not a commit of #131, every plugin stays" "$ALL" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
# the same for the text of a merged pull request of the issue's repository
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 21 2026-01-03T00:00:00Z 'Refs acme/h2#131')]"
gh_put "repos/acme/h2/pulls/21" '{"changed_files":1}'
gh_put "repos/acme/h2/pulls/21/files?per_page=100&page=1" '[{"filename":"plugins/alpha/skill.md"}]'
OUT=$(scan_gh --repo-root "$H132" --issue 131 --github-repo acme/h2)
assert_eq "a merged pull request that says only Refs acme/h2#131 is read: alpha" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"
assert_grep "...and the note names it" "merged PR #21 of acme/h2 (1 file; no commit citing #131 in the local history)" "$(rows note)"
# --github-repo with nothing in it (a variable that did not last into the block), or with no repository in it: which
# commits are the issue's is not known, so nothing is narrowed, and the note says so
for bad in "" acme; do
  OUT=$(scan_gh --repo-root "$H" --issue 42 --github-repo "$bad")
  assert_eq "--github-repo '$bad': every plugin stays, and the note says why" \
    "$ALL**Commits read**: the repository of the issue is not known; the candidates were not narrowed" \
    "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"
done
OUT=$(scan_gh --repo-root "$H" --issue "" --github-repo "")   # a block in a new shell loses both values
assert_eq "--issue '' and --github-repo '': the same note" \
  "$ALL**Commits read**: the repository of the issue is not known; the candidates were not narrowed" \
  "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"

# GitHub does not answer: the local history, and the note says so
gh_reset
OUT=$(scan_gh --repo-root "$H" --issue 31 --github-repo acme/h2)
assert_eq "GitHub does not answer: the local commits decide" "untouched" "$(rows verdict)"
assert_grep "...and the note says the pull requests could not be read" \
  "; read from the local history (the merged pull requests could not be read)" "$(rows note)"

# origin is another repository than the issue's: its pull requests count only with the full form of the reference
gh_put "repos/x/issues/issues/31" '{"created_at":"2026-01-01T00:00:00Z"}'
gh_put "repos/acme/h2/$MERGED" "[$(pr_json 15 2026-01-03T00:00:00Z 'Refs #31'),$(pr_json 16 2026-01-04T00:00:00Z 'Refs x/issues#31')]"
gh_put "repos/acme/h2/pulls/16" '{"changed_files":1}'
gh_put "repos/acme/h2/pulls/16/files?per_page=100&page=1" '[{"filename":"plugins/alpha/skill.md"}]'
OUT=$(scan_gh --repo-root "$H" --issue 31 --github-repo x/issues)
assert_eq "a separate code repository: the pull request that cites x/issues#31 is read" "member${TAB}alpha" "$(rows verdict)${TAB}$(rows candidate)"
assert_eq "...the bare #31 of that repository is its own number: PR #15 is not read" "0" "$(grep -c 'pulls/15' "$GHFIX/calls.log")"

# without --github-repo nothing is asked of GitHub and the notes are the ones before #816
gh_reset
OUT=$(scan_gh --repo-root "$H" --issue 31)
assert_eq "no --github-repo: no call to GitHub" "no" "$([ -e "$GHFIX/calls.log" ] && echo yes || echo no)"
refute_grep "no --github-repo: the note has no source clause" "read from" "$(rows note)"

# the number is matched with a word boundary (the guards of references/pr-issue-matching.md)
OUT=$(scan --repo-root "$H" --issue 3)
assert_eq "#3 is not cited by a commit that cites #31: every plugin, as without evidence" "member${TAB}alpha
beta${TAB}" "$(rows verdict)${TAB}$(rows candidate)${TAB}$(rows note)"

# ── one verdict row, first, for each of the four verdicts ────────────────────
# spec-example: distribution-detection / the verdict and the order of candidates
verdict_first() { # → "<number of verdict rows>:<the first row>" of $OUT
  printf '%s:%s' "$(printf '%s\n' "$OUT" | grep -c "^verdict${TAB}")" "$(printf '%s\n' "$OUT" | head -1)"
}
OUT=$(scan --repo-root "$W/host" --cwd "$W/host/plugins/beta")
assert_eq "member: one verdict row, first" "1:verdict${TAB}member" "$(verdict_first)"
assert_eq "member: the plugin that holds the working directory, then manifest order" "beta
alpha
beta-extra" "$(rows candidate)"
OUT=$(scan --repo-root "$W/plain")
assert_eq "none: one verdict row, first" "1:verdict${TAB}none" "$(verdict_first)"
mkdir -p "$W/v-npm"; repo "$W/v-npm/tool" "https://github.com/acme/tool.git"
manifest "$W/v-npm" '[{"name":"pkg","source":{"source":"npm","package":"@acme/pkg"}}]'
OUT=$(scan --repo-root "$W/v-npm/tool")
assert_eq "undetermined: one verdict row, first" "1:verdict${TAB}undetermined" "$(verdict_first)"
OUT=$(scan --repo-root "$H" --issue 31)
assert_eq "untouched: one verdict row, first" "1:verdict${TAB}untouched" "$(verdict_first)"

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
require "the block gives the scan the issue number" grep -qF -- '--issue "$NUMBER"' "$W/block.sh"
require "the block gives the scan the repository the issue lives in (#816)" grep -qF -- '--github-repo "${GITHUB_REPO:-}"' "$W/block.sh"
printf '%s\n' 'printf "TYPE=%s\nNAME=%s\n" "$DISTRIBUTION_TYPE" "$PLUGIN_NAME"' >> "$W/block.sh"

# A stand-in for gh, first on PATH.
mkdir -p "$W/stub"
cat > "$W/stub/gh" <<'STUB'
#!/bin/sh
# the closing comment: read → "BODY"; PATCH (sent by gh-egress.sh, the payload on stdin) → the JSON payload is kept
case " $* " in
  *" PATCH "*)
    while [ "$#" -gt 0 ]; do
      if [ "$1" = --input ]; then
        if [ "$2" = - ]; then cat > "$GH_PATCHED"; else cp "$2" "$GH_PATCHED"; fi
      fi
      shift
    done
    printf 'https://github.com/acme/tool/issues/42#issuecomment-77\n' ;;
  *" --jq "*) printf 'https://github.com/acme/tool/issues/42#issuecomment-77\n' ;;   # the wrapper asks where the comment is
  *) printf 'BODY' ;;
esac
STUB
/bin/chmod u+x "$W/stub/gh"

SHELLS=("$BASH")
if command -v zsh >/dev/null 2>&1; then SHELLS+=("$(command -v zsh)"); fi

# HOME is the fixture, so that the walk for a marketplace stops there; the Markdown parser of gh-egress.sh may be
# installed in the user's own site directory, which python finds through HOME: those directories are linked into it
for d in Library/Python .local; do
  if [ -d "$HOME/$d" ]; then mkdir -p "$W/$(dirname "$d")" && ln -s "$HOME/$d" "$W/$d"; fi
done
step65() { # shell, repository directory, [VAR=value …] → OUT (TYPE=/NAME= lines), BODY (the patched comment, or empty)
  local shell="$1" dir="$2" norc=""; shift 2
  # zsh -f: the user's startup files are not read (one of them can put the real gh in front of the stand-in)
  case "$shell" in */zsh) norc=-f ;; esac
  rm -f "$W/patched.json"
  OUT=$(cd "$dir" && env HOME="$W" PATH="$W/stub:$PATH" CLAUDE_PLUGIN_ROOT="$PLUGIN" GITHUB_REPO=acme/tool SCRUB_LEVEL=warn \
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
# a plugin root without the scan; the audit still goes out through the wrapper (#483)
mkdir -p "$W/empty-plugin-root/scripts"
printf 'exec bash %q "$@"\n' "$PLUGIN/scripts/gh-egress.sh" > "$W/empty-plugin-root/scripts/gh-egress.sh"
# a plugin root whose no-repo-change.py answers `none` (its own suite tests when it does), everything else as it is
mkdir -p "$W/no-change-root/scripts"
for f in gh-egress.sh marketplace-members.py lib; do ln -s "$PLUGIN/scripts/$f" "$W/no-change-root/scripts/$f"; done
printf 'import sys\nsys.exit(0 if sys.argv[1:] and "97" in sys.argv else 1)\n' > "$W/no-change-root/scripts/no-repo-change.py"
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

  # spec-example: distribution-detection / the audit of a host close
  # a host, and the issue's commits touched no plugin: nothing to sync, and the audit says why (#574)
  step65 "$shell" "$H" NUMBER=31
  assert_eq "$sh_name: host, #31 touched no plugin → n/a" "TYPE=n/a
NAME=" "$OUT"
  assert_grep "$sh_name: host, #31 → the audit says no plugin was touched" \
    "- **Detected**: no plugin touched (skipped)" "$BODY"
  assert_grep "$sh_name: host, #31 → the commits it read are on record" \
    "- **Commits read**: the 2 commits citing #31 (" "$BODY"
  refute_grep "$sh_name: host, #31 → not 'not a distribution repo'" "not a distribution repo" "$BODY"
  # the stand-in gh answers no pull request list: the audit says that only the local history was read (#816)
  assert_grep "$sh_name: host, #31 → the audit says which source was read" \
    "; read from the local history (the merged pull requests could not be read)" "$BODY"

  # the issue's commits touched one plugin of two: that one
  step65 "$shell" "$H" NUMBER=42
  assert_eq "$sh_name: host, #42 touched alpha → plugin alpha" "TYPE=plugin
NAME=alpha" "$OUT"
  step65 "$shell" "$H" NUMBER=64 CWD="$H/plugins/beta"
  assert_eq "$sh_name: host, #64 touched both, cwd in beta → plugin beta first" "TYPE=plugin
NAME=beta" "$OUT"

  # spec-example: distribution-detection / the audit of an issue that left no change
  step65 "$shell" "$H" NUMBER=97 CLAUDE_PLUGIN_ROOT="$W/no-change-root"
  assert_eq "$sh_name: host, #97 is done and left no change → n/a, nobody is asked" "TYPE=n/a
NAME=" "$OUT"
  assert_grep "$sh_name: host, #97 → the audit says so" "- **Detected**: no change in the repository (skipped)" "$BODY"

  # no commit cites the issue: as before
  step65 "$shell" "$H" NUMBER=97
  assert_eq "$sh_name: host, no commit cites #97 → plugin, as before" "TYPE=plugin
NAME=alpha" "$OUT"

  # no plugin touched, but a wrapper in bin/: the wrapper half is as before, and the audit keeps the note
  step65 "$shell" "$W/h4" NUMBER=31 IDD_DISTRIBUTION_SYNC_PROMPT=false
  assert_eq "$sh_name: host with a wrapper, #31 touched no plugin → cli" "TYPE=cli
NAME=" "$OUT"
  assert_grep "$sh_name: host with a wrapper → Detected: cli" "- **Detected**: cli" "$BODY"
  assert_grep "$sh_name: host with a wrapper → the commits read" "- **Commits read**: the 1 commit citing #31 (" "$BODY"

  # the same, with an entry that was not judged: the plugin half is not narrowed to none
  step65 "$shell" "$W/h3" NUMBER=31 IDD_DISTRIBUTION_SYNC_PROMPT=false
  assert_eq "$sh_name: host with a wrapper and an unjudged entry → plugin+cli" "TYPE=plugin+cli
NAME=alpha" "$OUT"
  assert_grep "$sh_name: host with an unjudged entry → the entry is on record" "- **Marketplace entries not judged**: pkg (" "$BODY"
  refute_grep "$sh_name: host with an unjudged entry → no 'Commits read'" "Commits read" "$BODY"
done

# ── usage ───────────────────────────────────────────────────────────────────
OUT=$(scan 2>/dev/null); assert_exit "no --repo-root: exit status 2" 2 "$?"
assert_eq "no --repo-root: nothing on stdout" "" "$OUT"
OUT=$(scan --repo-root "$W/no-such-directory" 2>/dev/null); assert_exit "a repository root that is not a directory: exit status 2" 2 "$?"
assert_eq "not a directory: nothing on stdout" "" "$OUT"

print_summary "marketplace-members"
exit $?
