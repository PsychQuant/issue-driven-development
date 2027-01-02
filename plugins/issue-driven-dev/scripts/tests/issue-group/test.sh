#!/usr/bin/env bash
# issue-group suite (#914) — scripts/issue-group.py asks every issue of a group (/idd-all #a #b --one-pr) what the
# steps that start work ask of one issue, and one issue that is held back holds the whole group back.
#
# gh is a stub on PATH that answers the REST reads from $FX/<n>.json and $FX/<n>.comments.json. check-existing-work.sh
# has a suite of its own; here it is a stub in a copy of scripts/, which prints $FX/work.json, except in the last part,
# where the real one runs against a real origin. The gate is the real actionability-gate.sh, except in the rows that ask
# what issue-group.py makes of its answer.
# spectra-scenario: idd-all-issue-group / One issue of the group cannot go / what is asked of each issue of a group
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../.." && pwd)"
. "$SCRIPTS/lib/assert-helpers.sh"
. "$SCRIPTS/lib/git-fixture-helpers.sh"
git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1; trap 'rm -rf "$W"; git_fixture_cleanup' EXIT
export FX="$W/fx"; mkdir -p "$W/bin" "$FX" "$W/copy" "$W/clone"
unset CLAUDE_CODE_REMOTE

cat > "$W/bin/gh" <<'SHIM'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FX/calls.log"
[ "$1" = api ] || { echo "unexpected gh $*" >&2; exit 1; }
path="$2"; jq=""; while [ $# -gt 0 ]; do [ "$1" != --jq ] || jq="$2"; shift; done
answer() { if [ -n "$jq" ]; then jq -r "$jq" "$1"; else cat "$1"; fi; }
case "$path" in
  user) echo me ;;
  repos/o/r/issues/*/events) echo '[]' ;;
  repos/o/r/issues/*/comments*) n="${path#repos/o/r/issues/}"; n="${n%%/*}"
    [ ! -e "$FX/$n.comments-fail" ] || { echo "gh: HTTP 502" >&2; exit 1; }; answer "$FX/$n.comments.json" ;;
  repos/o/r/issues/*) n="${path##*/}"; [ -f "$FX/$n.json" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }; answer "$FX/$n.json" ;;
  repos/o/r/pulls\?*state=open*page=1) cat "$FX/pulls.json" 2>/dev/null || echo '[]' ;;
  repos/o/r/pulls\?*) echo '[]' ;;
  repos/o/r) echo '{"full_name":"o/r","default_branch":"main"}' ;;
  *) echo "unexpected api $path" >&2; exit 1 ;;
esac
SHIM
chmod +x "$W/bin/gh"; export PATH="$W/bin:$PATH"

cp -R "$SCRIPTS/lib" "$SCRIPTS/issue-group.py" "$SCRIPTS/tracker-check.py" "$SCRIPTS/actionability-gate.sh" \
  "$SCRIPTS/block-values.py" "$SCRIPTS/latest-diagnosis.py" "$W/copy/"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" > "$FX/work.args"\ncat "$FX/work.json" 2>/dev/null; exit "$(cat "$FX/work.rc" 2>/dev/null || echo 0)"\n' > "$W/copy/check-existing-work.sh"

