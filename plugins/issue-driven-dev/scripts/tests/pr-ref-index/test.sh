#!/usr/bin/env bash
# Test: pr-ref-index.py — idd-list Step 3.5 counts only issues of the listed
# state as cluster members (PsychQuant/issue-driven-development#326).
#
# The incident: `/idd-list` on a real repo read every `#N` in a PR body as an
# issue. GitHub numbers issues and pull requests in one sequence, so
#
#   PR #171  refs #83 #84 #172            #83 a MERGED PR, #84 a closed issue
#   PR #115  refs #38 #90                 #38 a closed issue
#   PR #156  refs #114 #129 #143 #145 #146  #114 a closed PR
#
# all three became "clusters", and open issue #172 was shown as
# `→ see PR #171 (cluster member, leader #83)` — a leader that is not an issue
# and so can be in no view. #172 and #90 are solo-PR rows; only PR #156 covers
# more than one open issue.
#
# `gh` is a stub here: it answers from fixtures written below and logs each call,
# so the suite also pins HOW MANY lookups are made (the issue's cost argument).
#
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)

set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$HERE/../../.." && pwd)"
SCRIPT="$PLUGIN_ROOT/scripts/pr-ref-index.py"
SKILL="$PLUGIN_ROOT/skills/idd-list/SKILL.md"

. "$(cd "$HERE/../../lib" && pwd)/assert-helpers.sh"

assert_file_exists "script exists" "$SCRIPT"
[ -f "$SCRIPT" ] || { print_summary "pr-ref-index"; exit 1; }

T=$(mktemp -d "${TMPDIR:-/tmp}/pr-ref-index.XXXXXX")
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin" "$T/api"

# ── stub gh: `gh api repos/<o>/<r>/issues/<N>` → $T/api/<N>.json, else exit 1 ──
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_LOG"
[ "${1:-}" = api ] || { echo "stub gh: only 'api' is stubbed" >&2; exit 2; }
n="${2##*/}"
[ -f "$STUB_API/$n.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
cat "$STUB_API/$n.json"
STUB
chmod +x "$T/bin/gh"
export STUB_LOG="$T/gh.log" STUB_API="$T/api"

api_issue() { printf '{"number": %s, "state": "%s", "title": "t"}\n' "$1" "$2" > "$T/api/$1.json"; }
api_pr()    { printf '{"number": %s, "state": "%s", "pull_request": {"url": "u", "merged_at": null}}\n' "$1" "$2" > "$T/api/$1.json"; }

run() { # run <out-name> args… → stdout $T/<out>.json, stderr $T/<out>.err, sets RC
  local name="$1"; shift
  : > "$STUB_LOG"
  PATH="$T/bin:$PATH" python3 "$SCRIPT" "$@" > "$T/$name.json" 2> "$T/$name.err"; RC=$?
}
q() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps(eval(sys.argv[2], {"d": d}), sort_keys=True))' "$T/$1.json" "$2" 2>&1; }
calls() { grep -c . "$STUB_LOG" 2>/dev/null || true; }

# ── the incident ────────────────────────────────────────────────────────────
cat > "$T/issues.json" <<'JSON'
[{"number": 172, "state": "OPEN"}, {"number": 90, "state": "OPEN"},
 {"number": 129, "state": "OPEN"}, {"number": 143, "state": "OPEN"},
 {"number": 145, "state": "OPEN"}, {"number": 146, "state": "OPEN"},
 {"number": 200, "state": "OPEN"}]
JSON
cat > "$T/prs.json" <<'JSON'
[{"number": 171, "title": "protect_document", "body": "Refs #172. Follows #83 and the report in #84.", "isDraft": false, "mergeable": "UNKNOWN", "url": "https://example.invalid/171"},
 {"number": 115, "title": "anchors", "body": "Refs #90\n\nSame shape as #38.", "isDraft": false, "mergeable": "UNKNOWN", "url": "https://example.invalid/115"},
 {"number": 156, "title": "bundle", "body": "Supersedes #114.\n\nRefs #129, #143, #145, #146", "isDraft": true, "mergeable": "MERGEABLE", "url": "https://example.invalid/156"}]
JSON
api_pr 83 closed; api_issue 84 closed; api_issue 38 closed; api_pr 114 closed

