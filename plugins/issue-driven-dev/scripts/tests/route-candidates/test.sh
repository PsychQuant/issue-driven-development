#!/usr/bin/env bash
# route-candidates — the agents `idd-route recommend` is asked about are the recorded ones (#950).
#
# idd-diagnose Step 3.7 and /idd-route:recommend named four 4.x models, so the records of every newer model, and of
# claude-fable-*, matched no candidate. scripts/route-candidates.py reads the names from the stats files. This suite
# runs it, and runs the blocks of both skills as written, under bash and, where it is installed, zsh, against a
# stand-in `idd-route` that records its arguments.
#
# Not checked here: the binary's own scoring of the candidates (PsychQuant/idd-route-swift).
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
REPO="$(cd "$PLUGIN/../.." && pwd)"
HELPER="$PLUGIN/scripts/route-candidates.py"
DIAGNOSE="$PLUGIN/skills/idd-diagnose/SKILL.md"
ROUTE="$REPO/plugins/idd-route"
RECOMMEND="$ROUTE/skills/idd-route-recommend/SKILL.md"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
WORK="$(git_fixture_mktemp)" || exit 1

row() { printf '{"agent":"%s","ts":"%s","complexity":"Simple"}\n' "$1" "$2"; }
list() { OUT="$(python3 -I "$HELPER" "$@" 2>"$WORK/err")"; RC=$?; }

# --- the script -----------------------------------------------------------------
# spectra-scenario: idd-route-candidates / a model that was not used before / what the stats files hold
list "$WORK/none.jsonl"
assert_eq "no record: the two neutral names" "codex-xhigh,claude|0" "$OUT|$RC"

row claude-fable-5 2026-07-02T14:38:05Z > "$WORK/one.jsonl"
list "$WORK/one.jsonl"
assert_eq "one Claude model recorded: it stands for the Claude side" "codex-xhigh,claude-fable-5|0" "$OUT|$RC"

row codex-xhigh 2026-07-02T14:38:05Z > "$WORK/codex.jsonl"
list "$WORK/codex.jsonl"
assert_eq "only codex recorded: 'claude' stands for the other side" "codex-xhigh,claude|0" "$OUT|$RC"

{ row claude-opus-5.5 2026-10-02T08:10:43Z; row claude-opus-4.7 2026-09-08T08:20:49Z
  row codex-xhigh 2026-01-01T00:00:00Z; row claude-fable-5 2026-12-01T00:00:00Z; } > "$WORK/order.jsonl"
list "$WORK/order.jsonl"
assert_eq "codex first, then the Claude model recorded last" "codex-xhigh,claude-fable-5,claude-opus-5.5,claude-opus-4.7" "$OUT"

# The latest record is neither the first or last line nor the highest or lowest name.
{ row claude-opus-4.9 2026-08-01T00:00:00Z; row claude-opus-4.7 2026-09-02T00:00:00Z; row claude-opus-4.6 2026-09-01T00:00:00Z; } > "$WORK/family.jsonl"
list "$WORK/family.jsonl"
assert_eq "one name for a family, the one recorded last" "codex-xhigh,claude-opus-4.7" "$OUT"
{ row claude-opus-5.9 2026-08-01T00:00:00Z; row claude-opus-5.10 2026-08-01T00:00:00Z; } > "$WORK/tie.jsonl"
list "$WORK/tie.jsonl"
assert_eq "… and of two with the same time, the later line" "codex-xhigh,claude-opus-5.10" "$OUT"

{ row other-agent-2 2026-12-03T00:00:00Z; row gpt-6-high 2026-12-02T00:00:00Z; row claude-fable-5 2026-12-01T00:00:00Z; } > "$WORK/sides.jsonl"
list "$WORK/sides.jsonl"
assert_eq "gpt counts as codex; an agent of neither side comes last" "gpt-6-high,claude-fable-5,other-agent-2" "$OUT"

row claude-opus-5-5 2026-10-06T05:53:07Z > "$WORK/hyphen.jsonl"
list "$WORK/hyphen.jsonl" "$WORK/order.jsonl"
assert_eq "both files count; a hyphenated version is a family of its own, as in the binary" \
  "codex-xhigh,claude-fable-5,claude-opus-5-5,claude-opus-5.5,claude-opus-4.7" "$OUT"

