#!/usr/bin/env bash
# Test: /idd-list sees that a merged PR already declares an open issue (#581).
#
# The incident: an open issue whose work had been merged was routed to `/idd-diagnose #N` by /idd-list, while
# `/idd-all #N` said `already merged in PR #P -> /idd-close #N` for the same issue minutes later. /idd-list only
# fetched open PRs and never asked scripts/check-existing-work.sh.
#
# Now Step 3.5 calls that helper once for the open issues of the listing (their state and creation time come
# from the listing, `--issues-file`), and scripts/pr-ref-index.py folds the answer into its output. So the
# listing and /idd-all read ONE implementation. This suite checks
#   1. the pipeline on fixtures: the PR the index names is the E3 the helper names when it is asked directly;
#   2. what the index says when the lookup is incomplete, was not run, or does not apply;
#   3. the Step 3.5 block as it stands in the SKILL.md on disk, run under bash (and zsh when there is one);
#   4. the wording of the display rule.
#
# `gh` is a stub that answers `gh api` paths from files and refuses porcelain (#416).
# Usage: bash test.sh   (exit 0 = all pass, 1 = any fail)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$HERE/../../.." && pwd)"
LIB="$PLUGIN_ROOT/scripts/lib"
INDEX="$PLUGIN_ROOT/scripts/pr-ref-index.py"
HELPER="$PLUGIN_ROOT/scripts/check-existing-work.sh"
SKILL="$PLUGIN_ROOT/skills/idd-list/SKILL.md"
CONTRACT="$PLUGIN_ROOT/references/pr-issue-matching.md"
. "$LIB/assert-helpers.sh"

T=$(mktemp -d "${TMPDIR:-/tmp}/idd-list-merged.XXXXXX")
trap 'rm -rf -- "$T"' EXIT
mkdir -p "$T/bin" "$T/fx"

python3 -I - "$T" <<'PY'
import json, sys
T = sys.argv[1]
ISSUE_T, NEWER, MERGED_T = "2026-10-01T00:00:00Z", "2026-10-05T10:00:00Z", "2026-10-06T10:00:00Z"
def rest(n, body, merged):
    return {"number": n, "body": body, "html_url": f"https://x/pull/{n}", "created_at": NEWER,
            "merged_at": MERGED_T if merged else None, "state": "closed" if merged else "open",
            "head": {"ref": f"codex/{n}", "sha": f"sha{n}"}}
merged = [(30, "Closes #12"), (31, "Refs #13"), (33, "Fixes #15"), (34, "done; see #14 for the rest")]
opened = [(32, "Refs #15")]
json.dump([rest(n, b, True) for n, b in merged], open(f"{T}/fx/pulls_closed.json", "w"))
json.dump([rest(n, b, False) for n, b in opened], open(f"{T}/fx/pulls_open.json", "w"))
# #13 was reopened after PR 31 merged: that E3 is excused
json.dump([{"event": "reopened", "created_at": "2026-10-07T00:00:00Z"}], open(f"{T}/fx/events_13.json", "w"))
issues = [12, 13, 14, 15]
for n in issues:
    json.dump({"number": n, "created_at": ISSUE_T, "state": "open"}, open(f"{T}/fx/issue_{n}.json", "w"))
# what Step 2 and Step 2.5 of the skill hold (porcelain field names)
json.dump([{"number": n, "state": "OPEN", "createdAt": ISSUE_T, "title": "t", "labels": [], "body": "", "comments": []}
           for n in issues], open(f"{T}/issues.json", "w"))
json.dump([{"number": n, "title": "t", "body": b, "isDraft": False, "mergeable": "MERGEABLE",
            "headRefName": f"codex/{n}", "createdAt": NEWER, "url": f"https://x/pull/{n}"} for n, b in opened],
          open(f"{T}/prs.json", "w"))