# issue <n> [state] [label] [Blocking entry] [tier] [type] — an issue with a Diagnosis by the owner
issue() {
  python3 - "$FX/$1" "$1" "${2:-open}" "${3:-}" "${4:-(none)}" "${5:-Simple}" "${6:-bug}" <<'PY'
import json, sys
path, n, state, label, blocking, tier, kind = sys.argv[1:8]
body = f"text\n\n### Blocking\n- {blocking}\n"
json.dump({"number": int(n), "state": state, "title": "t", "labels": [{"name": label}] if label else [], "body": body,
           "body_html": f"<p>text</p><h3>Blocking</h3><ul><li>{blocking}</li></ul>", "created_at": "2026-10-01T00:00:00Z"}, open(path + ".json", "w"))
diag = f"## Diagnosis\n\n### Type\n{kind}\n\n### Complexity\n{tier}\n"
json.dump([{"id": 1, "node_id": "x", "html_url": "u", "user": {"login": "me", "type": "User"}, "author_association": "OWNER", "created_at": "2026-10-02T00:00:00Z",
            "updated_at": "2026-10-02T00:00:00Z", "body": diag, "body_html": "<h2>Diagnosis</h2>"}], open(path + ".comments.json", "w"))
PY
}
work() { # <n>=<verdict>[:evidence JSON objects] … — what the stubbed lookup answers
  python3 - "$FX/work.json" "$@" <<'PY'
import json, sys
out = {}
for arg in sys.argv[2:]:
    n, rest = arg.split("=", 1)
    verdict, _, ev = rest.partition(":")
    out[n] = {"verdict": verdict, "reason": "r", "evidence": json.loads("[" + ev + "]")}
json.dump({"issues": out}, open(sys.argv[1], "w"))
PY
}
fresh() { rm -rf "$FX"; mkdir -p "$FX"; issue 80; issue 82; issue 8; work 80=clear 82=clear 8=clear; }
start() { OUT=$(python3 "$W/copy/issue-group.py" start --cwd "$W/clone" --repo o/r --issue 80 --others "82 8" 2>"$W/err"); RC=$?; }
diagnosed() { OUT=$(python3 "$W/copy/issue-group.py" diagnosed --repo o/r --issue 80 --others "82 8" 2>"$W/err"); RC=$?; }
line() { printf '%s\n' "$OUT" | grep "^group #$1: "; }
held_row() { # name exit-and-issue-line (of the issue held back) — the others are still answered, and the group does not go
  assert_eq "$1" "3|$3" "$RC|$(line "$2")"
  assert_eq "$1: every issue has its line, and the last one holds the group back" "3|→ Group: not run. Held back: #$2 — nothing is started for any issue of it" \
    "$(printf '%s\n' "$OUT" | grep -c '^group #')|$(printf '%s\n' "$OUT" | tail -n 1)"
}
E4='{"kind":"E4","ref":"branch idd/80-x","branch":"idd/80-x"}'
OURS='{"kind":"E1","ref":"PR #9","pr":9,"head":"idd/80-x","own":false,"fork":false}'