row codex-gpt-5.5-xhigh 2026-12-01T00:00:00Z > "$WORK/former.jsonl"
list "$WORK/former.jsonl"
assert_eq "the former name of codex-xhigh is history" "codex-xhigh,claude" "$OUT"

{ echo 'not json'; echo '[]'; echo '{"ts":"2026-01-01"}'; echo '{"agent":7}'; echo '{"agent":"a,b"}'; echo '{"agent":"--x"}'
  echo; row claude-haiku-6 ''; } > "$WORK/bad.jsonl"
list "$WORK/bad.jsonl"
assert_eq "lines without a usable agent are left out" "codex-xhigh,claude-haiku-6|0" "$OUT|$RC"

list "$WORK"
assert_eq "a path that cannot be read as a file: nothing printed" "|1" "$OUT|$RC"
list
assert_exit "no file named" 64 "$RC"

# --- the blocks of the two skills -------------------------------------------------
mkdir -p "$WORK/bin" "$WORK/home/.cache/idd-route" "$WORK/repo/.claude/.idd"
cat > "$WORK/bin/idd-route" <<'ROUTE'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$ROUTE_LOG"
exit 3
ROUTE
chmod +x "$WORK/bin/idd-route"
git_fixture_init "$WORK/repo"
cp "$WORK/order.jsonl" "$WORK/repo/.claude/.idd/routing-stats.jsonl"
row claude-sonnet-6.1 2026-12-02T00:00:00Z > "$WORK/home/.cache/idd-route/stats.jsonl"
EXPECTED="codex-xhigh,claude-sonnet-6.1,claude-fable-5,claude-opus-5.5,claude-opus-4.7"

block() { sed -n '/^# >>> route-recommend$/,/^# <<< route-recommend$/p' "$1"; }
given() { awk 'p {print; exit} $0 == "--candidates" {p = 1}' "$WORK/log"; }
run() { # <shell> <block file> <plugin root>
  : > "$WORK/log"
  ( cd "$WORK/repo" && env HOME="$WORK/home" PATH="$WORK/bin:$PATH" ROUTE_LOG="$WORK/log" CLAUDE_PLUGIN_ROOT="$3" \
      "$1" "$2" ) > "$WORK/out" 2>&1
}

block "$DIAGNOSE" | sed -e 's|<tier>|Simple|' -e 's|<lines>|10|' -e 's|<signal,signal>|single_handler|' > "$WORK/diagnose.sh"
fill() { # <candidates>
  block "$RECOMMEND" | sed -e "s|<repo_path>|$WORK/repo|" -e 's|<complexity>|Simple|' -e 's|<scope_loc_estimate>|10|' \
    -e 's|<signals>|single_handler|' -e "s|<candidates>|$1|"
}
fill "" > "$WORK/recommend.sh"
fill "<candidates>" > "$WORK/recommend-left.sh"
fill "codex-xhigh,claude-x" > "$WORK/recommend-given.sh"

# spectra-scenario: idd-route-candidates / the script is in the other plugin / where the skill finds the script
# The plugin cache: <marketplace>/<plugin>/<version>/. An older version of issue-driven-dev is there too.
CACHE="$WORK/cache/market"
mkdir -p "$CACHE/idd-route/0.3.0/bin" "$CACHE/issue-driven-dev/3.9.0/scripts" "$CACHE/issue-driven-dev/3.10.0/scripts" "$WORK/alone/market/idd-route/0.3.0/bin"
cp "$WORK/bin/idd-route" "$CACHE/idd-route/0.3.0/bin/idd-route-wrapper.sh"
cp "$WORK/bin/idd-route" "$WORK/alone/market/idd-route/0.3.0/bin/idd-route-wrapper.sh"
echo 'print("old")' > "$CACHE/issue-driven-dev/3.9.0/scripts/route-candidates.py"
cp "$HELPER" "$CACHE/issue-driven-dev/3.10.0/scripts/"
# A checkout: plugins/<plugin>/.
TREE="$WORK/tree/plugins"
mkdir -p "$TREE/idd-route/bin" "$TREE/issue-driven-dev/scripts"
cp "$WORK/bin/idd-route" "$TREE/idd-route/bin/idd-route-wrapper.sh"
cp "$HELPER" "$TREE/issue-driven-dev/scripts/"

