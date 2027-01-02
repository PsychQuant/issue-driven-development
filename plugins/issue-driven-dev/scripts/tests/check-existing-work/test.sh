#!/usr/bin/env bash
# test.sh — fixture suite for check-existing-work.sh (#366, Spectra change add-existing-work-lookup).
#
# Real git, shimmed gh: the branches, ancestry and tips are a local bare "origin" so stale-merged and E6 are
# decided by git itself; only the GitHub API is faked. Every scenario of the spec idd-existing-work-lookup has a
# test here, and each case builds its own fixtures so one cannot leak into the next.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../check-existing-work.sh"
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/../../lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1; trap 'rm -rf "$W"; git_fixture_cleanup' EXIT
GIT_ENV=(-c user.name=t -c user.email=t@t -c init.defaultBranch=main)

# ── hermetic gh ─────────────────────────────────────────────────────────────
# REST only (#416): the script reads through scripts/lib/gh-rest.sh, so the shim answers `gh api` paths and
# refuses porcelain. Fixtures stay in the porcelain shape the assertions read; the shim serves them in the
# REST shape (head.ref, created_at, lower-case state …), which is exactly what gh-rest has to undo.
FX="$W/fx"; mkdir -p "$W/bin" "$FX"
cat > "$W/bin/gh" <<'SHIM'
#!/usr/bin/env bash
echo "$*" >> "$FX/calls.log"
[ "$1" = "api" ] || { echo "unexpected porcelain gh $*" >&2; exit 1; }
path="$2"
pre=""; db=main; case "$path" in repos/acme/app|repos/acme/app/*) pre=code_ db=trunk ;; esac   # the separate code repository (#861)
size=30; at=1
case "$path" in *per_page=*) size="${path##*per_page=}"; size="${size%%&*}" ;; esac
case "$path" in *"&page="*) at="${path##*&page=}"; at="${at%%&*}" ;; esac
gone=0   # rows of the list that are not in it any more (#955): "$FX/leave_<list>" holds K N: after K reads of the list, N more leave before each read; K N once: N in all; a negative N: that many new ones come in on top
left_since() { # list → sets gone
  local k n once c; [ -f "$FX/leave_$1" ] || return 0
  read -r k n once < "$FX/leave_$1"; c=$(($(grep -cF "${path%%&*}&" "$FX/calls.log") - k))
  [ "$c" -le 0 ] || { [ -z "$once" ] || c=1; gone=$((c * n)); }; }
rest_prs() { # porcelain jsonl → the page of the REST pulls array the query asks for
  left_since "$(basename "$1" .jsonl)"
  if [ -f "$1" ]; then
    jq -s --argjson g "$gone" --argjson a "$(((at - 1) * size))" --argjson b "$((at * size))" '(if $g < 0 then [range(-$g) | {number:(20000 + .), createdAt:"2026-12-01T00:00:00Z", mergedAt:null}] + . else .[$g:] end)[$a:$b] | map({number, body, html_url:.url, created_at:.createdAt, merged_at:.mergedAt,
                state:(if .mergedAt then "closed" else "open" end), head:{ref:.headRefName, sha:.headRefOid}})' "$1"
  else echo '[]'; fi; }
case "$path" in
  repos/*/issues/*/events) n="${path#repos/*/issues/}"; n="${n%/events}"
    [ -f "$FX/fail_events_$n" ] && { echo "boom" >&2; exit 1; }
    [ -f "$FX/events_$n.json" ] && cat "$FX/events_$n.json" || echo '[]' ;;
  repos/*/pulls\?*)
    case "$path" in
      *state=open*)   [ -f "$FX/fail_${pre}pr_open" ] && { echo "boom" >&2; exit 1; }; rest_prs "$FX/pr_${pre}open.jsonl" ;;
      *state=closed*) [ ! -f "$FX/fail_${pre}pr_merged" ] && [ ! -f "$FX/fail_${pre}pr_merged_$at" ] || { echo "boom" >&2; exit 1; }; rest_prs "$FX/pr_${pre}merged.jsonl" ;;
      *) echo "unexpected pulls query $path" >&2; exit 1 ;;
    esac ;;
  repos/*/issues/*) n="${path##*/}"
    [ -f "$FX/issue_$n.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    [ -f "$FX/fail_author" ] && [ "$(grep -c "issues/$n\$" "$FX/calls.log")" -gt 1 ] && { echo "boom" >&2; exit 1; }   # #871: the second read
    jq '{created_at:.createdAt, state:(.state|ascii_downcase), body:.body, author_association:.assoc}' "$FX/issue_$n.json" ;;
  repos/*/*)
    [ -f "$FX/fail_repo_view" ] && { echo "boom" >&2; exit 1; }
    printf '{"full_name":"test/repo","default_branch":"%s"}\n' "$db" ;;
  *) echo "unexpected api $path" >&2; exit 1 ;;
esac
SHIM
chmod +x "$W/bin/gh"
export FX

# ── real git origin ─────────────────────────────────────────────────────────
mkdir -p "$W/origin.git" || exit 1
git_fixture_init "$W/origin.git" --bare -b main
git "${GIT_ENV[@]}" clone -q --template= "$W/origin.git" "$W/work" 2>/dev/null || exit 1
( cd "$W/work" && git "${GIT_ENV[@]}" checkout -q -b main && git "${GIT_ENV[@]}" commit -q --allow-empty -m "init" \
  && git "${GIT_ENV[@]}" push -q origin main 2>/dev/null && git "${GIT_ENV[@]}" remote set-head origin main >/dev/null 2>&1 )

mkbr() { # name message → creates origin branch with one commit on top of main, prints its tip
  ( cd "$W/work" && git "${GIT_ENV[@]}" checkout -q -b "$1" origin/main 2>/dev/null \
    && git "${GIT_ENV[@]}" commit -q --allow-empty -m "$2" && git "${GIT_ENV[@]}" push -q origin "$1" 2>/dev/null \
    && git rev-parse HEAD; git "${GIT_ENV[@]}" checkout -q main )
}

# ── fixture builders ────────────────────────────────────────────────────────
reset_fx() { rm -f "$FX"/*; }
issue() { # n state created [author association] [body]
  jq -n --arg c "$3" --arg s "$2" --arg a "${4:-OWNER}" --arg b "${5:-}" '{createdAt:$c,state:$s,assoc:$a,body:$b}' > "$FX/issue_$1.json"; }
pr() { # state number head headOid created mergedAt body
  jq -n --argjson n "$2" --arg h "$3" --arg o "$4" --arg c "$5" --arg m "$6" --arg b "$7" \
     '{number:$n,headRefName:$h,headRefOid:$o,createdAt:$c,mergedAt:(if $m=="" then null else $m end),body:$b,url:("https://x/pull/"+($n|tostring))}' >> "$FX/pr_$1.jsonl"; }
many() { # state count created [mergedAt]: that many pull requests that say nothing, numbered down from 9999 after those there are
  local n; n=$(cat "$FX/pr_$1.jsonl" 2> /dev/null | wc -l)
  jq -nc --argjson n "$n" --argjson k "$2" --arg c "$3" --arg m "${4:-}" \
     'range($n; $n + $k) | {number:(9999 - .),headRefName:("m/\(.)"),headRefOid:("mo\(.)"),createdAt:$c,mergedAt:(if $m=="" then null else $m end),body:"nothing here",url:"https://x/pull/\(9999 - .)"}' >> "$FX/pr_$1.jsonl"; }
run() { PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$W/work" test/repo "$@" 2>"$W/stderr"; }
field() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2]))' "$1" "$2" 2>/dev/null; }
kinds() { field "$1" "sorted(e['kind'] for e in d['issues']['$2']['evidence'])"; }
verdict() { field "$1" "d['issues']['$2']['verdict']"; }

ISSUE_T=2026-10-01T00:00:00Z; NEWER=2026-10-05T10:00:00Z; OLDER=2026-09-01T00:00:00Z

# ── 1. declared vs mentioned ────────────────────────────────────────────────
reset_fx; issue 258 OPEN $ISSUE_T; issue 265 OPEN $ISSUE_T
pr open 10 "codex/x" aaa $NEWER "" $'Refs #258\n\nbody'
pr open 11 "codex/y" bbb $NEWER "" $'## Recorded, not changed here\n- #265: tabs reads every tab twice'
OUT=$(run 258 265)
assert_eq "declared line → E1" "['E1']" "$(kinds "$OUT" 258)"
assert_eq "declared foreign PR → blocked" "blocked" "$(verdict "$OUT" 258)"
assert_eq "only mentioned → E2" "['E2']" "$(kinds "$OUT" 265)"
assert_eq "only mentioned → not blocked (clear)" "clear" "$(verdict "$OUT" 265)"
# spec-example: idd-pr-hitl-modes / the existing-work check prints no text of a pull request
refute_grep "the answer quotes no word of a pull request's body (#778)" "tabs reads every tab twice" "$OUT"
refute_grep "… not even of a declaring one" "Refs #258" "$OUT"

# ── 2. fenced declaration, cross-repo form, older than the issue ────────────
reset_fx; issue 42 OPEN $ISSUE_T; issue 7 OPEN $ISSUE_T; issue 50 OPEN $ISSUE_T
pr open 12 "codex/f" ccc $NEWER "" $'example:\n```\nCloses #42\n```\n'
pr open 13 "codex/c" ddd $NEWER "" $'Refs codex-pro#7\nsee PsychQuant/foo#7 and #70'
pr open 14 "codex/o" eee $OLDER "" $'Refs #50'
OUT=$(run 42 7 50)
refute_grep "fenced Closes is not E1" "E1" "$(kinds "$OUT" 42)"
assert_eq "cross-repo / longer-number forms do not match #7" "[]" "$(kinds "$OUT" 7)"
assert_eq "PR older than the issue is not reported" "[]" "$(kinds "$OUT" 50)"

# ── 3. branches: other prefix, stale merged, unmerged idd/N ─────────────────
reset_fx; issue 124 OPEN $ISSUE_T; issue 255 OPEN $ISSUE_T; issue 300 OPEN $ISSUE_T
mkbr "codex/119-124-install-contract" "no trailer here" >/dev/null
TIP255=$(mkbr "idd/255-js-fewer-roundtrips" "work for 255")
mkbr "idd/300-x" "work for 300" >/dev/null
pr merged 256 "idd/255-js-fewer-roundtrips" "$TIP255" $NEWER $NEWER "Refs #255"
OUT=$(run 124 255 300)
assert_eq "other-prefix multi-number branch is not reported" "[]" "$(kinds "$OUT" 124)"
refute_grep "stale-merged branch is not E4" "E4" "$(kinds "$OUT" 255)"
assert_eq "unmerged idd/N-* branch → E4" "['E4']" "$(kinds "$OUT" 300)"
assert_eq "E4 alone → resume" "resume" "$(verdict "$OUT" 300)"

# ── 4. E6: Refs in an unmerged commit; not on a stale branch ────────────────
reset_fx; issue 77 OPEN $ISSUE_T; issue 78 OPEN $ISSUE_T
mkbr "feature/x" $'subject\n\nRefs #77' >/dev/null
TIPS=$(mkbr "feature/stale" $'subject\n\nRefs #78')
pr merged 90 "feature/stale" "$TIPS" $NEWER $NEWER "done"
OUT=$(run 77 78)
assert_eq "unmerged commit with Refs → E6" "['E6']" "$(kinds "$OUT" 77)"
assert_eq "E6 alone does not block" "clear" "$(verdict "$OUT" 77)"
assert_eq "Refs on a stale-merged branch is not E6" "[]" "$(kinds "$OUT" 78)"

# ── 4b. the default branch comes from GitHub, not from a possibly stale local origin/HEAD ──
# (found on real data: a clone whose origin/HEAD pointed at an old feature branch reported every commit on main
#  that carried `Refs #N` as E6)
reset_fx; issue 61 OPEN $ISSUE_T
mkbr "idd/999-stale" "unrelated" >/dev/null
( cd "$W/work" && git "${GIT_ENV[@]}" checkout -q main && git "${GIT_ENV[@]}" commit -q --allow-empty -m $'subject\n\nRefs #61' \
  && git "${GIT_ENV[@]}" push -q origin main 2>/dev/null && git "${GIT_ENV[@]}" remote set-head origin idd/999-stale >/dev/null 2>&1 )
OUT=$(run 61)
assert_eq "a Refs commit on the default branch is not E6, even when local origin/HEAD is stale" "[]" "$(kinds "$OUT" 61)"
touch "$FX/fail_repo_view"; OUT=$(run 61)
assert_eq "default branch from GitHub unavailable → falls back to origin/HEAD (here stale → reported, not hidden)" "['E6']" "$(kinds "$OUT" 61)"
rm -f "$FX/fail_repo_view"
( cd "$W/work" && git "${GIT_ENV[@]}" remote set-head origin main >/dev/null 2>&1 )

# ── 5. E3 and the reopen exception ──────────────────────────────────────────
reset_fx; issue 12 OPEN $ISSUE_T
pr merged 20 "codex/m" mmm $NEWER 2026-10-06T00:00:00Z $'Closes #12'
OUT=$(run 12)
assert_eq "merged declaring PR, issue open → E3" "['E3']" "$(kinds "$OUT" 12)"
assert_eq "…and blocked" "blocked" "$(verdict "$OUT" 12)"
printf '[{"event":"reopened","created_at":"2026-10-07T00:00:00Z"}]' > "$FX/events_12.json"
OUT=$(run 12)
assert_eq "reopened after merge → still listed" "['E3']" "$(kinds "$OUT" 12)"
refute_grep "reopened after merge → not blocked" "blocked" "$(verdict "$OUT" 12)"
printf '[{"event":"reopened","created_at":"2026-10-05T00:00:00Z"}]' > "$FX/events_12.json"
OUT=$(run 12)
assert_eq "reopened BEFORE merge does not excuse" "blocked" "$(verdict "$OUT" 12)"
issue 12 CLOSED $ISSUE_T; rm -f "$FX/events_12.json"
OUT=$(run 12)
assert_eq "issue CLOSED → no E3" "[]" "$(kinds "$OUT" 12)"
reset_fx; issue 13 OPEN $ISSUE_T; pr open 21 "codex/q" qqq $NEWER "" 'Refs #13'
: > "$FX/calls.log"; run 13 >/dev/null
refute_grep "timeline is not queried without an E3 hit" "events" "$(cat "$FX/calls.log")"

# ── 6. own PR / foreign PR ──────────────────────────────────────────────────
reset_fx; issue 258 OPEN $ISSUE_T
pr open 30 "idd/258-isolated-bootstrap-test-timeout" ooo $NEWER "" 'Refs #258'
OUT=$(run 258)
assert_eq "own idd/N-* PR → resume" "resume" "$(verdict "$OUT" 258)"
pr open 31 "codex/258-x" ppp $NEWER "" 'Refs #258'
OUT=$(run 258)
# spectra-scenario: idd-existing-work-lookup / Own PR and a foreign declaring PR
assert_eq "own PR plus a foreign declaring PR → blocked" "blocked" "$(verdict "$OUT" 258)"

# ── 6b. E7: the issue's own Current Status names an open pull request (#871) ────────────────────────────────
# spectra-scenario: idd-existing-work-lookup / The issue's Current Status names an open PR / an open PR named in Current Status
# The body of PR 327 says nothing about the issue: before, nothing linked the two, and a run started the work again.
status() { printf '## Problem\n\ntext\n\n---\n\n## Current Status\n\n**Phase**: diagnosed\n%s\n\n### Commits\n- none\n' "$1"; }
e7() { # [author association] body → "<verdict> <kinds>" for issue 387
  issue 387 OPEN $ISSUE_T "$1" "$2"; run 387 > "$W/e7.json"; local o; o=$(cat "$W/e7.json"); printf '%s %s' "$(verdict "$o" 387)" "$(kinds "$o" 387)"; }
said() { field "$(cat "$W/e7.json")" "$1"; }   # of the last e7 call
reset_fx
pr open 327 "idd/266-scan" sss $OLDER "" 'Refs #266'
pr open 328 "idd/387-scan" ttt $NEWER "" 'no reference'
pr open 329 "codex/z" uuu $NEWER "" 'Refs #387'
OPENS=$(cat "$FX/pr_open.jsonl"); jq -c 'select(.number != 329)' <<<"$OPENS" > "$FX/pr_open.jsonl"
pr merged 330 "x/m" vvv $NEWER $NEWER 'nothing'
for l in '**PR**: #327' '**PR**: #327 (draft)' '- **PR**：#327' '**PR**: test/repo#327' '**PR**: https://github.com/test/repo/pull/327' \
         '**PR**: [#327](https://github.com/test/repo/pull/327)' '**PR**: #330, #327' '**PR**: #330、#327' \
         '**PR**: [PR #327](https://github.com/test/repo/pull/327), draft' '**PR**: <https://github.com/test/repo/pull/327>' '**PR**: **#327**' \
         '**PR**: https://github.com/test/repo/pull/327/files' '**PR**: ~~#330~~ #327' '**PR**: ~~#330~~, #327' '**PR**: <!-- open --> #327' \
         '**PR**: PR #327' '**PR**: PR: #327' '**PR**: draft #327' '**PR**: Draft PR #327' '**PR**: open #327' '**PR**: `#327`' '**PR**: (#327)' \
         '**PR**: （#327）' '**PR**: [#327]' '**PR**: __#327__' '**PR**: _#327_, draft' '**PR**: __test/repo#327__' '**PR**: `test/repo#327`' \
         '**PR**: draft (https://github.com/test/repo/pull/327)' '**PR**: PR #330, PR #327' '**PR**: (#330), (#327)'; do
  assert_eq "E7: $l → blocked" "blocked ['E7']" "$(e7 OWNER "$(status "$l")")"
done
assert_eq "E7: … its ref, branch and address are there" "PR #327|idd/266-scan|https://x/pull/327" \
  "$(said "'|'.join(d['issues']['387']['evidence'][0][k] for k in ('ref','head','url'))")"
assert_grep "E7: … the reason names it" "PR #327 (E7)" "$(said "d['issues']['387']['reason']")"
for a in MEMBER COLLABORATOR; do assert_eq "E7: an issue by a $a counts" "blocked ['E7']" "$(e7 $a "$(status '**PR**: #327')")"; done
assert_eq "E7: a CRLF body" "blocked ['E7']" "$(e7 OWNER "$(status '**PR**: #327' | sed $'s/$/\r/')")"
# only the references the value starts with are read: a number further on is about something else. When it is an open pull
# request, the reason says that it was not counted; nobody is left to find that out from a second pull request
LEFT="PR #327 (on the **PR** line of issue #387, not counted: the line does not start with it)"
for l in '**PR**: none yet, wait for #327 to merge' '**PR**: (none) <!-- not #327 -->' '**PR**: ~~#327~~ (superseded)' '**PR**: ~#327~' \
         '**PR**: <!-- #327 -->' '**PR**: #330 (stacked on #327)' '**PR**: #330 (after a review), #327' '**PR**: #330, then #327' '**PR**: [see](https://github.com/other/repo/pull/327)' '**PR**:' \
         '**PR**: opened after #327' '**PR**: PRs #327' '**PR**: draft of https://github.com/test/repo/pull/327' '**PR**: [#327](https://github.com/other/repo/pull/327)' '**PR**: [#327](https://git.example/test/repo/pull/327)' \
         '**PR**: `other/repo#327`' '**PR**: test/repo_#327' '**PR**: other/_test/repo#327' '**PR**: (none, #327 is next)'; do
  assert_eq "E7: $l → nothing" "clear []" "$(e7 OWNER "$(status "$l")")"
  case "$l" in *'to merge'|*'on #327)'|*'), #327'|*'then #327'|*'after #327'|*'PRs #327'|*'draft of '*|*'is next)') want="$LEFT" ;; *) want="" ;; esac
  assert_eq "E7: … $([ -n "$want" ] && echo "and the reason names it" || echo "and no reason")" "$want" "$(said "d['issues']['387']['reason']")"
done
assert_eq "E7: a line of nested brackets is read in no time (anyone can write one)" "clear []" \
  "$(issue 387 OPEN $ISSUE_T NONE "$(status "**PR**: $(printf '[[](%.0s' $(seq 1 60))")"; OUT=$(PATH="$W/bin:$PATH" timeout 60 bash "$SCRIPT" --cwd "$W/work" test/repo 387 2>/dev/null); printf '%s %s' "$(verdict "$OUT" 387)" "$(kinds "$OUT" 387)")"
: > "$FX/calls.log"; e7 OWNER "$(status '**PR**: none yet, wait for #327')" >/dev/null
assert_eq "E7: … a pull request that is not counted costs no second read of the issue" 1 "$(grep -c 'issues/387$' "$FX/calls.log")"
assert_eq "E7: the issue's own PR, stacked on another → resume with its own alone" "resume ['E7'] PR #328" \
  "$(e7 OWNER "$(status '**PR**: #328 (stacked on #327)')") $(said "d['issues']['387']['evidence'][0]['ref']")"
assert_eq "E7: … the reason names both, and which one was not counted" "PR #328 (E7); $LEFT" "$(said "d['issues']['387']['reason']")"
assert_eq "E7: the issue's own idd/N-* branch → resume" "resume ['E7']" "$(e7 OWNER "$(status '**PR**: #328')")"
# anyone can open an issue, and its author can edit its body: shown, and it decides nothing
for a in NONE CONTRIBUTOR; do
  assert_eq "E7: an issue by a $a is shown only" "clear ['E7']" "$(e7 $a "$(status '**PR**: #327')")"
  assert_eq "E7: … and says that it does not count" "False" "$(said "d['issues']['387']['evidence'][0]['trusted']")"
  # three callers print the verdict and the reason alone
  assert_eq "E7: … the reason names the PR, so that a caller shows it" \
    "PR #327 (E7, shown only: the author of issue #387 cannot write to the repository)" "$(said "d['issues']['387']['reason']")"
done
touch "$FX/fail_author"; : > "$FX/calls.log"
assert_eq "E7: the author cannot be read → listed, and unknown, not clear" "unknown ['E7']" "$(e7 OWNER "$(status '**PR**: #327')")"
assert_grep "E7: … the reason says so" "the author of issue #387 could not be read; what its body names (PR #327) was not counted" "$(said "d['issues']['387']['reason']")"
assert_eq "E7: … and errors names the failed read once, which is no limit" "['the author of issue #387 could not be read; what its body names (PR #327) was not counted'] []" "$(said "'%s %s' % (d['errors'], d['limits'])")"
# spectra-scenario: idd-existing-work-lookup / a read about one issue failed / the author of an issue that has work of its own
# with a branch of its own the verdict is resume: the failed read stands in errors all the same
assert_eq "E7: the author cannot be read, and the issue has a branch of its own → resume" "resume ['E4', 'E7']" "$(git -C "$W/work" push -q origin main:refs/heads/idd/387-own 2> /dev/null; : > "$FX/calls.log"; e7 OWNER "$(status '**PR**: #327')")"
assert_grep "E7: … errors says that something was not read" "the author of issue #387 could not be read" "$(said "d['errors']")"
git -C "$W/work" push -q origin :idd/387-own 2> /dev/null
# errors is of the whole call: what could not be read about one issue decides nothing about the next one
issue 388 OPEN $ISSUE_T; : > "$FX/calls.log"; run 387 388 > "$W/e7.json"
assert_eq "E7: … another issue of the same call is judged by itself" "unknown clear" "$(verdict "$(cat "$W/e7.json")" 387) $(verdict "$(cat "$W/e7.json")" 388)"
rm -f "$FX/fail_author" "$FX/issue_388.json"
for l in '**PR**: #330' '**PR**: #999' '**PR**: other/repo#327' '**PR**: https://github.com/other/repo/pull/327' '**PR**: #3270' \
         '**PRs**: #327' 'the PR is #327' '- `1a2b3c4` fix: x (#327)'; do
  assert_eq "E7: $l → nothing" "clear []" "$(e7 OWNER "$(status "$l")")"
done
assert_eq "E7: the line outside Current Status → nothing" "clear []" "$(e7 OWNER $'## Problem\n\n**PR**: #327\n\n## Current Status\n\n**Phase**: x\n\n## Notes\n**PR**: #327')"
assert_eq "E7: a quoted or fenced Current Status → nothing" "clear []" "$(e7 OWNER $'> ## Current Status\n**PR**: #327\n```\n## Current Status\n**PR**: #327\n```')"
: > "$FX/calls.log"; e7 OWNER "$(status '**PR**: #330')" >/dev/null
assert_eq "E7: with no open PR named, the issue is read once" 1 "$(grep -c 'issues/387$' "$FX/calls.log")"
printf '%s\n' "$OPENS" > "$FX/pr_open.jsonl"
assert_eq "E7: a PR that declares the issue and is further on the line: E1 alone, nothing about the line" "blocked ['E1']" "$(e7 OWNER "$(status '**PR**: none yet, see #329')")"
assert_eq "E7: a PR that declares the issue is E1 alone, not listed twice" "blocked ['E1']" "$(e7 OWNER "$(status '**PR**: #329')")"
# a listing has neither the author nor a body that was read for this: --issues-file does not look for E7
issue 387 OPEN $ISSUE_T OWNER "$(status '**PR**: #327')"; jq -c 'select(.number != 329)' <<<"$OPENS" > "$FX/pr_open.jsonl"
printf '[{"number":387,"state":"OPEN","createdAt":"%s","body":"## Current Status\\n**PR**: #327"}]' "$ISSUE_T" > "$W/list.json"
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/list.json" test/repo 2>/dev/null)
assert_eq "E7: not looked for in an issue taken from --issues-file" "clear []" "$(verdict "$OUT" 387) $(kinds "$OUT" 387)"
assert_grep "idd-all: the outcome text of a blocking E7" "E1 與 E7 → \`existing PR #P\`" "$(cat "$HERE/../../../skills/idd-all/SKILL.md")"
assert_grep "idd-diagnose: the evidence kinds of the template hold E7" "E1/E2/E3/E4/E6/E7" "$(cat "$HERE/../../../skills/idd-diagnose/SKILL.md")"

# ── 7. failure and truncation are unknown, never clear ──────────────────────
reset_fx; issue 9 OPEN $ISSUE_T; touch "$FX/fail_pr_open"
OUT=$(run 9); rc=$?
assert_exit "gh failure still produces a result (exit 0)" 0 $rc
assert_eq "gh failure → unknown" "unknown" "$(verdict "$OUT" 9)"
assert_true "gh failure carries a reason" "[ -n \"$(field "$OUT" "d['issues']['9'].get('reason','')")\" ]"
reset_fx; issue 9 OPEN $ISSUE_T
many open 1000 $NEWER
OUT=$(run 9)
assert_eq "open list at its limit → truncated" "True" "$(field "$OUT" "d['truncated']")"
assert_eq "…and an issue without evidence is unknown, not clear" "unknown" "$(verdict "$OUT" 9)"
# the open list is read on past its first page too (#955): with one page, more than 100 open PRs left no issue an answer
reset_fx; issue 9 OPEN $ISSUE_T; many open 116 $NEWER
assert_eq "#955: 116 open PRs are read whole" "clear|[]|False" "$(OUT=$(run 9); printf '%s|%s|%s' "$(verdict "$OUT" 9)" "$(field "$OUT" "d['errors']")" "$(field "$OUT" "d['truncated']")")"
pr open 77 m/x mox $NEWER "" "Refs #9"
assert_eq "#955: … and the one that declares the issue is found behind the first hundred" "blocked|['E1']" "$(OUT=$(run 9); printf '%s|%s' "$(verdict "$OUT" 9)" "$(kinds "$OUT" 9)")"

# ── 7b. the merged list is read down to the oldest issue asked about (#471, #955) ──────────────────────────────
# spec-example: idd-existing-work-lookup / the merged list at its limit is bounded by the issue's creation time
# The merged list is read newest-created first. E3 never reports a PR created before the issue, so when the
# oldest PR read was created before the issue, no unread merged PR could have been reported for it.
merged_pages() { grep -c 'pulls?state=closed' "$FX/calls.log"; }
answer() { printf '%s|%s|%s' "$(verdict "$OUT" "$1")" "$(field "$OUT" "d['errors']")" "$(field "$OUT" "d['truncated']")"; }
CUT_AT() { printf "merged PR list reached its limit (%s); read down to %s, older merged PRs were not checked" "$1" "$2"; }
reset_fx; issue 9 OPEN $ISSUE_T; many merged 150 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#471: the oldest PR of the first page was created before the issue → clear, no error, and the result says the list was cut" "clear|[]|True" "$(answer 9)"
assert_eq "#955: … and one page is read, no more" "1" "$(merged_pages)"
assert_grep "#471: … a note says why the cut does not matter for this issue" "created before #9" "$(field "$OUT" "d.get('notes')")"
# the PRs were created before the issue and merged after it: the bound is the creation time, not the merge time
reset_fx; issue 9 OPEN $ISSUE_T; pr merged 9999 m/0 mo0 $NEWER $NEWER "Refs #9"; many merged 2 $NEWER $NEWER; many merged 97 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#471: covered issue with a declaring merged PR is judged on the evidence → blocked, by E3" "blocked|['E3']" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)"
# spectra-scenario: idd-existing-work-lookup / An issue older than the first hundred merged pull requests / the merged list is read down to the issue
reset_fx; issue 9 OPEN $ISSUE_T; many merged 250 $NEWER $NEWER; many merged 100 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#955: 250 merged PRs newer than the issue, then older ones: read on to page 3 → clear, no error" "clear|[]|True|3" "$(answer 9)|$(merged_pages)"
reset_fx; issue 9 OPEN $ISSUE_T; many merged 200 $NEWER $NEWER; pr merged 77 m/x mox $NEWER $NEWER "Refs #9"; many merged 100 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#955: a declaring merged PR behind the first hundred is found → blocked, by E3" "blocked|['E3']" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)"
reset_fx; issue 9 OPEN $ISSUE_T; many merged 1100 $NEWER $NEWER
OUT=$(run 9)
assert_eq "#955: 1100 merged PRs newer than the issue: 1000 are read, then unknown, and the error says how far it read" "unknown|['$(CUT_AT 1000 2026-10-05)']|True|11" "$(answer 9)|$(merged_pages)"
assert_eq "#955: … with the same words as the reason, and as a limit" "$(CUT_AT 1000 2026-10-05)|['$(CUT_AT 1000 2026-10-05)']" "$(field "$OUT" "d['issues']['9']['reason']")|$(field "$OUT" "d['limits']")"
# the last PR read was created in the issue's own second: it could be reported, so an unread one of that second could too
reset_fx; issue 9 OPEN $ISSUE_T; many merged 99 $NEWER $NEWER; many merged 2 $ISSUE_T $NEWER; many merged 99 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#955: the first page ends in the issue's own second: one more page is read" "clear|2" "$(verdict "$OUT" 9)|$(merged_pages)"
reset_fx; issue 9 OPEN $ISSUE_T; many merged 999 $NEWER $NEWER; many merged 2 $ISSUE_T $NEWER
assert_eq "#471: the oldest PR read at the limit was created at the issue's own second → unknown" "unknown" "$(verdict "$(run 9)" 9)"
# PRs closed without a merge are in the same list: they bound it too, and it is read on until a hundred merged ones were seen
reset_fx; issue 9 OPEN $ISSUE_T; many merged 60 $NEWER $NEWER; many merged 40 $OLDER; many merged 200 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#955: a page with 40 PRs closed without a merge: read on for the head commits of 100 merged ones" "clear|[]|True|2" "$(answer 9)|$(merged_pages)"
# … and they do not count toward the limit; the pages have one of their own
reset_fx; issue 9 OPEN $ISSUE_T; many merged 1100 $NEWER; many merged 150 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#955: 1100 PRs closed without a merge since the issue do not use up the limit of 1000 merged ones" "clear|[]|14" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")|$(merged_pages)"
reset_fx; issue 9 OPEN $ISSUE_T; many merged 3100 $NEWER
OUT=$(run 9); CUT="['merged PR list reached its limit (30 pages of closed PRs); read down to 2026-10-05, older merged PRs were not checked']"
assert_eq "#955: 3100 of them: reading stops after 30 pages, and that is a limit too" "unknown|$CUT|$CUT|30" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")|$(merged_pages)"
# the order is not the one the bound needs (an older-created PR before a newer one): no exemption
reset_fx; issue 9 OPEN $ISSUE_T; many merged 1 $OLDER $NEWER; many merged 1099 $NEWER $NEWER; many merged 100 $OLDER $NEWER
OUT=$(run 9)
assert_eq "#471: a list that is not newest-created first → unknown, after the limit" "unknown|11" "$(verdict "$OUT" 9)|$(merged_pages)"
assert_grep "#471: … and says the order was not the expected one" "not ordered newest-created first" "$(field "$OUT" "d['errors']")"
# two issues in one call: the older one decides how far is read, and at the limit it alone is not covered
reset_fx; issue 8 OPEN 2026-08-01T00:00:00Z; issue 9 OPEN $ISSUE_T; many merged 1100 $OLDER $NEWER
OUT=$(run 9 8)
assert_eq "#471: in one call, the issue older than every PR read → unknown, the newer one → clear, and the errors name the cut" \
  "unknown|clear|['$(CUT_AT 1000 2026-09-01)']" "$(verdict "$OUT" 8)|$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")"
# a page that cannot be read: what was read before it still counts
reset_fx; issue 8 OPEN 2026-08-01T00:00:00Z; issue 9 OPEN $ISSUE_T; many merged 300 $OLDER $NEWER; touch "$FX/fail_pr_merged_2"
OUT=$(run 9 8)
assert_eq "#955: the second page fails: the issue the first page covers is answered, the older one is unknown" "clear|unknown" "$(verdict "$OUT" 9)|$(verdict "$OUT" 8)"
assert_eq "#955: … and it is a failed read with the day it got to, not a limit" "['gh pr list --state merged failed: pr-list failed: boom (read down to 2026-09-01)']|[]" "$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
assert_eq "#955: … only the older one says that its merged list was not read whole" "None|gh pr list --state merged failed: pr-list failed: boom (read down to 2026-09-01)" \
  "$(field "$OUT" "d['issues']['9'].get('merged_unread')")|$(field "$OUT" "d['issues']['8'].get('merged_unread')")"
rm "$FX/fail_pr_merged_2"; touch "$FX/fail_pr_merged"; OUT=$(run 9 8)
assert_eq "#955: the first page fails: each issue says that its merged list was not read" "gh pr list --state merged failed: pr-list failed: boom|gh pr list --state merged failed: pr-list failed: boom" \
  "$(field "$OUT" "d['issues']['9'].get('merged_unread')")|$(field "$OUT" "d['issues']['8'].get('merged_unread')")"
assert_eq "#955: the first page fails: both are unknown" "unknown|unknown|1|[]" "$(verdict "$OUT" 9)|$(verdict "$OUT" 8)|$(field "$OUT" "len(d['errors'])")|$(field "$OUT" "d['limits']")"
# a PR that is closed while the list is read moves the others down: the next page repeats some
reset_fx; issue 9 OPEN $ISSUE_T; many merged 98 2026-10-06T00:00:00Z $NEWER
pr merged 500 m/x mox $NEWER $NEWER "Refs #9"; pr merged 499 m/y moy 2026-10-04T00:00:00Z $NEWER "x"; many merged 100 $OLDER $NEWER
echo "1 -1 once" > "$FX/leave_pr_merged"; OUT=$(run 9)
assert_eq "#955: PRs that two pages hold count once, and the order is still the expected one" "blocked|['E3']|[]|2" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)|$(field "$OUT" "d['errors']")|$(merged_pages)"
# spectra-scenario: idd-existing-work-lookup / a row leaves a list between two pages / what is read when rows leave the list
# a PR that leaves the list while it is read (a closed one that is reopened, an open one that is closed) moves the others up: the
# rows that came first on the next page are on none
for gone in 1 2 40; do
  reset_fx; issue 9 OPEN $ISSUE_T; many merged 100 $NEWER $NEWER; pr merged 77 m/x mox $NEWER $NEWER "Refs #9"; many merged 150 $OLDER $NEWER
  echo "1 $gone once" > "$FX/leave_pr_merged"; OUT=$(run 9)
  assert_eq "#955: $gone closed PR(s) reopened after the first page was read: the one that moved up is found" "blocked|['E3']|[]" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)|$(field "$OUT" "d['errors']")"
done
reset_fx; issue 9 OPEN $ISSUE_T; issue 5 OPEN 2026-11-01T00:00:00Z; many merged 100 $NEWER $NEWER; many merged 900 $OLDER $NEWER; echo "1 90" > "$FX/leave_pr_merged"; OUT=$(run 9 5)
assert_eq "#955: a list that never holds still: unknown, a failed read and no limit; an issue the first page covers is answered" \
  "unknown|clear|['gh pr list --state merged failed: the list changed while it was read (read down to 2026-10-05)']|[]" "$(verdict "$OUT" 9)|$(verdict "$OUT" 5)|$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
reset_fx; issue 9 OPEN $ISSUE_T; many open 100 $NEWER; pr open 77 m/x mox $NEWER "" "Refs #9"; many open 40 $NEWER; echo "1 2 once" > "$FX/leave_pr_open"
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$W/work" --pr-limit 1000 test/repo 9 2>"$W/stderr")
assert_eq "#955: open PRs merged between two pages of the open list: the one that moved up is found" "blocked|['E1']|[]" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)|$(field "$OUT" "d['errors']")"
# the exception of the merged list is none of the open one
reset_fx; issue 9 OPEN $ISSUE_T; many open 1001 $OLDER
assert_eq "#471: the open list at its limit is still unknown, whatever the creation times" "unknown" "$(verdict "$(run 9)" 9)"

# ── 7c. more of the two lists, and which errors are a limit of the helper (#940) ───────────────────────────────
# spectra-scenario: idd-existing-work-lookup / a caller tells a limit from a failed read / a list that was cut and one that could not be read
run_more() { PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$W/work" --pr-limit "$1" test/repo 9 2>"$W/stderr"; }
reset_fx; issue 9 OPEN $ISSUE_T
many merged 150 $NEWER $NEWER
OUT=$(run_more 100); CUT="['$(CUT_AT 100 2026-10-05)']"
assert_eq "#940: 150 merged PRs newer than the issue, --pr-limit 100: unknown, and the limit is in errors and in limits" "unknown|$CUT|$CUT" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
OUT=$(run_more 1000)
assert_eq "#940: … read whole with --pr-limit 1000: clear, and both are empty" "clear|[]|[]" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
OUT=$(run 9)
assert_eq "#955: … and without --pr-limit, which reads the merged list as far" "clear|[]|[]" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
touch "$FX/fail_pr_open"; OUT=$(run_more 1000)
assert_eq "#940: an open list that cannot be read is an error and no limit" "unknown|1|[]" "$(verdict "$OUT" 9)|$(field "$OUT" "len(d['errors'])")|$(field "$OUT" "d['limits']")"
for bad in 99 10001 x ""; do
  run_more "$bad" > /dev/null; assert_exit "#940: --pr-limit '$bad' is a usage error (exit 2)" 2 $?
done

# ── 8. one fetch for the whole call ─────────────────────────────────────────
reset_fx; issue 1 OPEN $ISSUE_T; issue 2 OPEN $ISSUE_T; issue 3 OPEN $ISSUE_T
run 1 2 3 >/dev/null
assert_eq "open PR list fetched once for three issues" "1" "$(grep -c 'pulls?state=open' "$FX/calls.log")"
assert_eq "merged PR list fetched once for three issues" "1" "$(grep -c 'pulls?state=closed' "$FX/calls.log")"
refute_grep_re "no porcelain call reaches gh (#416)" '^(pr|issue|repo) ' "$(cat "$FX/calls.log")"
assert_eq "one entry per issue" "['1', '2', '3']" "$(field "$(run 1 2 3)" "sorted(d['issues'])")"

# ── 8b. a read that failed for one issue says nothing about the others of the call (#954) ─────────────────────
# spectra-scenario: idd-existing-work-lookup / one issue of a call cannot be read / one read that fails among several issues
reset_fx; issue 1 OPEN $ISSUE_T; issue 3 OPEN $ISSUE_T    # no issue_2.json: reading it fails
OUT=$(run 2 1 3)
assert_eq "#954: an issue that cannot be read is unknown, those after it are answered" "unknown|clear|clear" "$(verdict "$OUT" 2)|$(verdict "$OUT" 1)|$(verdict "$OUT" 3)"
assert_eq "#954: … and errors names that read, limits does not" "1|True|[]" "$(field "$OUT" "len(d['errors'])")|$(field "$OUT" "d['errors'][0].startswith('gh issue view 2 failed')")|$(field "$OUT" "d['limits']")"
jq -n '{state:"OPEN",body:""}' > "$FX/issue_2.json"; OUT=$(run 2 1)
assert_eq "#954: an answer without a creation time is one that cannot be read" "unknown|clear" "$(verdict "$OUT" 2)|$(verdict "$OUT" 1)"
reset_fx; issue 1 OPEN $ISSUE_T; issue 3 OPEN $ISSUE_T; pr merged 21 x/1 mo1 $NEWER $NEWER "Refs #3"; touch "$FX/fail_events_3"
OUT=$(run 3 1)
assert_eq "#954: the reopenings of an issue cannot be read: it is blocked, the one after it is clear" "blocked|clear|1" "$(verdict "$OUT" 3)|$(verdict "$OUT" 1)|$(field "$OUT" "len(d['errors'])")"
assert_eq "#954: … and the entry says that its events were not read" "[(False, True)]" "$(field "$OUT" "[(e['excused'], e.get('events_unread')) for e in d['issues']['3']['evidence']]")"
rm "$FX/fail_events_3"; echo '<html>' > "$FX/events_3.json"; OUT=$(run 3 1)
assert_eq "#954: … the same when the answer cannot be read" "blocked|1|[True]" "$(verdict "$OUT" 3)|$(field "$OUT" "len(d['errors'])")|$(field "$OUT" "[e.get('events_unread') for e in d['issues']['3']['evidence']]")"
echo '[]' > "$FX/events_3.json"; OUT=$(run 3 1)
assert_eq "#954: … and nothing of it when they were read" "blocked|0|[None]" "$(verdict "$OUT" 3)|$(field "$OUT" "len(d['errors'])")|$(field "$OUT" "[e.get('events_unread') for e in d['issues']['3']['evidence']]")"

# ── 9. usage ────────────────────────────────────────────────────────────────
PATH="$W/bin:$PATH" bash "$SCRIPT" >/dev/null 2>&1; assert_exit "no arguments → exit 2" 2 $?
PATH="$W/bin:$PATH" bash "$SCRIPT" test/repo abc >/dev/null 2>&1; assert_exit "non-numeric issue → exit 2" 2 $?

# ── 10. wiring: every consumer calls the helper, in the right place, with no private matcher (tasks 3.2 to 3.6) ──
SK="$HERE/../../../skills"
line() { grep -n -F -m1 -- "$2" "$1" | cut -d: -f1; }                      # first line number of a fixed string
section() { awk -v a="$2" -v b="$3" 'index($0,a)==1{f=1} f&&index($0,b)==1&&!index($0,a){exit} f' "$1"; }
before() { [ -n "$1" ] && [ -n "$2" ] && [ "$1" -lt "$2" ]; }

ALL="$SK/idd-all/SKILL.md"; CHAIN="$SK/idd-all-chain/SKILL.md"; IMPL="$SK/idd-implement/SKILL.md"
DIAG="$SK/idd-diagnose/SKILL.md"; CLOSE="$SK/idd-close/SKILL.md"
assert_true "idd-all: the check precedes the PR-mode branch setup" 'before "$(line "$ALL" "#### Step 0.5.1: Existing-work check")" "$(line "$ALL" "**PR mode branch setup**")"'
assert_grep "idd-all: calls the helper" "check-existing-work.sh" "$(section "$ALL" "#### Step 0.5.1" "**PR mode branch setup**")"
assert_grep "idd-all: tells idd-implement the check is done" "--existing-work-checked" "$(cat "$ALL")"
assert_grep "idd-all: prints the verdict (the model only sees Bash output)" 'echo "→ Existing work' "$(section "$ALL" "#### Step 0.5.1" "**PR mode branch setup**")"
assert_true "idd-all-chain: the check precedes the cap preflight" 'before "$(line "$CHAIN" "#### Step 0.4.1: Existing-work check")" "$(line "$CHAIN" "#### Step 0.4.5")"'
assert_grep "idd-all-chain: calls the helper" "check-existing-work.sh" "$(section "$CHAIN" "#### Step 0.4.1" "#### Step 0.4.5")"
assert_true "idd-implement: the check precedes tree-lock" 'before "$(line "$IMPL" "### Step 0.37: Existing-work check")" "$(line "$IMPL" "### Step 0.4: Tree-lock")"'
assert_true "idd-implement: the check follows the actionability gate" 'before "$(line "$IMPL" "### Step 0.35")" "$(line "$IMPL" "### Step 0.37")"'
assert_grep "idd-implement: honours --existing-work-checked" '--existing-work-checked' "$(section "$IMPL" "### Step 0.37" "### Step 0.4: Tree-lock")"
assert_grep "idd-implement: the flag is in the argument hint" '[--existing-work-checked]' "$(grep -m1 '^argument-hint:' "$IMPL")"
DSEC="$(section "$DIAG" "### Step 1.6: Existing work" "### Step 2: ")"
assert_grep "idd-diagnose: calls the helper" "check-existing-work.sh" "$DSEC"
assert_grep "idd-diagnose: says it never stops" "絕不停止" "$DSEC"
refute_grep_re "idd-diagnose: no abort or exit in the step" '(^|[^A-Za-z])(abort|exit [0-9])' "$(printf '%s\n' "$DSEC" | grep -v '^\*\*\|^診斷是唯讀')"
assert_grep "idd-diagnose: the Diagnosis template has the section" "### Existing work" "$(cat "$DIAG")"
CSEC="$(section "$CLOSE" "### Step 1.5: PR Gate Check" "### Step 1.55")"
assert_grep "idd-close: Step 1.5 calls the helper" "check-existing-work.sh" "$CSEC"
refute_grep "idd-close: Step 1.5 has no private open-PR search" 'gh pr list --repo "$GITHUB_REPO" --state open' "$CSEC"
assert_grep "idd-close: refuses when the open PR list is unknown" "fail-closed" "$CSEC"
assert_grep "idd-close: Step 1.55 keeps its own matching (not migrated)" 'gh pr list --repo "$GITHUB_REPO" --state merged' "$(section "$CLOSE" "### Step 1.55" "### Step 1.6")"

# ── 11. a lookup that observed nothing is never read as an answer (skill snippets, executed) ──
# Each skill's own first bash block is run, not grepped. Two shapes of the same defect:
#   (a) the helper crashes (no stdout). `|| EW_JSON=""` handed jq an empty input, and jq given no input prints
#       nothing, so `// "unknown"` never fired and the verdict came out EMPTY: no row of the table, not unknown.
#   (b) idd-close Step 1.5 when `gh issue view` fails: the issue gets no evidence at all, the gate only refused on
#       open-PR list errors, so an open PR declaring the issue was never matched and the gate passed.
snippet() { printf '%s\n' "$1" | awk '/^```bash/{f=1; next} f&&/^```/{exit} f'; }
CRASH="$W/crashroot"; mkdir -p "$CRASH/scripts"
printf '#!/usr/bin/env bash\nexit 1\n' > "$CRASH/scripts/check-existing-work.sh"
cp "$HERE/../../block-values.py" "$CRASH/scripts/"   # #414: the idd-implement and idd-all-chain blocks check their own values
crashed() { # prelude section → what the skill prints when the helper produced no output
  # #414: a block that carries its values as placeholders gets them filled in; the others still read the prelude
  CLAUDE_PLUGIN_ROOT="$CRASH" CWD="$W/work" GITHUB_REPO=test/repo PATH="$W/bin:$PATH" bash -c "$1
$(snippet "$2" | sed -e "s|'<N …>'|'5'|" -e "s|'<OWNER/REPO>'|'test/repo'|" -e "s|'<CWD>'|'$W/work'|")" _ 2>&1; }
assert_grep "idd-all: a crashed lookup prints verdict=unknown" "verdict=unknown" \
  "$(crashed 'IN_CHAIN=""; N=5' "$(section "$ALL" "#### Step 0.5.1" "**PR mode branch setup**")")"
assert_grep "idd-all-chain: a crashed lookup prints verdict=unknown" "verdict=unknown" \
  "$(crashed 'ROOT_ISSUES_SORTED=(5)' "$(section "$CHAIN" "#### Step 0.4.1" "#### Step 0.4.5")")"
assert_grep "idd-implement: a crashed lookup prints verdict=unknown" "verdict=unknown" \
  "$(crashed 'ISSUE_NUMBERS=(5)' "$(section "$IMPL" "### Step 0.37" "### Step 0.4: Tree-lock")")"
assert_grep "idd-diagnose: a crashed lookup prints verdict=unknown" "verdict=unknown" "$(crashed 'NUMBER=5' "$DSEC")"

reset_fx                                    # no issue_5.json → `gh issue view 5` fails
pr open 20 "codex/z" ccc $NEWER "" $'Refs #5\n\nbody'
CLOSE_OUT=$(HOME="$W" CLAUDE_PLUGIN_ROOT="$HERE/../../.." WORKDIR="$W/work" GITHUB_REPO=test/repo NUMBER=5 PATH="$W/bin:$PATH" \
  bash -c "$(snippet "$CSEC")" 2>&1); CLOSE_RC=$?
assert_eq "idd-close: an issue the lookup could not read does not pass the PR gate" 1 "$CLOSE_RC"
assert_grep "idd-close: and says why" "refusing to close" "$CLOSE_OUT"

# ── the branch lookup can be skipped (#547) ─────────────────────────────────
# spec-example: idd-existing-work-lookup / the branch lookup can be skipped
NR="$W/noremote"; git_fixture_init "$NR" -b main; ( cd "$NR" && git "${GIT_ENV[@]}" commit -q --allow-empty -m init )
BR="$W/badremote"; git_fixture_init "$BR" -b main; ( cd "$BR" && git "${GIT_ENV[@]}" commit -q --allow-empty -m init )
git -C "$BR" remote add origin "$W/no-such-origin.git"
runin() { PATH="$W/bin:$PATH" bash "$SCRIPT" "$@" 2>"$W/stderr"; }
reset_fx; issue 61 OPEN $ISSUE_T
pr open 30 "codex/a" fff $NEWER "" $'Refs #61\n\nbody'
OUT=$(runin --cwd "$BR" test/repo 61)
assert_grep "an origin that cannot be fetched, no flag → git fetch failed" "git fetch failed" "$(field "$OUT" "d['errors']")"
assert_eq "… no notes field" "False" "$(field "$OUT" "'notes' in d")"
assert_eq "… the open PR is E1" "['E1']" "$(kinds "$OUT" 61)"
OUT=$(runin --cwd "$NR" --skip-branches test/repo 61)
refute_grep "no remote, --skip-branches → no git fetch failed" "git fetch failed" "$(field "$OUT" "d['errors']")"
assert_grep "… notes say the branch lookup was skipped" "branch lookup skipped" "$(field "$OUT" "d.get('notes')")"
assert_eq "… the open PR is still E1" "['E1']" "$(kinds "$OUT" 61)"
OUT=$(runin --skip-branches --cwd "$NR" test/repo 61)
assert_eq "… the flag before --cwd works too" "['E1']" "$(kinds "$OUT" 61)"
# spectra-scenario: idd-existing-work-lookup / a new issue in a repository without a remote / a clone without a remote
reset_fx; issue 62 OPEN $ISSUE_T
OUT=$(runin --cwd "$NR" test/repo 62)
assert_eq "no remote, no flag, nothing there → clear, not unknown (#552)" "clear|[]" "$(verdict "$OUT" 62)|$(field "$OUT" "d['errors']")"
assert_grep "… notes say why nothing was fetched" "no remote" "$(field "$OUT" "d.get('notes')")"
( cd "$NR" && git "${GIT_ENV[@]}" checkout -q -b idd/62-x && git "${GIT_ENV[@]}" commit -q --allow-empty -m w && git "${GIT_ENV[@]}" checkout -q main )
OUT=$(runin --cwd "$NR" test/repo 62); assert_eq "… an own branch with work of an earlier run → resume" "resume" "$(verdict "$OUT" 62)"
( cd "$NR" && git "${GIT_ENV[@]}" merge -q idd/62-x )
OUT=$(runin --cwd "$NR" test/repo 62); assert_eq "… and once it is merged into the local default branch → clear" "clear" "$(verdict "$OUT" 62)"
touch "$FX/fail_repo_view"   # PR #853 review: GitHub does not name the default branch; the local main is used
OUT=$(runin --cwd "$NR" test/repo 62); assert_eq "… also when GitHub does not name the default branch: not resume (unknown, the lookup failed)" "unknown|[]" "$(verdict "$OUT" 62)|$(field "$OUT" "[e['kind'] for e in d['issues']['62']['evidence']]")"
rm -f "$FX/fail_repo_view"
reset_fx; issue 61 OPEN $ISSUE_T
pr open 30 "codex/a" fff $NEWER "" $'Refs #61\n\nbody'
touch "$FX/fail_pr_open"
OUT=$(runin --cwd "$NR" --skip-branches test/repo 61)
assert_grep "no remote, --skip-branches, the open PR list fails → reported" "--state open" "$(field "$OUT" "d['errors']")"
assert_grep "… notes still say the branch lookup was skipped" "branch lookup skipped" "$(field "$OUT" "d.get('notes')")"
assert_eq "… verdict unknown" "unknown" "$(verdict "$OUT" 61)"
rm -f "$FX/fail_pr_open"

# idd-close Step 1.5 passes --skip-branches only when archive-ref says local
OPTP="$W/opted"; mkdir -p "$OPTP/.claude/.idd"; git_fixture_init "$OPTP/code" -b main
( cd "$OPTP/code" && git "${GIT_ENV[@]}" checkout -q -b master && git "${GIT_ENV[@]}" commit -q --allow-empty -m init )
printf '%s\n' '{"spec_archive": {"code": {"ref": "local", "branch": "master"}}}' > "$OPTP/.claude/.idd/local.json"
OPT_OUT=$(HOME="$W" CLAUDE_PLUGIN_ROOT="$HERE/../../.." WORKDIR="$OPTP/code" GITHUB_REPO=test/repo NUMBER=61 PATH="$W/bin:$PATH" \
  bash -c "$(snippet "$CSEC")
printf 'EWNOTES=%s\\n' \"\$(printf '%s' \"\$EW_JSON\" | jq -c '.notes // []')\"
printf 'OPENPRS=%s\\n' \"\$(printf '%s' \"\$OPEN_PRS\" | jq -c '[.[].number]')\"" 2>&1)
assert_grep "idd-close: in a repository opted into its local branch, Step 1.5 says the branch lookup was skipped" \
  "branch lookup skipped" "$OPT_OUT"
NOPT_OUT=$(HOME="$W" CLAUDE_PLUGIN_ROOT="$HERE/../../.." WORKDIR="$BR" GITHUB_REPO=test/repo NUMBER=61 PATH="$W/bin:$PATH" \
  bash -c "$(snippet "$CSEC")
printf 'EWNOTES=%s\\n' \"\$(printf '%s' \"\$EW_JSON\" | jq -c '.notes // []')\"" 2>&1)
refute_grep "idd-close: in a repository not opted in, Step 1.5 does not skip the branch lookup" "branch lookup skipped" "$NOPT_OUT"
assert_grep "idd-close: Step 1.5 asks archive-ref" 'spec-change.py" archive-ref' "$CSEC"
# idd-547-fix1: the helper itself received --skip-branches (its notes say so), and the open PR still reaches the gate
assert_grep "idd-close: in local mode the helper ran with --skip-branches (its notes say so)" "branch lookup skipped" \
  "$(printf '%s\n' "$OPT_OUT" | sed -n 's/^EWNOTES=//p')"
assert_eq "idd-close: … and the open PR declaring the issue still reaches the gate" "[30]" \
  "$(printf '%s\n' "$OPT_OUT" | sed -n 's/^OPENPRS=//p')"
assert_eq "idd-close: not opted in → the helper ran without the flag (no notes)" "[]" \
  "$(printf '%s\n' "$NOPT_OUT" | sed -n 's/^EWNOTES=//p')"
runin --cwd "$NR" --cwd "$BR" test/repo 61 >/dev/null; RC_DUP=$?
# idd-547-fix2: a logging git in front of the real one shows what the helper ran.
REALGIT=$(command -v git); mkdir -p "$W/gitlog"
printf '#!/bin/sh\necho "$*" >> "%s/gitlog/calls"\nexec "%s" "$@"\n' "$W" "$REALGIT" > "$W/gitlog/git"
python3 -c 'import os,sys; os.chmod(sys.argv[1], 0o755)' "$W/gitlog/git"
TR="$W/tracked"; git "${GIT_ENV[@]}" clone -q "$W/origin.git" "$TR" 2>/dev/null
mkbr "idd/61-x" "work for 61" >/dev/null; git -C "$TR" fetch -q origin
reset_fx; issue 61 OPEN $ISSUE_T
: > "$W/gitlog/calls"
OUT=$(PATH="$W/gitlog:$W/bin:$PATH" bash "$SCRIPT" --cwd "$TR" --skip-branches test/repo 61 2>"$W/stderr")
refute_grep "--skip-branches runs no git fetch" "fetch" "$(cat "$W/gitlog/calls")"
refute_grep "--skip-branches lists no remote-tracking branches" "refs/remotes/origin" "$(cat "$W/gitlog/calls")"
assert_eq "--skip-branches: a tracking ref idd/61-x is not read as E4" "[]" "$(kinds "$OUT" 61)"
: > "$W/gitlog/calls"
OUT=$(PATH="$W/gitlog:$W/bin:$PATH" bash "$SCRIPT" --cwd "$TR" test/repo 61 2>"$W/stderr")
assert_grep "without the flag the helper fetches" "fetch" "$(cat "$W/gitlog/calls")"
assert_eq "… and reads idd/61-x as E4" "['E4']" "$(kinds "$OUT" 61)"
# archive-ref answers error (spec_archive is a list): Step 1.5 does not pass the flag
ERRP="$W/errconf"; mkdir -p "$ERRP/.claude/.idd"; git_fixture_init "$ERRP/code" -b main
( cd "$ERRP/code" && git "${GIT_ENV[@]}" commit -q --allow-empty -m init )
printf '%s\n' '{"spec_archive": ["code"]}' > "$ERRP/.claude/.idd/local.json"
ERR_OUT=$(HOME="$W" CLAUDE_PLUGIN_ROOT="$HERE/../../.." WORKDIR="$ERRP/code" GITHUB_REPO=test/repo NUMBER=61 PATH="$W/bin:$PATH" \
  bash -c "$(snippet "$CSEC")
printf 'EWNOTES=%s\\n' \"\$(printf '%s' \"\$EW_JSON\" | jq -c '.notes // []')\"" 2>&1)
# idd-547-fix3: --skip-branches with gh repo view failing does not read origin/HEAD in --cwd
touch "$FX/fail_repo_view"; : > "$W/gitlog/calls"
OUT=$(PATH="$W/gitlog:$W/bin:$PATH" bash "$SCRIPT" --cwd "$TR" --skip-branches test/repo 61 2>"$W/stderr")
refute_grep "--skip-branches with gh repo view failing reads no origin/HEAD" "refs/remotes/origin/HEAD" "$(cat "$W/gitlog/calls")"
refute_grep "… and adds no default-branch error (the default branch is not needed)" "default branch" "$(field "$OUT" "d['errors']")"
refute_grep "… nor asks GitHub for it" "repo view" "$(field "$OUT" "d['errors']")"
refute_grep "… runs no git fetch (idd-547-fix4)" "fetch" "$(cat "$W/gitlog/calls")"
assert_grep "… notes say the branch lookup was skipped (idd-547-fix4)" "branch lookup skipped" "$(field "$OUT" "d.get('notes')")"
assert_eq "… none open (idd-547-fix4)" "[]" "$(kinds "$OUT" 61)"
rm -f "$FX/fail_repo_view"
refute_grep "idd-close: archive-ref answers error → Step 1.5 does not pass --skip-branches" "--skip-branches" \
  "$(printf '%s\n' "$ERR_OUT" | sed -n 's/^EWNOTES=//p')"
assert_eq "a repeated --cwd is a usage error (exit 2)" 2 "$RC_DUP"

# ── a branch that is only in the clone (PR #773 review) ─────────────────────
# spec-example: idd-existing-work-lookup / a branch that was never pushed is resumed
LC="$W/localonly"; git "${GIT_ENV[@]}" clone -q "$W/origin.git" "$LC" 2>/dev/null
lbr() { git "${GIT_ENV[@]}" -C "$LC" checkout -q -b "$1" origin/main; [ -z "${2:-}" ] || git "${GIT_ENV[@]}" -C "$LC" commit -q --allow-empty -m "$2"; git -C "$LC" rev-parse HEAD; }
reset_fx; for n in 701 702 703 70 704; do issue $n OPEN $ISSUE_T; done
lbr idd/701-stopped "fix: half done (#701)" > /dev/null; lbr idd/702-empty > /dev/null
pr merged 90 "idd/703-done" "$(lbr idd/703-done "fix: merged (#703)")" $NEWER $NEWER "nothing"
git "${GIT_ENV[@]}" -C "$LC" checkout -q -B main origin/main
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$LC" test/repo 701 702 703 70 2>"$W/stderr")
assert_eq "a local idd/701-… with a commit: resume" "resume" "$(verdict "$OUT" 701)"
assert_eq "… as E4, which names the branch and says that it is local" "E4 idd/701-stopped True local branch idd/701-stopped" \
  "$(field "$OUT" "'%s %s %s %s' % tuple(d['issues']['701']['evidence'][0][k] for k in ('kind','branch','local','ref'))")"
assert_eq "a local branch without a commit of its own is no work: clear" "clear" "$(verdict "$OUT" 702)"
assert_eq "a local leftover of a merged pull request: clear" "clear" "$(verdict "$OUT" 703)"
assert_eq "#70 is not #701: clear" "clear" "$(verdict "$OUT" 70)"
git "${GIT_ENV[@]}" -C "$LC" push -q origin idd/701-stopped 2>/dev/null
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$LC" test/repo 701 2>"$W/stderr")
assert_eq "once pushed it is reported once, as the remote branch" "['branch idd/701-stopped']" "$(field "$OUT" "[e['ref'] for e in d['issues']['701']['evidence']]")"
git "${GIT_ENV[@]}" -C "$LC" push -q origin :idd/701-stopped 2>/dev/null
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --cwd "$LC" --skip-branches test/repo 701 2>"$W/stderr")
assert_eq "--skip-branches reads no local branch either" "clear" "$(verdict "$OUT" 701)"

# ── --issues-file: a caller that already listed the issues hands their state and creation time over (#581) ──
# spec-example: idd-existing-work-lookup / issue metadata from a listing gives the same answer without a read per issue
reset_fx; for n in 12 14 16 17 18; do issue $n OPEN $ISSUE_T; done
pr merged 30 "codex/a" m30 $NEWER $NEWER "Closes #12"
pr merged 31 "codex/b" m31 $NEWER $NEWER "Refs #16"
pr open 32 "codex/c" o32 $NEWER "" "Refs #14"
python3 -I - "$W/listing.json" "$ISSUE_T" <<'PY'
import json, sys
t = sys.argv[2]
json.dump([{"number": 12, "state": "OPEN", "createdAt": t, "title": "x", "body": "b"},
           {"number": 14, "state": "open", "createdAt": t},
           {"number": 16, "state": "CLOSED", "createdAt": t},
           {"number": 17, "state": "OPEN"}], open(sys.argv[1], "w"))
PY
runf() { PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/listing.json" test/repo "$@" 2>"$W/stderr"; }
seen() { if [ -f "$FX/calls.log" ]; then grep -cE "$1" "$FX/calls.log" || true; else echo 0; fi; }   # gh calls that match
views() { seen "issues/$1( |\$)"; }
PLAIN=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches test/repo 12 14 17 2>"$W/stderr")
rm -f "$FX/calls.log"
OUT=$(runf); RC_F=$?
assert_eq "--issues-file without numbers: exit 0" 0 "$RC_F"
assert_eq "… asks about every OPEN issue of the file, and no closed one" "['12', '14', '17']" "$(field "$OUT" "sorted(d['issues'])")"
assert_eq "… the merged declaring PR is the E3 of #12" "[30]" "$(field "$OUT" "[e['pr'] for e in d['issues']['12']['evidence'] if e['kind'] == 'E3']")"
assert_eq "… every issue gets the answer it gets without the file" "True" \
  "$(python3 -I -c 'import json,sys; a,b=json.loads(sys.argv[1]),json.loads(sys.argv[2]); print(a["issues"] == b["issues"])' "$OUT" "$PLAIN")"
assert_eq "… #12 is not read again: the file has its state and creation time" 0 "$(views 12)"
assert_eq "… nor is #14 (the state is read in any letter case)" 0 "$(views 14)"
assert_eq "… #17 has no creation time in the file, so it is read as before" 1 "$(views 17)"
rm -f "$FX/calls.log"
OUT=$(runf 12 18)
assert_eq "--issues-file with numbers: only those are asked" "['12', '18']" "$(field "$OUT" "sorted(d['issues'])")"
assert_eq "… a number the file does not hold is read as before" 1 "$(views 18)"
assert_eq "… a number the file holds is not" 0 "$(views 12)"
python3 -I -c 'import json,sys; json.dump([{"number": 16, "state": "CLOSED", "createdAt": sys.argv[2]}], open(sys.argv[1], "w"))' "$W/closed-only.json" "$ISSUE_T"
rm -f "$FX/calls.log"
OUT=$(PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/closed-only.json" test/repo 2>"$W/stderr"); RC_F=$?
assert_eq "a file without an OPEN issue: exit 0, no issue in the answer" "0 {}" "$RC_F $(field "$OUT" "d['issues']")"
assert_eq "… and no PR list was fetched" 0 "$(seen 'pulls')"
printf 'not json\n' > "$W/bad.json"
PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/bad.json" test/repo >/dev/null 2>"$W/stderr"
assert_eq "a file that is not JSON is a usage error (exit 2)" 2 "$?"
printf '{"number": 12}\n' > "$W/bad.json"
PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/bad.json" test/repo >/dev/null 2>"$W/stderr"
assert_eq "a file that is not an array is a usage error (exit 2)" 2 "$?"
PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches --issues-file "$W/absent.json" test/repo 12 >/dev/null 2>"$W/stderr"
assert_eq "a file that cannot be read is a usage error (exit 2)" 2 "$?"
PATH="$W/bin:$PATH" bash "$SCRIPT" --skip-branches test/repo >/dev/null 2>"$W/stderr"
assert_eq "no number and no file is still a usage error (exit 2)" 2 "$?"

# ── a separate code repository (#861) ───────────────────────────────────────
# spec-example: idd-existing-work-lookup / the pull requests of a separate code repository
CO="$W/hub/acme/app"; mkdir -p "$CO"; git_fixture_init "$CO" --bare -b trunk
git "${GIT_ENV[@]}" clone -q --template= "$CO" "$W/code" 2>/dev/null; C="$W/code"
cg() { git -C "$C" "${GIT_ENV[@]}" "$@"; }
cg checkout -q -b trunk; cg commit -q --allow-empty -m A; cg push -q origin trunk 2>/dev/null
crun() { PATH="$W/bin:$PATH" IDD_CLOSE_STAGE_TEST=1 bash "$SCRIPT" --cwd "$C" "$@" test/repo $NUMS 2>"$W/stderr"; }
S1=$(printf '1%.0s' $(seq 40)); S2=$(printf '2%.0s' $(seq 40)); S3=$(printf '3%.0s' $(seq 40))
reset_fx; for n in 11 12 13 14 15; do issue $n OPEN $ISSUE_T; done; NUMS="11 12 13 14 15"
pr code_open 5 "codex/x" $S1 $NEWER "" "Refs test/repo#11"
pr code_open 6 "codex/y" $S1 $NEWER "" $'Refs #12\n\nsee test/repo#13'
pr code_open 7 "codex/z" $S1 $OLDER "" "Refs test/repo#14"
pr code_merged 8 "codex/w" $S2 $NEWER $NEWER "Closes Test/Repo#15"
OUT=$(crun)
assert_eq "code repository: an open PR that declares OWNER/REPO#N blocks" "blocked ['E1']" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
assert_eq "… the evidence names that repository" "PR acme/app#5 acme/app" "$(field "$OUT" "d['issues']['11']['evidence'][0]['ref'] + ' ' + d['issues']['11']['evidence'][0]['repo']")"
assert_eq "… a bare #N there is that repository's own number" "clear []" "$(verdict "$OUT" 12) $(kinds "$OUT" 12)"
assert_eq "… a mention is shown and does not block" "clear ['E2']" "$(verdict "$OUT" 13) $(kinds "$OUT" 13)"
assert_eq "… a PR older than the issue is not reported" "clear []" "$(verdict "$OUT" 14) $(kinds "$OUT" 14)"
assert_eq "… a merged declaring PR blocks an open issue" "blocked ['E3']" "$(verdict "$OUT" 15) $(kinds "$OUT" 15)"
assert_eq "… its open list was read once for the five issues" 1 "$(grep -c 'repos/acme/app/pulls?state=open' "$FX/calls.log")"
assert_eq "… and its merged list once" 1 "$(grep -c 'repos/acme/app/pulls?state=closed' "$FX/calls.log")"

# spec-example: idd-existing-work-lookup / the branches of a separate code repository are judged by that repository
NUMS=11; reset_fx; issue 11 OPEN $ISSUE_T
cg commit -q --allow-empty -m B; cg branch idd/11; cg commit -q --allow-empty -m C; cg push -q origin trunk 2>/dev/null
assert_eq "code repository: idd/N that its default branch (trunk, not main) contains is no evidence" "clear []" "$(OUT=$(crun); echo "$(verdict "$OUT" 11) $(kinds "$OUT" 11)")"
cg checkout -q -B idd/11 trunk; cg commit -q --allow-empty -m topic; cg push -q origin idd/11 2>/dev/null; TOPIC=$(cg rev-parse HEAD); cg checkout -q trunk
OUT=$(crun); assert_eq "… a branch with a commit of its own is work to resume" "resume ['E4']" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
touch "$FX/fail_code_pr_open"; OUT=$(crun)
assert_eq "… while that repository's PR list cannot be read the verdict is unknown, the evidence stays" "unknown ['E4']" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
assert_grep "… and the reason names the lookup" "the open pull requests of origin (acme/app) could not be read" "$(field "$OUT" "d['issues']['11']['reason']")"
pr code_merged 21 "codex/w" $S2 $NEWER $NEWER "Closes test/repo#11"
OUT=$(crun)
assert_eq "… the merged list is read all the same: its declaring PR blocks" "blocked ['E3', 'E4']" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
rm -f "$FX/pr_code_merged.jsonl" "$FX/fail_code_pr_open"; touch "$FX/fail_code_pr_merged"; pr code_open 22 "codex/w" $S2 $NEWER "" "Refs test/repo#11"
assert_eq "… and the other way round: the open PR blocks when the merged list cannot be read" "blocked ['E1', 'E4']" "$(OUT=$(crun); echo "$(verdict "$OUT" 11) $(kinds "$OUT" 11)")"
rm -f "$FX/pr_code_open.jsonl" "$FX/fail_code_pr_merged"; touch "$FX/fail_code_pr_open"
pr open 20 "codex/x" aaa $NEWER "" "Refs #11"
assert_eq "… a pull request that certainly blocks still blocks" "blocked" "$(verdict "$(crun)" 11)"
rm -f "$FX/fail_code_pr_open" "$FX/pr_open.jsonl"
printf '[{"event":"reopened","created_at":"2026-10-09T00:00:00Z"}]' > "$FX/events_11.json"
pr code_merged 9 "idd/11" "$TOPIC" $NEWER $NEWER "Refs test/repo#11"
OUT=$(crun)
assert_eq "code repository: squashed and reopened: the merged PR is shown, its leftover branch is not work to resume" "clear ['E3']" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
rm -f "$FX/pr_code_merged.jsonl"; pr code_merged 9 "idd/11" "$TOPIC" $OLDER $OLDER "an older pull request, no reference"
OUT=$(crun)
assert_eq "code repository: a leftover of a PR merged before the issue is not work to resume either" "clear []" "$(verdict "$OUT" 11) $(kinds "$OUT" 11)"
OUT=$(crun --skip-branches)
assert_eq "--skip-branches does not look at origin" "[]" "$(kinds "$OUT" 11)"
# spec-example: idd-existing-work-lookup / a list of the code repository that is cut
# a list there that is cut for the oldest issue of the call is whole for a newer one, as when that one is asked about alone (#954)
reset_fx; issue 8 OPEN 2026-08-01T00:00:00Z; issue 9 OPEN $ISSUE_T; NUMS="8 9"; many code_open 1100 $OLDER; OUT=$(crun)
assert_eq "code repository: a list that is cut leaves only the issues older than what was read unknown (#954)" "unknown|clear" "$(verdict "$OUT" 8)|$(verdict "$OUT" 9)"
CUT="['the open pull requests of origin (acme/app) were not read whole']"
assert_eq "… and errors and limits name it once" "$CUT|$CUT" "$(field "$OUT" "d['errors']")|$(field "$OUT" "d['limits']")"
NUMS=9; OUT=$(crun); assert_eq "… and the newer one alone gets the same answer, without an error" "clear|[]" "$(verdict "$OUT" 9)|$(field "$OUT" "d['errors']")"
NUMS=9; reset_fx; issue 9 OPEN $ISSUE_T; many code_open 100 $NEWER; pr code_open 77 "codex/w" $S2 $NEWER "" "Refs test/repo#9"; many code_open 40 $NEWER
echo "1 2 once" > "$FX/leave_pr_code_open"; OUT=$(crun)
assert_eq "code repository: PRs closed between two pages of its open list: the one that moved up is found, once (#955)" "blocked|['E1']|[]" "$(verdict "$OUT" 9)|$(kinds "$OUT" 9)|$(field "$OUT" "d['errors']")"
NUMS=11; reset_fx; issue 11 OPEN $ISSUE_T
cg remote set-url origin https://gitlab.example/acme/app.git; OUT=$(crun)
assert_grep "origin on another host: a note says its pull requests were not looked at" "were not looked at" "$(field "$OUT" "' '.join(d.get('notes', []))")"

print_summary "check-existing-work"