echo "── before the branch is made"
fresh; start
assert_eq "every issue is free: the group goes" "0|3|→ Group: 3 issues go on in one pull request; #80 is the main issue" "$RC|$(printf '%s\n' "$OUT" | grep -c ': go$')|$(printf '%s\n' "$OUT" | tail -n 1)"
assert_eq "the lookup is asked once, for all of them" "--cwd $W/clone o/r 80 82 8" "$(cat "$FX/work.args")"
fresh; issue 82 closed; start; held_row "an issue that is closed" 82 "group #82: held back — it is not open"
fresh; issue 8 open epic; start; held_row "a tracker" 8 "group #8: held back — it is a tracker: the issues it lists carry the work"
fresh; rm "$FX/82.json"; start
assert_eq "an issue that cannot be read holds the group back, and the next is still answered" "3|1|group #8: go" "$RC|$(line 82 | grep -c 'held back — could not read')|$(line 8)"
fresh; python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["pull_request"]={}; json.dump(d,open(p,"w"))' "$FX/82.json"; start
held_row "a number that is a pull request" 82 "group #82: held back — it is a pull request"
fresh; work 80=clear 82=resume:'{"kind":"E4","ref":"branch idd/82-y","branch":"idd/82-y"}' 8=clear; start
held_row "another issue has a branch of its own" 82 "group #82: held back — it has work of its own (branch idd/82-y): run it by itself, or finish that first"
fresh; work 80="resume:$E4" 82=clear 8=clear; start; assert_eq "the main issue has a branch: it is resumed" 0 "$RC"
fresh; work 80="resume:$E4" 82="blocked:$OURS" 8="blocked:$OURS"; start; assert_eq "the pull request of this group, from a run that stopped, does not block its issues" 0 "$RC"
fresh; work 80=clear 82="blocked:$OURS" 8=clear; start; held_row "… it does when the main issue does not resume it" 82 "group #82: held back — work for it exists already (PR #9)"
fresh; work 80="resume:$E4" 82="blocked:$OURS,"'{"kind":"E1","ref":"PR #7","pr":7,"head":"fix/y","own":false,"fork":false}' 8=clear; start
held_row "… and when another pull request blocks as well" 82 "group #82: held back — work for it exists already (PR #7, PR #9)"
fresh; work 80="resume:$E4" 82="blocked:$OURS,"'{"kind":"E4","ref":"branch idd/82-y","branch":"idd/82-y"}' 8=clear; start
held_row "… and when the issue has a branch of its own as well" 82 "group #82: held back — work for it exists already (PR #9, branch idd/82-y)"
fresh; work 80="resume:$E4" 82=blocked:'{"kind":"E1","ref":"PR #9","pr":9,"head":"idd/801-x","own":false,"fork":false}' 8=clear; start
held_row "a branch of #801 is not one of #80" 82 "group #82: held back — work for it exists already (PR #9)"
fresh; work 80="resume:$E4" 82=blocked:'{"kind":"E1","ref":"PR c/d#9","pr":9,"head":"idd/80-x","repo":"c/d","own":false}' 8=clear; start
held_row "a pull request of another repository is not this group's" 82 "group #82: held back — work for it exists already (PR c/d#9)"
fresh; work 80="resume:$E4" 82=blocked:'{"kind":"E3","ref":"PR #9","pr":9,"head":"idd/80-x","excused":false}' 8=clear; start
held_row "a merged pull request blocks, also from the branch of the main issue" 82 "group #82: held back — work for it exists already (PR #9)"
named() { printf '{"kind":"E7","ref":"PR #7","pr":7,"head":"%s","own":false,"fork":%s,"trusted":true}' "$1" "$2"; }   # by the Current Status of the issue
fresh; work 80="resume:$E4" 82=blocked:'{"kind":"E1","ref":"PR #9","pr":9,"head":"idd/80-x","own":false,"fork":true}' 8=clear; start
held_row "a pull request from a fork is not this group's, whatever its branch is called" 82 "group #82: held back — work for it exists already (PR #9)"
fresh; work 80="resume:$E4" 82=blocked:'{"kind":"E1","ref":"PR #9","pr":9,"head":"idd/80-x","own":false}' 8=clear; start; held_row "… nor one that may be from a fork" 82 "group #82: held back — work for it exists already (PR #9)"
fresh; work 80=clear 82="blocked:$(named fix/y false)" 8=clear; start; held_row "a pull request that the issue's Current Status names" 82 "group #82: held back — work for it exists already (PR #7)"
fresh; work 80="resume:$E4" 82="blocked:$OURS,$(named fix/y false)" 8=clear; start
held_row "… also beside the pull request of this group" 82 "group #82: held back — work for it exists already (PR #7, PR #9)"
fresh; work 80="resume:$E4" 82="blocked:$(named idd/80-x false)" 8=clear; start; assert_eq "… and the one of this group does not block there either" 0 "$RC"
fresh; work 80="resume:$E4" 82="blocked:$(named idd/80-x true)" 8=clear; start; held_row "… unless it is from a fork" 82 "group #82: held back — work for it exists already (PR #7)"
fresh; work 80=blocked:'{"kind":"E1","ref":"PR #7","pr":7,"head":"fix/y","own":false,"fork":false}' 82=clear 8=clear; start
held_row "the main issue is blocked" 80 "group #80: held back — work for it exists already (PR #7)"
fresh; work 80=clear 82=unknown 8=clear; start
assert_eq "not known goes on and is said, as for one issue" "0|group #82: go (whether work exists already is not known)" "$RC|$(line 82)"
fresh; work 80=clear 82=unknown:'{"kind":"E4","ref":"branch idd/82-y","branch":"idd/82-y"}' 8=clear; start
held_row "… but not when it found a branch of the issue's own" 82 "group #82: held back — it has work of its own (branch idd/82-y): run it by itself, or finish that first"
fresh; work 80="unknown:$E4" 82="unknown:$OURS" 8=clear; start
assert_eq "… while the main issue goes on with its branch, and the others with the pull request of this group" \
  "0|group #80: go (whether work exists already is not known)|group #82: go (whether work exists already is not known)" "$RC|$(line 80)|$(line 82)"