PY
cat > "$T/bin/gh" <<'SHIM'
#!/usr/bin/env bash
echo "$*" >> "$FX/calls.log"
[ "$1" = "api" ] || { echo "unexpected porcelain gh $*" >&2; exit 1; }
path="$2"
case "$path" in
  repos/*/pulls\?*)
    case "$path" in *"&page=1") : ;; *state=closed*) [ ! -f "$FX/fail_later" ] || { echo "boom" >&2; exit 1; }; echo '[]'; exit 0 ;; *) echo '[]'; exit 0 ;; esac
    case "$path" in
      *state=open*)   cat "$FX/pulls_open.json" ;;
      *state=closed*) [ -f "$FX/fail_pr_merged" ] && { echo "boom" >&2; exit 1; }; cat "$FX/pulls_closed.json" ;;
      *) echo "unexpected pulls query $path" >&2; exit 1 ;;
    esac ;;
  repos/*/issues/*/events) n="${path#repos/*/issues/}"; n="${n%/events}"
    [ -f "$FX/events_$n.json" ] && cat "$FX/events_$n.json" || echo '[]' ;;
  repos/*/issues/*) n="${path##*/}"
    [ -f "$FX/issue_$n.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    cat "$FX/issue_$n.json" ;;
  *) echo "unexpected api $path" >&2; exit 1 ;;
esac
SHIM
chmod +x "$T/bin/gh"
export FX="$T/fx"

helper() { PATH="$T/bin:$PATH" bash "$HELPER" --skip-branches "$@"; }
index()  { # index <out-name> [extra args…]
  local name="$1"; shift
  PATH="$T/bin:$PATH" python3 "$INDEX" --issues-file "$T/issues.json" --prs-file "$T/prs.json" --repo test/repo "$@" \
    > "$T/$name.json" 2> "$T/$name.err"
}
count() { if [ -f "$FX/calls.log" ]; then grep -cE "$1" "$FX/calls.log" || true; else echo 0; fi; }   # gh calls that match
q() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps(eval(sys.argv[2], {"d": d}), sort_keys=True))' "$T/$1.json" "$2" 2>&1; }

# ── 1. the pipeline: listing → helper (once) → index ────────────────────────
# spec-example: idd-existing-work-lookup / the listing names the merged PR the helper names
helper --issues-file "$T/issues.json" test/repo > "$T/ew.json" 2> "$T/ew.err"
assert_eq "helper, asked with the listing: exit 0" 0 "$?"
index ok --state open --existing-work-file "$T/ew.json"
assert_eq "index: exit 0" 0 "$?"
assert_eq "index: the merged declaring PR of #12 and of #15" '{"12": [30], "15": [33]}' "$(q ok '{n: [p["number"] for p in v] for n, v in d["merged"].items()}')"
assert_eq "index: it carries the PR's address"            '"https://x/pull/30"' "$(q ok 'd["merged"]["12"][0]["url"]')"
assert_eq "index: an issue reopened after the merge is not listed" 'false' "$(q ok '"13" in d["merged"]')"
assert_eq "index: a merged PR that only mentions the issue is not listed" 'false' "$(q ok '"14" in d["merged"]')"
assert_eq "index: the lookup is complete"                 '{"status": "ok", "unknown": []}' "$(q ok 'd["merged_lookup"]')"
assert_eq "index: the open declaring PR of #15 is still its row" '[32]' "$(q ok '[p["number"] for p in d["issue_to_prs"]["15"]]')"
# the same fixtures, the helper asked the way /idd-all asks it (numbers as arguments, one read per issue)
helper test/repo 12 13 14 15 > "$T/direct.json" 2> "$T/direct.err"
assert_eq "same fixtures: the PR the listing names is the E3 the helper names for /idd-all" 'true' "$(python3 -I -c '
import json, sys
idx, direct = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
want = {n: sorted(e["pr"] for e in v["evidence"] if e["kind"] == "E3" and not e["excused"]) for n, v in direct["issues"].items()}
got = {n: sorted(p["number"] for p in idx["merged"].get(n, [])) for n in direct["issues"]}
print(json.dumps(want == got and want["12"] == [30]))' "$T/ok.json" "$T/direct.json")"
assert_eq "same fixtures: the verdict for #12 is the one /idd-all stops on" '"blocked"' \
  "$(python3 -I -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1]))["issues"]["12"]["verdict"]))' "$T/direct.json")"

# ── 2. an incomplete lookup is said; nothing is guessed ─────────────────────
touch "$FX/fail_pr_merged"
helper --issues-file "$T/issues.json" test/repo > "$T/ew-fail.json" 2> "$T/ew-fail.err"
rm -f "$FX/fail_pr_merged"
index fail --state open --existing-work-file "$T/ew-fail.json"
assert_eq "merged list failed: no merged PR is named" '{}' "$(q fail 'd["merged"]')"
# spectra-scenario: idd-existing-work-lookup / The merged PR list failed and an open PR declares the issue
assert_eq "merged list failed: every open issue without a merged PR is named, #15 too (its open PR makes it blocked, but its merged PRs were not read)" '[[12, 13, 14, 15]]' "$(q fail '[u["issues"] for u in d["merged_lookup"]["unknown"]]')"
assert_eq "merged list failed: with the helper's reason" 'true' "$(q fail '"gh pr list --state merged failed" in d["merged_lookup"]["unknown"][0]["reason"]')"
assert_eq "merged list failed: the open-PR index is still built" '[32]' "$(q fail '[p["number"] for p in d["issue_to_prs"]["15"]]')"

