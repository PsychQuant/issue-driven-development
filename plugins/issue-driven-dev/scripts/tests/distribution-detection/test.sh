#!/usr/bin/env bash
# Test: the wrapper half of scripts/distribution-sync.py — which file in bin/ is a release wrapper, and whether it is an
# MCP server or a CLI (#344).
#
# WHY THIS EXISTS
#
# The check looked only at `bin/*.sh`. A wrapper that is run as a bare command has no extension — `bin/che-keychain` —
# so the glob never saw it, the answer was `false`, and the distribution-sync offer never appeared for that plugin. The
# check was written out twice, in the reference and in idd-close Step 6.5, and nothing ran either copy. Since #781 there
# is one, in the script. The two functions are run on the fixtures below; the whole command is run by distribution-sync.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

TMP=$(mktemp -d) || { echo "FATAL: mktemp -d failed" >&2; exit 1; }
trap 'rm -rf "$TMP"' EXIT

SCRIPT="$PLUGIN/scripts/distribution-sync.py"
refute_output_grep "the scan is not limited to *.sh" '*.sh' "$SCRIPT"
for f in references/distribution-detection.md skills/idd-close/SKILL.md; do
  # The marketplace half has one implementation, scripts/marketplace-members.py (#549), run by scripts/tests/marketplace-members
  refute_output_grep "$f: marketplace.json is not read with jq here" "jq -r '.plugins[]" "$PLUGIN/$f"
done
ask() { # has_binary_wrapper <repository> | infer_distribution_type <repository> <marketplace member: true|false>
  python3 -I - "$SCRIPT" "$@" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("dsync", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
if sys.argv[2] == "has_binary_wrapper": print(str(m.has_binary_wrapper(sys.argv[3])).lower())
else: print(m.infer_distribution_type(sys.argv[4] == "true", sys.argv[3]))
PY
}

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

# repo-name  has_binary_wrapper  the type, no marketplace lists it  the type, a marketplace lists it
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

while read -r repo want_wrapper want_kind want_plugin_kind; do
  [ -n "$repo" ] || continue
  d="$TMP/repos/$repo"
  assert_eq "has_binary_wrapper($repo)" "$want_wrapper" "$(ask has_binary_wrapper "$d" 2>&1)"
  assert_eq "infer_distribution_type($repo)" "$want_kind" "$(ask infer_distribution_type "$d" false 2>&1)"
  assert_eq "infer_distribution_type($repo), marketplace member" "$want_plugin_kind" "$(ask infer_distribution_type "$d" true 2>&1)"
done <<EOF
$CASES
EOF

print_summary "distribution-detection"
exit $?