fresh; echo 1 > "$FX/work.rc"; start; assert_eq "no answer of the lookup holds every issue back" "3|3" "$RC|$(printf '%s\n' "$OUT" | grep -c 'the existing-work check gave no answer')"
fresh; work 80=clear 82=clear; start; assert_eq "… and so does an answer that leaves one out" "3|3" "$RC|$(printf '%s\n' "$OUT" | grep -c 'the existing-work check gave no answer')"

echo "── after every issue has its Diagnosis"
fresh; issue 82 open "" "(none)" "Plan"; diagnosed
assert_eq "Simple and Plan: the group goes" "0|3" "$RC|$(printf '%s\n' "$OUT" | grep -c ': go$')"
fresh; issue 82 open parking-lot; diagnosed; held_row "a parked issue" 82 "group #82: held back — the actionability gate withholds it (parking-lot-label)"
fresh; issue 8 open "" "waits for #99"; diagnosed; held_row "a blocked issue" 8 "group #8: held back — the actionability gate withholds it (blocking-nonempty)"
assert_eq "… the entry follows between the raw marks, as the gate printed it" $'raw<<<\n  │ \n  │ - waits for #99\n>>>raw' "$(printf '%s\n' "$OUT" | sed -n '/^raw<<<$/,/^>>>raw$/p')"
fresh; issue 8 open parking-lot "waits for #99"; diagnosed; held_row "parked and blocked" 8 "group #8: held back — the actionability gate withholds it (parking-lot-label; blocking-nonempty)"
fresh; issue 8 open "" $'x\ngroup #82: go'; diagnosed; assert_eq "… and cannot pass for a line of the answer" "1" "$(printf '%s\n' "$OUT" | grep -c '^group #82: ')"
fresh; issue 82 open "" "(none)" "Simple when triggered"; diagnosed; held_row "a deferred tier" 82 "group #82: held back — the actionability gate withholds it (complexity-deferral-marker)"
fresh; echo '[]' > "$FX/82.comments.json"; diagnosed; held_row "an issue without a Diagnosis" 82 "group #82: held back — the actionability gate withholds it (complexity-missing)"
fresh; issue 80 open "" "(none)" "Simple" meeting; diagnosed; held_row "a meeting, here the main issue" 80 "group #80: held back — its Diagnosis says meeting: a meeting has no code to merge"
for tier in Spectra SDD-warranted; do
  fresh; issue 82 open "" "(none)" "$tier"; diagnosed; held_row "tier $tier" 82 "group #82: held back — its tier is $tier: a group takes Simple and Plan only; run it by itself (/idd-all #82)"
done
fresh; issue 82 closed; diagnosed; held_row "an issue that was closed meanwhile" 82 "group #82: held back — it is not open"
fresh; touch "$FX/82.comments-fail"; diagnosed
assert_eq "comments that cannot be read hold the group back" "3|group #82: held back — the actionability gate could not be evaluated (gate #82: comment fetch failed — gate not evaluated)|group #8: go" "$RC|$(line 82)|$(line 8)"
fresh; mv "$W/copy/lib/actionability.sh" "$W/gate"; diagnosed; mv "$W/gate" "$W/copy/lib/actionability.sh"
assert_eq "a missing gate holds every issue back" "3|3" "$RC|$(printf '%s\n' "$OUT" | grep -c 'held back — the actionability gate could not be evaluated')"
assert_eq "issue-group.py puts no verdict together itself: the gate has one script (#370)" 0 "$(grep -cE 'idd_(actionability_verdict|parse_complexity|blocking_section|diagnosis_type)' "$SCRIPTS/issue-group.py")"

