#!/usr/bin/env bash
# test.sh — fixture tests for check-plugin-presence.sh, incl. skill-level
# pre-flight extension (PsychQuant/issue-driven-development#209, spec
# superpowers-integration "Dual pre-flight at delegation sites").
#
# Each test builds a fake plugin cache under a throwaway $HOME and asserts
# exit codes + stderr contract. Self-contained — no live network.
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../check-plugin-presence.sh"
RALPH="$HERE/../../check-ralph-loop.sh"
# The script runs under the bash that runs this suite, so a /bin/bash 3.2 run
# of the suite checks the script under 3.2 as well (#403).
RUNBASH="${BASH:-bash}"

. "$HERE/../../lib/assert-helpers.sh"

TMPDIRS=()
cleanup() { for d in "${TMPDIRS[@]:-}"; do [ -n "${d:-}" ] && rm -rf "$d"; done; }
trap cleanup EXIT

mk_home() { local d; d="$(mktemp -d)"; TMPDIRS+=("$d"); printf '%s' "$d"; }

mk_plugin() { # home marketplace plugin version [skill...]
  local home="$1" mp="$2" pl="$3" ver="$4"; shift 4
  local base="$home/.claude/plugins/cache/$mp/$pl/$ver"
  mkdir -p "$base/.claude-plugin"
  printf '{"name":"%s"}\n' "$pl" > "$base/.claude-plugin/plugin.json"
  local s
  for s in "$@"; do
    mkdir -p "$base/skills/$s"
    printf -- '---\ndescription: t\n---\nbody\n' > "$base/skills/$s/SKILL.md"
  done
}

mk_claude_shim() { # home json — installs a fake `claude` CLI printing $json for `plugin list --json`
  local home="$1" json="$2"
  mkdir -p "$home/bin"
  cat > "$home/bin/claude" <<SHIM
#!/usr/bin/env bash
if [ "\$1" = "plugin" ] && [ "\$2" = "list" ]; then printf '%s' '$json'; exit 0; fi
exit 2
SHIM
  chmod +x "$home/bin/claude"
}