# spectra-scenario: idd-existing-work-lookup / the merged PR list was read for some of the issues / a later page that cannot be read
# the first page (100 merged PRs, down to 2026-10-03) was read, the second was not: #21 is newer than all that was not read
python3 -I - "$T" <<'PY'
import json, sys
T = sys.argv[1]
rest = lambda n, body: {"number": n, "body": body, "html_url": f"https://x/pull/{n}", "created_at": "2026-10-03T00:00:00Z", "merged_at": "2026-10-06T10:00:00Z",
                        "state": "closed", "head": {"ref": f"codex/{n}", "sha": f"sha{n}"}}
json.dump([rest(300, "Closes #24")] + [rest(n, "x") for n in range(299, 200, -1)], open(f"{T}/fx/long.json", "w"))
json.dump([{"number": 40, "body": "Refs #23", "html_url": "https://x/pull/40", "created_at": "2026-10-05T10:00:00Z", "merged_at": None, "state": "open",
            "head": {"ref": "codex/40", "sha": "sha40"}}], open(f"{T}/fx/long_open.json", "w"))
json.dump([{"number": n, "state": "OPEN", "createdAt": c} for n, c in ((21, "2026-10-04T00:00:00Z"), (22, "2026-10-01T00:00:00Z"),
           (23, "2026-10-01T00:00:00Z"), (24, "2026-10-01T00:00:00Z"))], open(f"{T}/issues-long.json", "w"))
PY
mkdir "$T/keep"; mv "$FX/pulls_closed.json" "$FX/pulls_open.json" "$T/keep/"; cp "$FX/long.json" "$FX/pulls_closed.json"; cp "$FX/long_open.json" "$FX/pulls_open.json"; touch "$FX/fail_later"
helper --issues-file "$T/issues-long.json" test/repo > "$T/ew-long.json" 2> "$T/ew-long.err"
mv "$T/keep/pulls_closed.json" "$T/keep/pulls_open.json" "$FX/"; rm -f "$FX/fail_later"
index long --state open --existing-work-file "$T/ew-long.json" --issues-file "$T/issues-long.json"
assert_eq "a later page failed: #24 has its merged PR; #22 and #23 (an open PR blocks it) are named, #21 is not" '[["24"], [[22, 23]]]' \
  "$(q long '[sorted(d["merged"]), [u["issues"] for u in d["merged_lookup"]["unknown"]]]')"
assert_eq "a later page failed: the reason says down to which day the list was read" 'true' "$(q long 'd["merged_lookup"]["unknown"][0]["reason"].endswith("(read down to 2026-10-03)")')"

index norun --state open
assert_eq "no --existing-work-file: status not-run" '"not-run"' "$(q norun 'd["merged_lookup"]["status"]')"
assert_eq "no --existing-work-file: nothing named"  '{}'        "$(q norun 'd["merged"]')"
: > "$T/empty.json"
index empty --state open --existing-work-file "$T/empty.json"
assert_eq "an empty answer (the helper printed nothing): exit 0" 0 "$?"
assert_eq "an empty answer: status unreadable, never ok" '"unreadable"' "$(q empty 'd["merged_lookup"]["status"]')"
printf '{"issues": []}\n' > "$T/shape.json"
index shape --state open --existing-work-file "$T/shape.json"
assert_eq "an answer of another shape: status unreadable" '"unreadable"' "$(q shape 'd["merged_lookup"]["status"]')"
index gone --state open --existing-work-file "$T/absent.json"
assert_eq "an answer file that is not there: status unreadable" '"unreadable"' "$(q gone 'd["merged_lookup"]["status"]')"
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); del d["issues"]["14"]; json.dump(d, open(sys.argv[2], "w"))' "$T/ew.json" "$T/ew-partial.json"
index partial --state open --existing-work-file "$T/ew-partial.json"
assert_eq "an open issue the answer leaves out is unknown, not clear" '[[14]]' "$(q partial '[u["issues"] for u in d["merged_lookup"]["unknown"]]')"
index closed --state closed --existing-work-file "$T/ew.json"
assert_eq "--state closed: the question does not apply" '["not-applicable", {}]' "$(q closed '[d["merged_lookup"]["status"], d["merged"]]')"
index usage --state open --existing-work-file
assert_eq "--existing-work-file without a value → 64" 64 "$?"