echo "── what it makes of the answer of actionability-gate.sh"
mv "$W/copy/actionability-gate.sh" "$W/gate"
# gate EXIT LINE… — the script then answers these lines for #82, and "goes, Simple" for the others
gate() { local rc="$1"; shift; printf '%s\n' "$@" > "$FX/gate.out"; printf '%s\n' "$rc" > "$FX/gate.rc"; }
cat > "$W/copy/actionability-gate.sh" <<'SHIM'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FX/gate.args"
n="${!#}"
[ "$n" = 82 ] || { printf 'gate #%s: VEXIT=0 TIER=Simple REASONS= TYPE=bug\nraw<<<\n  │ \n  │ \n>>>raw\n' "$n"; exit 0; }
cat "$FX/gate.out"; echo "FATAL: the reason" >&2; exit "$(cat "$FX/gate.rc")"
SHIM
GO='gate #82: VEXIT=0 TIER=Plan REASONS= TYPE=bug'
fresh; gate 0 "$GO" 'raw<<<' '>>>raw'; diagnosed
assert_eq "it is asked for each issue, whether it may be implemented now" "0|--repo o/r --implementable 80,--repo o/r --implementable 82,--repo o/r --implementable 8" "$RC|$(paste -sd, - < "$FX/gate.args")"
fresh; gate 3 'gate #82: VEXIT=1 TIER= REASONS=a-new-reason; complexity-missing TYPE=bug' 'raw<<<' "  │ $GO" '>>>raw'; diagnosed
held_row "what it withholds is held back, with its own reasons" 82 "group #82: held back — the actionability gate withholds it (a-new-reason; complexity-missing)"
assert_eq "… and a line of the raw text is no verdict" $'raw<<<\n'"  │ $GO"$'\n>>>raw' "$(printf '%s\n' "$OUT" | sed -n '/^raw<<<$/,/^>>>raw$/p')"
UNREAD="group #82: held back — the actionability gate could not be evaluated (the reason)"
fresh; gate 0 'raw<<<' "  │ $GO" '>>>raw'; diagnosed; held_row "no verdict" 82 "$UNREAD"
fresh; gate 0 "$GO" "$GO"; diagnosed; held_row "two verdicts" 82 "$UNREAD"
fresh; gate 0 'gate #8: VEXIT=0 TIER=Plan REASONS= TYPE=bug'; diagnosed; held_row "the verdict of another issue" 82 "$UNREAD"
fresh; gate 0 'gate #82: GROUP=error'; diagnosed; held_row "a line in another form" 82 "$UNREAD"
fresh; gate 1 "$GO"; diagnosed; held_row "an exit that says it was not evaluated" 82 "$UNREAD"
fresh; gate 3 "$GO"; diagnosed; held_row "an exit that the line does not explain" 82 "$UNREAD"
fresh; gate 0 'gate #82: VEXIT=1 TIER=Plan REASONS=blocking-nonempty TYPE=bug'; diagnosed; held_row "… nor the other way round" 82 "$UNREAD"
rm "$W/copy/actionability-gate.sh"; fresh; diagnosed
assert_eq "without the script every issue is held back" "3|3" "$RC|$(printf '%s\n' "$OUT" | grep -c 'held back — the actionability gate could not be evaluated')"
mv "$W/gate" "$W/copy/actionability-gate.sh"

echo "── what a later step hands on"
S="$W/clone/.claude/.idd/state"; mkdir -p "$S"
others() { OUT=$(python3 "$W/copy/issue-group.py" others --cwd "$W/clone" --issue "$1" --from "$2" 2>"$W/err"); RC=$?; }
echo '{"issue": 80, "group": [82, 8]}' > "$S/idd-all-run-80.json"; echo '{"issue": 5}' > "$S/idd-all-run-5.json"; echo '{"status": "merged", "group": [82]}' > "$S/idd-all-result-80.json"
others 80 run; assert_eq "the others of the run state, as they go behind #80" "0| #82 #8" "$RC|$OUT"
others 80 result; assert_eq "… and of the result" "0| #82" "$RC|$OUT"
others 5 run; assert_eq "none for an issue on its own" "0|" "$RC|$OUT"
others 6 run; assert_eq "… nor without a run state: such a run goes on, and is not merged" "0|" "$RC|$OUT"
for value in '""' '{}' 0 false null '[]' '"82 8"' '[82, true]' '["82"]'; do
  echo "{\"issue\": 80, \"group\": $value}" > "$S/idd-all-run-80.json"; others 80 run; assert_eq "a group of $value is not \"no other issue\"" "3||1" "$RC|$OUT|$(grep -c 'is not known' "$W/err")"
