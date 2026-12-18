#!/usr/bin/env bash
# Test: has_binary_wrapper and the MCP/CLI name heuristic of idd-close Step 6.5 (#344).
#
# WHY THIS EXISTS
#
# `has_binary_wrapper` looked only at `bin/*.sh`. A wrapper that is run as a
# bare command has no extension — `bin/che-keychain` — so the glob never saw
# it, the function said `false`, and the distribution-sync offer never appeared
# for that plugin. The function is written out twice, in
# references/distribution-detection.md (the contract) and inlined in
# skills/idd-close/SKILL.md Step 6.5, and nothing ran either copy.
#
# Both copies are cut out of their files as written and run on the same
# fixtures; they must give the same answers.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

fn() { # file function-name → the function, from its opening line to the first line that is just `}`
  awk -v name="$2" '
    !on && $0 == name "() {" { on = 1 }
    on { print }
    on && $0 == "}" { exit }
  ' "$1"
}

SOURCES=(
  "contract:$PLUGIN/references/distribution-detection.md"
  "idd-close:$PLUGIN/skills/idd-close/SKILL.md"
)
for entry in "${SOURCES[@]}"; do
  name="${entry%%:*}"; file="${entry#*:}"
  {
    # the marketplace half is not under test here: it is answered by $IS_PLUGIN
    printf 'is_plugin_marketplace_member() { echo "${IS_PLUGIN:-false}"; }\n'
    fn "$file" has_binary_wrapper
    fn "$file" infer_distribution_type
    printf '"$@"\n'
  } > "$TMP/$name.sh"
  require "$name: has_binary_wrapper was found" grep -q '^has_binary_wrapper() {' "$TMP/$name.sh"
  require "$name: infer_distribution_type was found" grep -q '^infer_distribution_type() {' "$TMP/$name.sh"
  require "$name: the two functions parse" bash -n "$TMP/$name.sh"
  refute_output_grep "$name: the scan is not limited to *.sh" '/*.sh' "$TMP/$name.sh"
  # The marketplace half has one implementation, scripts/marketplace-members.py (#549): neither file
  # carries a copy of it. Its behaviour is run by scripts/tests/marketplace-members.
  require "$name: names scripts/marketplace-members.py" grep -qF 'scripts/marketplace-members.py' "$file"
  refute_output_grep "$name: marketplace.json is not read with jq here" "jq -r '.plugins[]" "$file"
done

URL_API='API_URL="https://api.github.com/repos/acme/tool/releases/tags/v1"'
URL_DL='asset_url="https://github.com/${GITHUB_REPO}/releases/download/v1/tool"'
GH_DL='gh release download v1 --repo acme/tool'

mk() { # repo-name → path of a fresh fixture repo
  local d="$TMP/repos/$1"; mkdir -p "$d"; printf '%s' "$d"
}

# ── fixtures ──
R=$(mk no-bin)

R=$(mk empty-bin); mkdir -p "$R/bin"

# the reported case: an extensionless wrapper, run as a bare command
R=$(mk bare-cli); mkdir -p "$R/bin"
printf '#!/bin/bash\n%s\ncurl -fsSL "$API_URL"\n' "$URL_API" > "$R/bin/che-keychain"

R=$(mk bare-mcp); mkdir -p "$R/bin"
printf '#!/bin/bash\n%s\n' "$URL_DL" > "$R/bin/che-transport-mcp"

# what worked before must still work
R=$(mk sh-mcp); mkdir -p "$R/bin"
printf '#!/bin/bash\n%s\n' "$GH_DL" > "$R/bin/some-mcp-wrapper.sh"

R=$(mk sh-cli); mkdir -p "$R/bin"
printf '#!/bin/bash\ncurl -L https://github.com/acme/tool/releases/latest/download/tool\n' > "$R/bin/install.sh"

