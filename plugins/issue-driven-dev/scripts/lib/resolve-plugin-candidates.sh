#!/usr/bin/env bash
# resolve-plugin-candidates.sh — the plugin names under which a marketplace
# lists this repository (#68 monorepo host disambiguation).
#
# A shell entry to scripts/marketplace-members.py, which is the one
# implementation of the marketplace half of idd-close Step 6.5 (#549): path
# sources and the object sources `github`, `url` and `git-subdir`. The jq
# filter that used to be here kept string sources only.
#
#   resolve_plugin_candidates <repo_root> [<cwd>]
#     stdout: every plugin name whose marketplace entry is this repository or
#             a directory inside it — plugins whose directory is an ancestor
#             of <cwd> (default $PWD) first, deepest first, then the rest in
#             manifest order.
#     Not narrowed to an issue: idd-close Step 6.5 asks through
#     scripts/distribution-sync.py (#781), which passes --issue, and in a
#     marketplace host gets only the plugins that issue's change touched
#     (#574). This entry gives every plugin of the host.
#   resolve_plugin_name <repo_root>
#     the first candidate only (v1 contract).
#
# Nothing on stdout means "no candidate". It does not mean "not distributed":
# an entry the scan could not judge gives no candidate either. A caller that
# writes an audit line reads the `verdict` and `detected` rows of
# `marketplace-members.py scan` itself.
_IDD_MARKETPLACE_MEMBERS="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)/marketplace-members.py"

resolve_plugin_candidates() {
  python3 -I "$_IDD_MARKETPLACE_MEMBERS" scan --repo-root "$1" --cwd "${2:-$PWD}" \
    | awk -F'\t' '$1 == "candidate" { print $2 }'
}

resolve_plugin_name() { # v1 backward-compat: first candidate
  resolve_plugin_candidates "$1" | head -1
}