done
for text in '' '[82]' '{"group": [82'; do printf '%s' "$text" > "$S/idd-all-run-80.json"; others 80 run; assert_eq "a run state that holds '$text' is not either" "3|" "$RC|$OUT"; done

echo "── usage"
bad() { : > "$FX/calls.log"; python3 "$W/copy/issue-group.py" "$@" > /dev/null 2>&1; assert_eq "usage: $*" "64|0" "$?|$(grep -c . "$FX/calls.log")"; }
fresh
bad; bad start; bad check --repo o/r --issue 80 --others 82; bad diagnosed --repo o/r --issue 80 --others ""; bad diagnosed --repo o/r --issue 80 --others 80
bad diagnosed --repo o/r --issue 80 --others "82 82"; bad diagnosed --repo o/r --issue 80 --others "#82"; bad diagnosed --repo o/r --issue '<N>' --others 82
bad diagnosed --repo o --issue 80 --others 82; bad diagnosed --repo o/r --repo o/r --others 82; bad start --repo o/r --issue 80 --others 82
bad start --cwd "$W/none" --repo o/r --issue 80 --others 82; bad start --cwd "" --repo o/r --issue 80 --others 82
bad others --cwd "$W/clone" --issue 80; bad others --cwd "" --issue 80 --from run; bad others --cwd "$W/clone" --issue "" --from run; bad others --cwd "$W/clone" --issue 80 --from gate

echo "── with the real lookup: a group that stopped with its pull request open"
fresh
git_fixture_init "$W/o.git" --bare -b main; git_fixture_init "$W/work" -b main
( cd "$W/work" && git config user.name t && git config user.email t@example.test && git commit -q --allow-empty -m init && git remote add origin "$W/o.git" \
  && git push -q origin main && git checkout -q -b idd/80-x && git commit -q --allow-empty -m "fix: a (#80, #82)" -m "Refs #80, #82" && git push -q origin idd/80-x && git checkout -q main ) || exit 1
HEAD80=$(git -C "$W/work" rev-parse idd/80-x)
jq -n --arg s "$HEAD80" '[{number: 9, body: "Refs #80, #82, #8\n\ntext", html_url: "u", created_at: "2026-10-05T00:00:00Z", merged_at: null, state: "open", head: {ref: "idd/80-x", sha: $s}}]' > "$FX/pulls.json"
real() { OUT=$(python3 "$SCRIPTS/issue-group.py" start --cwd "$W/work" --repo o/r --issue "$1" --others "$2" 2>"$W/err"); RC=$?; }
real 80 "82 8"; assert_eq "the same group goes on" "0|3" "$RC|$(printf '%s\n' "$OUT" | grep -c ': go$')"
real 82 "80 8"; assert_eq "with another main issue it does not: the work is on the branch of #80" "3" "$RC"
cp "$FX/pulls.json" "$W/ours.json"
other_pull() { # the number, branch and text of a second open pull request  the repository its branch is in (1: this one)
  jq --argjson n "$1" --arg b "$2" --arg t "$3" --argjson r "$4" '. + [.[0] + {number: $n, body: $t} | .head = {ref: $b, sha: ("a" * 40), repo: {id: $r}} | .base = {ref: "main", repo: {id: 1}}]' "$W/ours.json" > "$FX/pulls.json"
}
other_pull 13 idd/80-evil "Refs #82" 2; real 80 "82 8"; held_row "a pull request from a fork declares #82, on a branch with the number of #80" 82 "group #82: held back — work for it exists already (PR #13, PR #9)"
other_pull 13 idd/80-more "Refs #82" 1; real 80 "82 8"; assert_eq "… in this repository that is a branch of #80" "0" "$RC"
other_pull 7 fix/y "text" 1; jq '. + {author_association: "OWNER", body: (.body + "\n\n## Current Status\n\n**PR**: #7\n")}' "$FX/82.json" > "$W/82.json" && mv "$W/82.json" "$FX/82.json"
real 80 "82 8"; held_row "the Current Status of #82 names another open pull request" 82 "group #82: held back — work for it exists already (PR #7, PR #9)"

print_summary issue-group