# ── 3. the Step 3.5 block of the skill, as it stands on disk ────────────────
python3 -I - "$SKILL" "$T/block.sh" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
step = text.split("\n### Step 3.5", 1)[1].split("\n### Step ", 1)[0]
blocks = re.findall(r"```bash\n(.*?)\n```", step, re.S)
block = next(b for b in blocks if "pr-ref-index.py" in b)
open(sys.argv[2], "w", encoding="utf-8").write(block + '\nprintf "%s\\n" "$PR_INDEX"\n')
PY
assert_true "the Step 3.5 block was found in the skill" "[ -s '$T/block.sh' ]"
run_block() { # run_block <shell> <out-name> <STATE> <shell flag or empty>
  ISSUES_JSON="$(cat "$T/issues.json")" PRS_JSON="$(cat "$T/prs.json")" STATE="$3" GITHUB_REPO=test/repo \
    CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" PATH="$T/bin:$PATH" "$1" $4 "$T/block.sh" > "$T/$2.json" 2> "$T/$2.err"
}
SHELLS="$BASH"
if command -v zsh >/dev/null 2>&1; then SHELLS="$SHELLS $(command -v zsh)"; fi   # the Bash tool runs the user's shell
for sh in $SHELLS; do
  tag=$(basename "$sh")
  flag=""; [ "$tag" != zsh ] || flag="-f"      # -f: no startup files, which may put another gh first on PATH
  rm -f "$FX/calls.log"
  run_block "$sh" "blk-$tag" open "$flag"
  assert_eq "skill block ($tag): exit 0" 0 "$?"
  assert_eq "skill block ($tag): names the merged PR of #12 and of #15" '{"12": [30], "15": [33]}' "$(q "blk-$tag" '{n: [p["number"] for p in v] for n, v in d["merged"].items()}')"
  assert_eq "skill block ($tag): the lookup is complete" '{"status": "ok", "unknown": []}' "$(q "blk-$tag" 'd["merged_lookup"]')"
  assert_eq "skill block ($tag): the PR lists are fetched once each by the helper" '2' "$(count 'pulls\?')"
  assert_eq "skill block ($tag): no issue is read one by one" '0' "$(count 'issues/[0-9]+( |$)')"
  rm -f "$FX/calls.log"
  run_block "$sh" "blkc-$tag" closed "$flag"
  assert_eq "skill block ($tag), --state closed: the helper is not called" '0' "$(count 'pulls\?')"
  assert_eq "skill block ($tag), --state closed: not-applicable" '"not-applicable"' "$(q "blkc-$tag" 'd["merged_lookup"]["status"]')"
  touch "$FX/fail_pr_merged"; run_block "$sh" "blkf-$tag" open "$flag"; rm -f "$FX/fail_pr_merged"
  assert_eq "skill block ($tag), merged list failed: the listing goes on and says which issues" '[[12, 13, 14, 15]]' "$(q "blkf-$tag" '[u["issues"] for u in d["merged_lookup"]["unknown"]]')"
done

# ── 4. the display rule ─────────────────────────────────────────────────────
assert_output_grep "idd-list: calls the one helper"                     'scripts/check-existing-work.sh" --skip-branches --issues-file' "$SKILL"
assert_output_grep "idd-list: a merged issue is told to close"          '→ /idd-close #N (already merged in PR #P)' "$SKILL"
assert_output_grep "idd-list: the rule is a closed list"                '封閉列舉，只有這三列' "$SKILL"
assert_output_grep "idd-list: groups without a command get the note only" '· already merged in PR #P' "$SKILL"
assert_output_grep "idd-list: an incomplete lookup keeps the suggestion and prints the reason" '⚠ merged-PR lookup incomplete for' "$SKILL"
assert_output_grep "idd-list: a lookup that did not run is said"        '⚠ merged-PR lookup not run' "$SKILL"
refute_output_grep "idd-list: no claim that merged PRs are out of scope" 'Merged PR 的「forensics」' "$SKILL"
assert_output_grep "contract: idd-list is listed as a caller of the helper" '`skills/idd-list/SKILL.md` Step 3.5 | 已合併' "$CONTRACT"

print_summary "idd-list-merged-work"