run() { # home [args...] — fake HOME + hermetic claude shim (default: empty list)
  local home="$1"; shift
  [ -x "$home/bin/claude" ] || mk_claude_shim "$home" "[]"
  ERR=$(HOME="$home" PATH="$home/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS= "$RUNBASH" "$SCRIPT" "$@" 2>&1 >/dev/null)
  return $?
}

run_noclaude() { # home [args...] — PATH without any claude CLI
  local home="$1"; shift
  ERR=$(HOME="$home" PATH="/usr/bin:/bin" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS= "$RUNBASH" "$SCRIPT" "$@" 2>&1 >/dev/null)
  return $?
}

# --- 2-arg backward compat --------------------------------------------------
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development
run "$H" claude-plugins-official superpowers
assert_exit "2-arg: plugin present → 0" 0 $?

H="$(mk_home)"
run "$H" claude-plugins-official superpowers
assert_exit "2-arg: plugin missing → 1" 1 $?
assert_grep "2-arg missing: stderr has install cmd" "claude plugin install superpowers@claude-plugins-official" "$ERR"

# --- 3-arg skill-level check -------------------------------------------------
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development systematic-debugging
run "$H" claude-plugins-official superpowers test-driven-development
assert_exit "3-arg: plugin+skill present → 0" 0 $?

H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development
run "$H" claude-plugins-official superpowers verification-before-completion
assert_exit "3-arg: skill missing → 1" 1 $?
assert_grep "3-arg skill missing: stderr names the skill" "verification-before-completion" "$ERR"
assert_grep "3-arg skill missing: stderr has install cmd" "claude plugin install superpowers@claude-plugins-official" "$ERR"

H="$(mk_home)"
run "$H" claude-plugins-official superpowers test-driven-development
assert_exit "3-arg: plugin missing → 1" 1 $?
assert_grep "3-arg plugin missing: stderr has install cmd" "claude plugin install superpowers@claude-plugins-official" "$ERR"

# --- highest-version resolution (sort -V, pai D1 precedent) -------------------
H="$(mk_home)"
mk_plugin "$H" claude-plugins-official superpowers 4.9.0
mk_plugin "$H" claude-plugins-official superpowers 4.10.0 test-driven-development
run "$H" claude-plugins-official superpowers test-driven-development
assert_exit "version: skill only in sort -V highest (4.10.0 > 4.9.0) → 0" 0 $?

H="$(mk_home)"
mk_plugin "$H" claude-plugins-official superpowers 4.9.0 test-driven-development
mk_plugin "$H" claude-plugins-official superpowers 4.10.0
run "$H" claude-plugins-official superpowers test-driven-development
assert_exit "version: skill only in stale lower version → 1" 1 $?

# --- input hardening (audit: Scoundrel lens) ----------------------------------
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development
run "$H" claude-plugins-official superpowers "../../../etc/passwd"
assert_exit "hardening: path-traversal skill name → 2" 2 $?

run "$H" claude-plugins-official superpowers ""
assert_exit "hardening: empty skill name → 2" 2 $?

run "$H" claude-plugins-official superpowers a b
assert_exit "usage: 4 args → 2" 2 $?

# --- escape hatch consistency --------------------------------------------------
H="$(mk_home)"
ERR=$(HOME="$H" IDD_SKIP_PLUGIN_CHECK=1 IDD_PLUGIN_DIRS= "$RUNBASH" "$SCRIPT" claude-plugins-official superpowers test-driven-development 2>&1 >/dev/null)
assert_exit "bypass: IDD_SKIP_PLUGIN_CHECK=1 covers 3-arg → 0" 0 $?


# --- R1 verify fixes (#209 verify round 1) ------------------------------------
# F3: partial version dir (no plugin.json) must NOT win highest-version resolution
H="$(mk_home)"
mk_plugin "$H" claude-plugins-official superpowers 4.9.0 test-driven-development
mkdir -p "$H/.claude/plugins/cache/claude-plugins-official/superpowers/4.10.0"   # broken leftover: no plugin.json, no skills
run "$H" claude-plugins-official superpowers test-driven-development
assert_exit "F3: broken higher version dir ignored → 0" 0 $?

# F7: multiline skill name must be rejected (whole-string match, not per-line grep)
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development
run "$H" claude-plugins-official superpowers "$(printf 'test-driven-development\n../../../etc/passwd')"
assert_exit "F7: multiline skill name → 2" 2 $?

# F9: marketplace / plugin args validated symmetrically
H="$(mk_home)"
run "$H" "../escape" superpowers
assert_exit "F9: traversal marketplace arg → 2" 2 $?
run "$H" claude-plugins-official "../escape"
assert_exit "F9: traversal plugin arg → 2" 2 $?

# F6: plugin-missing message leads with the one-step install command (no broken
# unconditional "marketplace add <owner>/..." as the first instruction)
H="$(mk_home)"
run "$H" claude-plugins-official superpowers
assert_grep "F6: one-step install line present" "Install (one step):" "$ERR"


# --- R2 verify: bare dot components rejected (R2 findings 1/3/4/6, DA PoC) ----
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0 test-driven-development
run "$H" ".." superpowers
assert_exit "R2: bare .. marketplace → 2" 2 $?
run "$H" "." superpowers
assert_exit "R2: bare . marketplace → 2" 2 $?
run "$H" claude-plugins-official ".."
assert_exit "R2: bare .. plugin → 2" 2 $?
run "$H" claude-plugins-official "..."
assert_exit "R2: dot-only plugin (...) → 2" 2 $?


# --- #212 enabled-state detection --------------------------------------------
# enabled=true → pass
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[{"id":"superpowers@claude-plugins-official","enabled":true,"installPath":"'"$H"'/.claude/plugins/cache/claude-plugins-official/superpowers/4.1.0"}]'
run "$H" claude-plugins-official superpowers
assert_exit "#212: installed + enabled → 0" 0 $?

# enabled=false → exit 3 + enable hint
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[{"id":"superpowers@claude-plugins-official","enabled":false,"installPath":"x"}]'
run "$H" claude-plugins-official superpowers
assert_exit "#212: installed but DISABLED → 3" 3 $?
assert_grep "#212 disabled: stderr has enable cmd" "claude plugin enable superpowers@claude-plugins-official" "$ERR"

# claude CLI absent → graceful degrade (disk evidence), exit 0 + warning
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
run_noclaude "$H" claude-plugins-official superpowers
assert_exit "#212: claude CLI absent → degrade to disk check (0)" 0 $?
assert_grep "#212 degrade: warning surfaced" "enabled-state check skipped" "$ERR"

# list --json errors → degrade, exit 0 + warning
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mkdir -p "$H/bin"; printf '#!/usr/bin/env bash\nexit 1\n' > "$H/bin/claude"; chmod +x "$H/bin/claude"
run "$H" claude-plugins-official superpowers
assert_exit "#212: plugin list --json fails → degrade (0)" 0 $?
assert_grep "#212 cli-fail: warning surfaced" "enabled-state check skipped" "$ERR"

# plugin on disk but absent from list → warn + proceed (fail-open floor)
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[]'
run "$H" claude-plugins-official superpowers
assert_exit "#212: on disk but absent from list → proceed (0)" 0 $?
assert_grep "#212 absent: inconclusive warning" "inconclusive" "$ERR"

# disabled check still respects skill-level pre-flight ordering (missing skill wins with 1)
H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[{"id":"superpowers@claude-plugins-official","enabled":false}]'
run "$H" claude-plugins-official superpowers no-such-skill
assert_exit "#212: missing skill (1) precedes disabled (3)" 1 $?

# --- #403: plugins loaded from a path (IDD_PLUGIN_DIRS) -----------------------
# A plugin loaded with `claude --plugin-dir <path>` or the Agent SDK's
# plugins=[{"type":"local","path":...}] is not in the plugin cache. The caller
# declares the loaded directories in IDD_PLUGIN_DIRS (`:`-separated absolute
# paths; each entry is a plugin root, or a folder whose subdirectories are
# plugins); only `.claude-plugin/plugin.json`'s `name` is compared.

mk_dplugin() { # dir name [skill...] — a plugin root at dir (not in any cache)
  local dir="$1" name="$2"; shift 2
  mkdir -p "$dir/.claude-plugin"
  printf '{"name":"%s","version":"0.0.1"}\n' "$name" > "$dir/.claude-plugin/plugin.json"
  local s
  for s in "$@"; do
    mkdir -p "$dir/skills/$s"
    printf -- '---\ndescription: t\n---\nbody\n' > "$dir/skills/$s/SKILL.md"
  done
}

run_decl() { # home dirs [args...] — like run, with IDD_PLUGIN_DIRS=dirs
  local home="$1" dirs="$2"; shift 2
  [ -x "$home/bin/claude" ] || mk_claude_shim "$home" "[]"
  ERR=$(HOME="$home" PATH="$home/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS="$dirs" "$RUNBASH" "$SCRIPT" "$@" 2>&1 >/dev/null)
  return $?
}

# spec-example: superpowers-integration / a plugin loaded from a declared directory
# (a) empty cache, a declared plugin root whose name matches → 0, and stderr says which path
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers systematic-debugging
run_decl "$H" "$D/sp" claude-plugins-official superpowers
assert_exit "#403 (a): declared plugin root, empty cache → 0" 0 $?
assert_grep "#403 (a): stderr names the declaring variable" "IDD_PLUGIN_DIRS" "$ERR"
assert_grep "#403 (a): stderr names the path that satisfied the check" "$D/sp" "$ERR"

# (a) a folder whose subdirectories are plugins, like --plugin-dir accepts
H="$(mk_home)"; D="$(mk_home)"
mk_dplugin "$D/plugins/aaa" other-plugin
mk_dplugin "$D/plugins/superpowers" superpowers systematic-debugging
run_decl "$H" "$D/plugins" claude-plugins-official superpowers
assert_exit "#403 (a): declared folder of plugins → 0" 0 $?
assert_grep "#403 (a): folder form names the plugin's own directory" "$D/plugins/superpowers" "$ERR"

# (a) several entries: the first does not match, the second does
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/one" other-plugin; mk_dplugin "$D/two" superpowers
run_decl "$H" "$D/one:$D/two" claude-plugins-official superpowers
assert_exit "#403 (a): match in the second of two entries → 0" 0 $?

# (a) the marketplace argument is not compared
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers
run_decl "$H" "$D/sp" some-other-marketplace superpowers
assert_exit "#403 (a): marketplace is not compared for a declared plugin → 0" 0 $?

# spec-example: superpowers-integration / the declared copy decides the skill check
# (b) three arguments: the skill is looked up in the declared directory
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers systematic-debugging
run_decl "$H" "$D/sp" claude-plugins-official superpowers systematic-debugging
assert_exit "#403 (b): skill present in the declared directory → 0" 0 $?

H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers
mk_plugin "$H" claude-plugins-official superpowers 4.1.0 systematic-debugging
run_decl "$H" "$D/sp" claude-plugins-official superpowers systematic-debugging
assert_exit "#403 (b): skill missing from the declared copy (cache has it) → 1" 1 $?
assert_grep "#403 (b): stderr names the declared path searched" "$D/sp/skills/systematic-debugging/SKILL.md" "$ERR"
assert_grep "#403 (b): stderr keeps the install command" "claude plugin install superpowers@claude-plugins-official" "$ERR"

# (e) the declared copy has the skill, the cache copy does not → the declared copy wins
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers systematic-debugging
mk_plugin "$H" claude-plugins-official superpowers 4.1.0
run_decl "$H" "$D/sp" claude-plugins-official superpowers systematic-debugging
assert_exit "#403 (e): skill only in the declared copy → 0" 0 $?

# (d) a declared hit is not stopped by a DISABLED cache copy (no enabled check)
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers
mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[{"id":"superpowers@claude-plugins-official","enabled":false}]'
run_decl "$H" "$D/sp" claude-plugins-official superpowers
assert_exit "#403 (d): declared hit + disabled cache copy → 0, not 3" 0 $?
refute_grep "#403 (d): no DISABLED message" "DISABLED" "$ERR"

# (f) a path with spaces
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/with space/sp" superpowers systematic-debugging
run_decl "$H" "$D/with space/sp" claude-plugins-official superpowers systematic-debugging
assert_exit "#403 (f): declared path with spaces → 0" 0 $?

# spec-example: superpowers-integration / a declared entry that does not count
# (c) relative path, missing directory, name mismatch, no plugin.json, broken JSON:
#     none counts → 1, and the message lists every declared location checked
H="$(mk_home)"; D="$(mk_home)"
mk_dplugin "$D/wrong" not-superpowers
mkdir -p "$D/empty"
mkdir -p "$D/broken/.claude-plugin"; printf '{"name": ' > "$D/broken/.claude-plugin/plugin.json"
mkdir -p "$D/noname/.claude-plugin"; printf '{"name": 7}\n' > "$D/noname/.claude-plugin/plugin.json"
run_decl "$H" "rel/sp:$D/missing:$D/wrong:$D/empty:$D/broken:$D/noname" claude-plugins-official superpowers
assert_exit "#403 (c): no declared entry counts → 1" 1 $?
assert_grep "#403 (c): install command still printed" "claude plugin install superpowers@claude-plugins-official" "$ERR"
assert_grep "#403 (c): lists the relative entry" "rel/sp: not an absolute path" "$ERR"
assert_grep "#403 (c): lists the missing entry" "$D/missing: does not exist" "$ERR"
assert_grep "#403 (c): lists the name mismatch" "$D/wrong: plugin.json names 'not-superpowers'" "$ERR"
assert_grep "#403 (c): lists the folder without a matching plugin" "$D/empty: no plugin.json here or in its subdirectories" "$ERR"
assert_grep "#403 (c): lists the broken plugin.json" "$D/broken: plugin.json is not valid JSON" "$ERR"
assert_grep "#403 (c): lists the plugin.json without a string name" "$D/noname: plugin.json has no string \"name\"" "$ERR"
assert_grep "#403 (c): still names the plugin cache that was searched" "~/.claude/plugins/cache/claude-plugins-official/superpowers/" "$ERR"

# (c) a value of separators only is a declaration with no usable entry
H="$(mk_home)"
run_decl "$H" ":" claude-plugins-official superpowers
assert_exit "#403 (c): IDD_PLUGIN_DIRS=':' → 1" 1 $?
assert_grep "#403 (c): separators only is reported" "no entry" "$ERR"

# a declared entry that does not match does not hide the plugin cache
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/wrong" not-superpowers
mk_plugin "$H" claude-plugins-official superpowers 4.1.0
run_decl "$H" "$D/wrong" claude-plugins-official superpowers
assert_exit "#403: declared miss falls through to the plugin cache → 0" 0 $?
assert_grep "#403: the fall-through is reported" "using the plugin cache" "$ERR"

# (g) check-ralph-loop.sh with a declared ralph-loop directory
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/ralph-loop" ralph-loop; mk_claude_shim "$H" "[]"
ERR=$(HOME="$H" PATH="$H/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_SKIP_RALPH_CHECK= IDD_PLUGIN_DIRS="$D" "$RUNBASH" "$RALPH" 2>&1 >/dev/null)
assert_exit "#403 (g): check-ralph-loop.sh with ralph-loop declared → 0" 0 $?
ERR=$(HOME="$H" PATH="$H/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_SKIP_RALPH_CHECK= IDD_PLUGIN_DIRS= "$RUNBASH" "$RALPH" 2>&1 >/dev/null)
assert_exit "#403 (g): check-ralph-loop.sh without the declaration → 1" 1 $?

# spec-example: superpowers-integration / no declaration leaves the check unchanged
# (h) no declaration: the not-found message is exactly the one before #403, and
#     an unset variable and an empty one give the same bytes
H="$(mk_home)"
EXPECTED_NOT_FOUND="$(cat <<'MSG'
✗ superpowers plugin not found.
  Searched: ~/.claude/plugins/cache/claude-plugins-official/superpowers/*/.claude-plugin/plugin.json

  Install (one step):
    claude plugin install superpowers@claude-plugins-official

  Only if the marketplace itself is not registered yet (NOT needed for
  claude-plugins-official — Claude Code auto-registers it on first launch):
    claude plugin marketplace add <owner-or-org>/claude-plugins-official

  Or bypass this check (advanced): export IDD_SKIP_PLUGIN_CHECK=1
MSG
)"
run "$H" claude-plugins-official superpowers
assert_exit "#403 (h): no declaration, plugin missing → 1" 1 $?
assert_eq "#403 (h): not-found message unchanged byte for byte" "$EXPECTED_NOT_FOUND" "$ERR"
ERR_UNSET=$(env -u IDD_PLUGIN_DIRS HOME="$H" PATH="$H/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= "$RUNBASH" "$SCRIPT" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403 (h): unset variable, plugin missing → 1" 1 $?
assert_eq "#403 (h): unset and empty give the same stderr" "$ERR" "$ERR_UNSET"

H="$(mk_home)"; mk_plugin "$H" claude-plugins-official superpowers 4.1.0
mk_claude_shim "$H" '[{"id":"superpowers@claude-plugins-official","enabled":true}]'
run "$H" claude-plugins-official superpowers
assert_exit "#403 (h): no declaration, enabled cache copy → 0" 0 $?
assert_eq "#403 (h): no declaration, success prints nothing" "" "$ERR"

# spec-example: superpowers-integration / python3 is missing
# without python3 the declaration is not read: a declared entry does not count
NB="$(mk_home)"
for t in cat basename dirname sed sort tail; do ln -s "$(command -v "$t")" "$NB/$t"; done
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers
ERR=$(HOME="$H" PATH="$NB" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS="$D/sp" "$RUNBASH" "$SCRIPT" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403: no python3, declared plugin only → 1 (fail closed)" 1 $?
assert_grep "#403: no python3 is reported" "python3 is not on PATH" "$ERR"
mk_plugin "$H" claude-plugins-official superpowers 4.1.0
ERR=$(HOME="$H" PATH="$NB" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS="$D/sp" "$RUNBASH" "$SCRIPT" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403: no python3, cache copy present → 0 through the cache" 0 $?
refute_grep "#403: no python3 is not reported as a declared miss" "no declared entry holds" "$ERR"

# the helper failing (here: missing beside the script) is the same as python3 missing
LONE="$(mk_home)"; cp "$SCRIPT" "$LONE/check-plugin-presence.sh"
H="$(mk_home)"; D="$(mk_home)"; mk_dplugin "$D/sp" superpowers; mk_claude_shim "$H" "[]"
ERR=$(HOME="$H" PATH="$H/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS="$D/sp" "$RUNBASH" "$LONE/check-plugin-presence.sh" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403: helper fails, declared plugin only → 1 (fail closed)" 1 $?
assert_grep "#403: helper failure is reported" "IDD_PLUGIN_DIRS could not be read" "$ERR"
mk_plugin "$H" claude-plugins-official superpowers 4.1.0
ERR=$(HOME="$H" PATH="$H/bin:$PATH" IDD_SKIP_PLUGIN_CHECK= IDD_PLUGIN_DIRS="$D/sp" "$RUNBASH" "$LONE/check-plugin-presence.sh" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403: helper fails, cache copy present → 0 through the cache" 0 $?
refute_grep "#403: a helper failure is not reported as a declared miss" "no declared entry holds" "$ERR"

# IDD_SKIP_PLUGIN_CHECK=1 still comes first
H="$(mk_home)"
ERR=$(HOME="$H" IDD_SKIP_PLUGIN_CHECK=1 IDD_PLUGIN_DIRS="rel" "$RUNBASH" "$SCRIPT" claude-plugins-official superpowers 2>&1 >/dev/null)
assert_exit "#403: IDD_SKIP_PLUGIN_CHECK=1 still precedes the declaration → 0" 0 $?

# --- #436: the README says what the source-type pre-flight does -------------
# idd-issue Step 1 aborts when a source type's MCP plugin is missing (#27).
# The README's "Optional (per source type)" paragraph used to say the run
# falls back to manual handling, which contradicted its own dependency table.
README="$HERE/../../../README.md"
IDD_ISSUE="$HERE/../../../skills/idd-issue/SKILL.md"
OPT_PARA="$(grep -F '<your-marketplace>` 為實際的 marketplace 名稱' "$README")"
assert_eq "#436: the Optional paragraph is found once" 1 "$(printf '%s\n' "$OPT_PARA" | grep -c .)"
assert_grep "#436: the paragraph says fail-fast" "fail-fast" "$OPT_PARA"
refute_grep "#436: the paragraph no longer says the run is forced to fall back" "會被迫 fallback" "$OPT_PARA"
assert_output_grep "#436: idd-issue still aborts on a missing source plugin" "abort_source_unsupported" "$IDD_ISSUE"

# --- #824: `plugin-dirs.py locate`: a plugin's own directory and version, with a floor
# spec-example: superpowers-integration / what locate answers
PD="$HERE/../../plugin-dirs.py"
loc() { HOME="$1" IDD_PLUGIN_DIRS="${2:-}" python3 "$PD" locate --plugin codex-pro --marketplace codex-pro --min 0.7.0 | jq -r '"\(.status) \(.version) \(.source) \(.dir)"'; }
H="$(mk_home)"; D="$(mk_home)"; C="$H/.claude/plugins/cache/codex-pro/codex-pro"
assert_eq "#824: nowhere" "absent   " "$(loc "$H")"
mk_plugin "$H" codex-pro codex-pro 0.9.0; mk_plugin "$H" codex-pro codex-pro 0.11.0; mkdir -p "$C/latest"
assert_eq "#824: the highest version of the cache, by number" "ok 0.11.0 cache $C/0.11.0" "$(loc "$H")"
man() { mkdir -p "$D/$1/.claude-plugin"; printf '{"name":"codex-pro"%s}' "$2" > "$D/$1/.claude-plugin/plugin.json"; }
man new ',"version":"0.7.0"'; man old ',"version":"0.6.9"'; man bare ''; man odd ',"version":"main"'
man rc ',"version":"0.7.0-rc.1"'; man dev ',"version":"0.7.0dev"'
assert_eq "#824: a version that only begins with x.y.z" "version-unknown  declared $D/rc" "$(loc "$H" "$D/rc")"
assert_eq "#824: … also without a separator" "version-unknown  declared $D/dev" "$(loc "$H" "$D/dev")"
assert_eq "#824: declared, at the floor" "ok 0.7.0 declared $D/new" "$(loc "$H" "$D/new")"
assert_eq "#824: declared and too old: the cache does not stand in" "too-old 0.6.9 declared $D/old" "$(loc "$H" "$D/old")"
assert_eq "#824: declared without a version" "version-unknown  declared $D/bare" "$(loc "$H" "$D/bare")"
assert_eq "#824: declared with a version that is no number" "version-unknown  declared $D/odd" "$(loc "$H" "$D/odd")"
assert_eq "#824: the first declared entry that holds it" "too-old 0.6.9 declared $D/old" "$(loc "$H" "rel:$D/none:$D/old:$D/new")"
assert_eq "#824: no declared entry holds it: the cache" "ok 0.11.0 cache $C/0.11.0" "$(loc "$H" "$D/none")"
python3 "$PD" locate --plugin ../x --marketplace codex-pro --min 0.7.0 >/dev/null 2>&1; assert_exit "#824: a name that is a path: usage" 2 $?
VERIFY_SKILL="$HERE/../../../skills/idd-verify/SKILL.md"; COMMENT_SKILL="$HERE/../../../skills/idd-comment/SKILL.md"
for f in "$VERIFY_SKILL" "$COMMENT_SKILL"; do
  # spec-example: idd-verify / where the plugins of the codex channel are looked up
  refute_output_grep "#824: $(basename "$(dirname "$f")") lists no plugin cache by itself" "plugins/cache/" "$f"
done

assert_output_grep "#824: idd-verify asks for parallel-ai-agents with its floor" 'locate --plugin parallel-ai-agents --marketplace parallel-ai-agents --min "$MIN_PAI"' "$VERIFY_SKILL"
assert_output_grep "#824: … and for codex-pro, in the one resolver (#971)" 'plugin_dirs.locate("codex-pro", "codex-pro", MIN_CODEX_PRO)' "$HERE/../../lib/codexprofile.py"

print_summary "check-plugin-presence"