run inc --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state open --repo o/r
assert_eq "incident: exit 0" 0 "$RC"
assert_eq "incident: #172 has one PR, #171"            '[171]' "$(q inc '[p["number"] for p in d["issue_to_prs"]["172"]]')"
assert_eq "incident: #172's PR is a solo PR"           'null'  "$(q inc 'd["issue_to_prs"]["172"][0]["cluster_members"]')"
assert_eq "incident: #172's PR names no leader"        'null'  "$(q inc 'd["issue_to_prs"]["172"][0]["leader"]')"
assert_eq "incident: #90's PR #115 is a solo PR"       'null'  "$(q inc 'd["issue_to_prs"]["90"][0]["cluster_members"]')"
assert_eq "incident: PR #156 is the only cluster"      '{"156": [129, 143, 145, 146]}' "$(q inc 'd["clusters"]')"
assert_eq "incident: its leader is an open issue"      '129'   "$(q inc 'd["issue_to_prs"]["143"][0]["leader"]')"
assert_eq "incident: #83 and #114 dropped as PRs"      '[83, 114]' "$(q inc 'd["dropped"]["pull_request"]')"
assert_eq "incident: #38 and #84 dropped as closed"    '[38, 84]'  "$(q inc 'd["dropped"]["other_state"]')"
assert_eq "incident: nothing unclassified"             '[]'    "$(q inc 'd["dropped"]["unclassified"]')"
assert_eq "incident: no PR or closed number is a key"  '["129", "143", "145", "146", "172", "90"]' "$(q inc 'sorted(d["issue_to_prs"])')"
assert_eq "incident: an issue with no PR has no entry" 'false' "$(q inc '"200" in d["issue_to_prs"]')"
assert_eq "incident: 4 lookups — the 4 refs outside the listing" 4 "$(calls)"
assert_eq "incident: lookups reported"                 4       "$(q inc 'd["lookups"]')"
refute_output_grep "incident: a listed issue is never looked up" 'issues/172' "$STUB_LOG"
assert_output_grep "incident: lookups use the issues endpoint"   'api repos/o/r/issues/83' "$STUB_LOG"
assert_eq "incident: pr_info carries the display fields" '[false, "UNKNOWN", 171, "protect_document", "https://example.invalid/171"]' \
  "$(q inc '[d["issue_to_prs"]["172"][0][k] for k in ("is_draft","mergeable","number","title","url")]')"