# a file in bin/ with no release pattern is not a wrapper, whatever its name
R=$(mk plain-script); mkdir -p "$R/bin"
printf '#!/bin/bash\necho hello\n' > "$R/bin/hello"
printf '#!/bin/bash\necho mcp\n' > "$R/bin/not-a-wrapper-mcp.sh"

# the pattern in a SUBDIRECTORY of bin/ is not scanned (not recursive), and a
# directory in bin/ is not read as a file
R=$(mk nested); mkdir -p "$R/bin/lib"
printf '%s\n' "$GH_DL" > "$R/bin/lib/fetch"

# a compiled binary that embeds a release URL is not a wrapper script
R=$(mk binary-only); mkdir -p "$R/bin"
printf '\177ELF\002\001\001\000\000\000%s\000\000\001\002\003\n' "$URL_API" > "$R/bin/tool"

# the wrapper is extensionless and comes AFTER a non-matching file in glob order
R=$(mk second-file); mkdir -p "$R/bin"
printf 'just notes\n' > "$R/bin/README"
printf '#!/bin/sh\n%s\n' "$GH_DL" > "$R/bin/zz-tool"

# a wrapper whose name has spaces
R=$(mk spaced); mkdir -p "$R/bin"
printf '#!/bin/sh\n%s\n' "$GH_DL" > "$R/bin/my tool"

# the kind comes from file names in bin/: cli wrapper beside a file named *mcp*
R=$(mk mixed-names); mkdir -p "$R/bin"
printf '#!/bin/sh\n%s\n' "$GH_DL" > "$R/bin/fetch"
printf '#!/bin/sh\necho serve\n' > "$R/bin/serve-mcp"

# repo-name  has_binary_wrapper  infer(IS_PLUGIN=false)  infer(IS_PLUGIN=true)
CASES="
no-bin        false n/a  plugin
empty-bin     false n/a  plugin
bare-cli      true  cli  plugin+cli
bare-mcp      true  mcp  plugin+mcp
sh-mcp        true  mcp  plugin+mcp
sh-cli        true  cli  plugin+cli
plain-script  false n/a  plugin
nested        false n/a  plugin
binary-only   false n/a  plugin
second-file   true  cli  plugin+cli
spaced        true  cli  plugin+cli
mixed-names   true  mcp  plugin+mcp
"

for entry in "${SOURCES[@]}"; do
  name="${entry%%:*}"
  while read -r repo want_wrapper want_kind want_plugin_kind; do
    [ -n "$repo" ] || continue
    d="$TMP/repos/$repo"
    assert_eq "$name: has_binary_wrapper($repo)" "$want_wrapper" \
      "$(bash "$TMP/$name.sh" has_binary_wrapper "$d" 2>&1)"
    assert_eq "$name: infer_distribution_type($repo)" "$want_kind" \
      "$(IS_PLUGIN=false bash "$TMP/$name.sh" infer_distribution_type "$d" acme/tool 2>&1)"
    assert_eq "$name: infer_distribution_type($repo), marketplace member" "$want_plugin_kind" \
      "$(IS_PLUGIN=true bash "$TMP/$name.sh" infer_distribution_type "$d" acme/tool 2>&1)"
  done <<EOF
$CASES
EOF
done

# The scan leaves the caller's glob setting as it found it (the function turns
# nullglob on and off again): a no-match glob afterwards is still a literal.
for entry in "${SOURCES[@]}"; do
  name="${entry%%:*}"
  {
    fn "${entry#*:}" has_binary_wrapper
    printf 'has_binary_wrapper "$1" >/dev/null\nset -- "$1"/no-such-*\nprintf "%%s" "$#:${1##*/}"\n'
  } > "$TMP/$name-glob.sh"
  assert_eq "$name: nullglob is off again after the scan" "1:no-such-*" \
    "$(bash "$TMP/$name-glob.sh" "$TMP/repos/bare-cli" 2>&1)"
done

print_summary "distribution-detection"
exit $?