for SH in bash zsh; do
  command -v "$SH" >/dev/null 2>&1 || { echo "  (no $SH here: its runs are left out)"; continue; }
  run "$SH" "$WORK/diagnose.sh" "$PLUGIN"
  assert_eq "$SH: idd-diagnose asks about the recorded agents" "$EXPECTED" "$(given)"
  run "$SH" "$WORK/recommend.sh" "$CACHE/idd-route/0.3.0"
  assert_eq "$SH: /idd-route:recommend finds the newest script in the plugin cache" "$EXPECTED" "$(given)"
  run "$SH" "$WORK/recommend.sh" "$TREE/idd-route"
  assert_eq "$SH: … and in a checkout" "$EXPECTED" "$(given)"
  run "$SH" "$WORK/recommend-given.sh" "$CACHE/idd-route/0.3.0"
  assert_eq "$SH: … a given list is used as it is" "codex-xhigh,claude-x" "$(given)"
  run "$SH" "$WORK/recommend-left.sh" "$CACHE/idd-route/0.3.0"
  assert_eq "$SH: … a placeholder left in place counts as not given" "$EXPECTED" "$(given)"
  mv "$WORK/home/.cache/idd-route/stats.jsonl" "$WORK/global"; mkdir "$WORK/home/.cache/idd-route/stats.jsonl"
  run "$SH" "$WORK/diagnose.sh" "$PLUGIN"
  assert_eq "$SH: idd-diagnose goes on with the two neutral names when a file cannot be read" "codex-xhigh,claude" "$(given)"
  run "$SH" "$WORK/recommend.sh" "$CACHE/idd-route/0.3.0"
  assert_eq "$SH: … /idd-route:recommend does not call the binary then" "" "$(cat "$WORK/log")"
  assert_grep "$SH: … and gives the reason" "could not be read" "$(cat "$WORK/out")"
  refute_grep "$SH: … not the advice to install a plugin that is there" "plugin install" "$(cat "$WORK/out")"
  rmdir "$WORK/home/.cache/idd-route/stats.jsonl"; mv "$WORK/global" "$WORK/home/.cache/idd-route/stats.jsonl"
  run "$SH" "$WORK/recommend.sh" "$WORK/alone/market/idd-route/0.3.0"
  assert_eq "$SH: … without issue-driven-dev the binary is not called" "" "$(cat "$WORK/log")"
  assert_grep "$SH: … and one line says what to do" "claude plugin install issue-driven-dev@issue-driven-development" "$(cat "$WORK/out")"
done

# --- no list of models is written down again ---------------------------------------
# The backfill skill is not in the list: it names the value that the pinned binary writes.
for F in "$DIAGNOSE" "$PLUGIN/references/agent-routing.md" "$RECOMMEND" "$ROUTE/skills/idd-route-stats/SKILL.md" \
  "$ROUTE/README.md" "$ROUTE/CLAUDE.md" "$ROUTE/references/static-heuristic.md" "$ROUTE/.claude-plugin/plugin.json" \
  "$REPO/docs/commands.md" "$REPO/.claude-plugin/marketplace.json"; do
  assert_eq "no list of Claude models in ${F#"$REPO"/}" "" \
    "$(grep -nE '(claude-(opus|sonnet|haiku|fable)-[0-9][0-9.]*`?[]|/,+ []+`?claude-)|((Opus|Sonnet|Haiku|Fable) [0-9][0-9.]* / )|(claude-(opus|sonnet|haiku)-4)' "$F" | cut -c1-120)"
done

# The two READMEs that present the plugin name no fixed set either.
for F in "$REPO/README.md" "$PLUGIN/README.md"; do
  assert_eq "idd-route is not presented with a fixed set of models in ${F#"$REPO"/}" "" "$(grep 'idd-route' "$F" | grep -oE 'Opus / Sonnet / Haiku')"
done

print_summary "route-candidates"