# ── no call for an open PR, one call per distinct ref ───────────────────────
cat > "$T/prs2.json" <<'JSON'
[{"number": 300, "title": "a", "body": "Refs #172, stacked on #301, see #84", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"},
 {"number": 301, "title": "b", "body": "Refs #90 and #84 and #84 again", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
run two --issues-file "$T/issues.json" --prs-file "$T/prs2.json" --state open --repo o/r
assert_eq "open PR ref: dropped as a PR"                 '[301]' "$(q two 'd["dropped"]["pull_request"]')"
assert_eq "open PR ref: no cluster from an issue + a PR" '{}'    "$(q two 'd["clusters"]')"
assert_eq "open PR ref + repeat: one lookup in total (#84 once)" 1 "$(calls)"
refute_output_grep "open PR ref: the open PR is not looked up"   'issues/301' "$STUB_LOG"

# ── fenced code and #0 are not refs (#14) ───────────────────────────────────
cat > "$T/prs3.json" <<'JSON'
[{"number": 310, "title": "c", "body": "Refs #172\n\n```bash\ngit commit -m 'x (#90)'\n```\n\nalso #0", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
run fence --issues-file "$T/issues.json" --prs-file "$T/prs3.json" --state open --repo o/r
assert_eq "fence: only #172 is covered" '["172"]' "$(q fence 'sorted(d["issue_to_prs"])')"
assert_eq "fence: solo PR"              'null'    "$(q fence 'd["issue_to_prs"]["172"][0]["cluster_members"]')"
assert_eq "fence: no lookups"           0         "$(calls)"

# ── a lookup that fails is said, not guessed ────────────────────────────────
cat > "$T/prs4.json" <<'JSON'
[{"number": 320, "title": "d", "body": "Refs #172, #999, #998, #997", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
printf 'not json\n' > "$T/api/998.json"
printf '{"number": 5, "state": "open"}\n' > "$T/api/997.json"     # answers for another number
run bad --issues-file "$T/issues.json" --prs-file "$T/prs4.json" --state open --repo o/r
assert_eq "failed lookup: still exit 0"                       0 "$RC"
assert_eq "failed lookup: 404, non-JSON and wrong-number are unclassified" '[997, 998, 999]' "$(q bad 'd["dropped"]["unclassified"]')"
assert_eq "failed lookup: an unclassified ref makes no cluster" '{}'  "$(q bad 'd["clusters"]')"
assert_eq "failed lookup: #172 keeps its solo PR"             'null' "$(q bad 'd["issue_to_prs"]["172"][0]["cluster_members"]')"
assert_output_grep "failed lookup: stderr names the ref"      '#999 not classified' "$T/bad.err"

run cap --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state open --repo o/r --max-lookups 1
assert_eq "lookup limit: one call made"                 1 "$(calls)"
assert_eq "lookup limit: the rest are unclassified"     3 "$(q cap 'len(d["dropped"]["unclassified"])')"
assert_output_grep "lookup limit: stderr says why"      'lookup limit 1 reached' "$T/cap.err"
assert_eq "lookup limit: PR #156 still clusters its four listed issues" '[129, 143, 145, 146]' "$(q cap 'd["clusters"]["156"]')"

# ── an open issue outside the fetched list (--label / --limit) is a member ──
api_issue 50 open
cat > "$T/prs5.json" <<'JSON'
[{"number": 330, "title": "e", "body": "Refs #172 and #50", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
run view --issues-file "$T/issues.json" --prs-file "$T/prs5.json" --state open --repo o/r
assert_eq "outside the view: an open issue counts"            '[50, 172]' "$(q view 'd["clusters"]["330"]')"
assert_eq "outside the view: it leads (Step 4 shows the surrogate)" '50'  "$(q view 'd["issue_to_prs"]["172"][0]["leader"]')"

# ── leader rule (#15) ───────────────────────────────────────────────────────
cat > "$T/prs6.json" <<'JSON'
[{"number": 340, "title": "f", "body": "Refs #146 first, then #129", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
run low --issues-file "$T/issues.json" --prs-file "$T/prs6.json" --state open --repo o/r
assert_eq "leader: lowest by default" '129' "$(q low 'd["issue_to_prs"]["146"][0]["leader"]')"
run prim --issues-file "$T/issues.json" --prs-file "$T/prs6.json" --state open --repo o/r --cluster-leader primary
assert_eq "leader: primary = first in the body" '146' "$(q prim 'd["issue_to_prs"]["129"][0]["leader"]')"
run inv --issues-file "$T/issues.json" --prs-file "$T/prs6.json" --state open --repo o/r --cluster-leader newest
assert_eq "leader: an unknown rule falls back to lowest" '129' "$(q inv 'd["issue_to_prs"]["146"][0]["leader"]')"
cat > "$T/prs7.json" <<'JSON'
[{"number": 350, "title": "g", "body": "Refs #83, then #146 and #129", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
# (#368: the body was "After #83: refs #146 and #129" — a sentence, which declares nothing. The case is about
# a PR number standing first among the refs, so it now stands first on a declaring line.)
run primpr --issues-file "$T/issues.json" --prs-file "$T/prs7.json" --state open --repo o/r --cluster-leader primary
assert_eq "leader: primary skips a PR number that comes first" '146' "$(q primpr 'd["issue_to_prs"]["129"][0]["leader"]')"

# ── --state closed / all ────────────────────────────────────────────────────
cat > "$T/closed.json" <<'JSON'
[{"number": 84, "state": "CLOSED"}, {"number": 38, "state": "CLOSED"}]
JSON
cat > "$T/prs8.json" <<'JSON'
[{"number": 360, "title": "h", "body": "Refs #84, #38, #172, #83", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
api_issue 172 open
run cl --issues-file "$T/closed.json" --prs-file "$T/prs8.json" --state closed --repo o/r
assert_eq "--state closed: closed issues are the members" '[38, 84]' "$(q cl 'd["clusters"]["360"]')"
assert_eq "--state closed: the open issue is the other state" '[172]' "$(q cl 'd["dropped"]["other_state"]')"
assert_eq "--state closed: the PR is still dropped"       '[83]'     "$(q cl 'd["dropped"]["pull_request"]')"
cat > "$T/all.json" <<'JSON'
[{"number": 84, "state": "CLOSED"}, {"number": 38, "state": "CLOSED"}, {"number": 172, "state": "OPEN"}]
JSON
run al --issues-file "$T/all.json" --prs-file "$T/prs8.json" --state all --repo o/r
assert_eq "--state all: open and closed issues are members" '[38, 84, 172]' "$(q al 'd["clusters"]["360"]')"
assert_eq "--state all: nothing is the other state"       '[]'       "$(q al 'd["dropped"]["other_state"]')"
assert_eq "--state all: the PR is still dropped"          '[83]'     "$(q al 'd["dropped"]["pull_request"]')"

# ── several PRs on one issue come in PR-number order ────────────────────────
cat > "$T/prs9.json" <<'JSON'
[{"number": 380, "title": "later", "body": "Refs #172", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"},
 {"number": 370, "title": "earlier", "body": "Refs #172 and #90", "isDraft": false, "mergeable": "MERGEABLE", "url": "u"}]
JSON
run multi --issues-file "$T/issues.json" --prs-file "$T/prs9.json" --state open --repo o/r
assert_eq "several PRs: sorted by PR number" '[370, 380]' "$(q multi '[p["number"] for p in d["issue_to_prs"]["172"]]')"
assert_eq "several PRs: cluster and solo side by side" '[[90, 172], null]' "$(q multi '[p["cluster_members"] for p in d["issue_to_prs"]["172"]]')"

# ── usage and input errors ──────────────────────────────────────────────────
run u1 --issues-file "$T/issues.json" --prs-file "$T/prs.json" --repo o/r
assert_eq "usage: missing --state → 64" 64 "$RC"
run u2 --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state merged --repo o/r
assert_eq "usage: unknown --state → 64" 64 "$RC"
run u3 --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state open --repo 'o/r/../x'
assert_eq "usage: --repo that is not OWNER/REPO → 64" 64 "$RC"
assert_eq "usage: a refused --repo makes no call" 0 "$(calls)"
run u4 --issues-file "$T/issues.json" --prs-file "$T/prs.json" --state open --repo o/r --max-lookups many
assert_eq "usage: --max-lookups not a number → 64" 64 "$RC"
printf '{"not": "an array"}\n' > "$T/obj.json"
run u5 --issues-file "$T/obj.json" --prs-file "$T/prs.json" --state open --repo o/r
assert_eq "input: issues file that is not an array → 65" 65 "$RC"
run u6 --issues-file "$T/issues.json" --prs-file "$T/missing.json" --state open --repo o/r
assert_eq "input: unreadable PR file → 65" 65 "$RC"
assert_eq "input: nothing on stdout when it stops" "" "$(cat "$T/u6.json")"

# ── idd-list runs the script and tells the reader what was left out ─────────
assert_output_grep "idd-list: Step 3.5 runs the script"            'python3 "${CLAUDE_PLUGIN_ROOT}/scripts/pr-ref-index.py"' "$SKILL"
assert_output_grep "idd-list: passes the listing's state and repo"   '--state "$STATE" --repo "$GITHUB_REPO"' "$SKILL"
assert_output_grep "idd-list: says issues and PRs share numbers"   'issue 與 PR 共用同一組編號' "$SKILL"
assert_output_grep "idd-list: a failed run stops the PR rows, not the listing" 'PR 子行與 footer 第二行整段不顯示' "$SKILL"
assert_output_grep "idd-list: unclassified refs get a footer line" '個 ref 無法分類' "$SKILL"
assert_output_grep "idd-list: leader comes from pr_info"           "pr_info['leader']" "$SKILL"
refute_output_grep "idd-list: no cluster count over raw refs"      'cluster_members = sorted(refs) if len(refs) >= 2 else None' "$SKILL"
refute_output_grep "idd-list: fallback no longer blames a closed leader in an open listing" 'leader 已 `--state closed` 而當前 list 是 `--state open`' "$SKILL"

print_summary "pr-ref-index"
