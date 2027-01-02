#!/usr/bin/env bash
# rest-queue suite (#478) — scripts/rest-queue.py decides which open issue /idd-all runs next
# when no issue was named, and keeps the state of that run.
#
# gh is replaced by fake-gh.py (answers from a scenario directory, logs every call).
# scenario.py writes the open issues of a scenario; bodies come from fixtures/*.md and
# GitHub's own rendering of them, fixtures/*.html (../verify-gate/render-fixtures.sh <paths>).

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
# Run as `bash test.sh`, this file hands itself to run_parallel.py, which runs its blocks at the same time, each in a
# bash of its own (#593). IDD_RQ_SERIAL=1 runs it as one shell, from the first line to the last.
# PYTHONCOERCECLOCALE=0: Python would otherwise set LC_CTYPE where no locale is set, and the blocks would not run in
# the locale of whoever ran this file. IDD_RQ_COERCE carries the caller's own value to the blocks.
# The runner gives a block its script on stdin, so only a block has no BASH_SOURCE here: started as a file, this is not
# a block, and a block name or row number left in the environment must not make it skip the runner and the rows.
[ -z "${BASH_SOURCE[0]:-}" ] || unset IDD_RQ_BLOCK IDD_RQ_ROW
[ -n "${IDD_RQ_SERIAL:-}${IDD_RQ_BLOCK:-}" ] || IDD_RQ_COERCE="${PYTHONCOERCECLOCALE:-}" PYTHONCOERCECLOCALE=0 exec python3 "$HERE/run_parallel.py"
[ -n "${IDD_RQ_BLOCK:-}" ] || unset IDD_RQ_ROW   # the number of one row is the runner's to give: as one shell, every row runs
. "$HERE/../../lib/assert-helpers.sh"
. "$HERE/lib.sh"   # RQ, PLUGIN, SKILL, WORK, the scenario helpers and the states of a directory

# The helpers of the scenarios below, in the order they stood between the scenarios. They stand here, before the first
# block, because run_parallel.py runs every block in a bash of its own with these lines in front of it (#593).
# A block is what follows a line `# ── block: <name> ──`, up to the next such line. It may use what these lines and
# lib.sh define, and nothing an earlier block set: a variable or a function a later block needs belongs up here.
CS="$PLUGIN/scripts/close-stage.py"
REFUSED_RE='token is not the one|no token of the rest run|cannot be found any more|is not the directory the rest run made|this directory is the one the rest run made for|is not a directory a rest run made|is there but cannot be used|finds the repository'
SHA40=$(printf 'a%.0s' $(seq 1 40)); MERGE40=$(printf 'b%.0s' $(seq 1 40))
# A table whose rows run one in each process under run_parallel.py (a block marked `(rows)`): the body of its loop starts
# with `this_row || continue`, and `rows_end` follows the loop. IDD_RQ_ROW is the number of the one row to run; 0 runs
# none (the runner asks how many there are); unset, as in a run as one shell, every row runs.
ROW_AT=0; ROWS_RAN=0
this_row() { ROW_AT=$((ROW_AT + 1)); [ -z "${IDD_RQ_ROW:-}" ] || [ "$IDD_RQ_ROW" = "$ROW_AT" ] || return 1; ROWS_RAN=$((ROWS_RAN + 1)); }
rows_end() { [ -z "${IDD_RQ_ROW:-}" ] || printf 'idd-rq-rows: %s of %s\n' "$ROWS_RAN" "$ROW_AT"; ROW_AT=0; ROWS_RAN=0; }
runner() { # file [jobs] → run_parallel.py on fixtures/runner-<file>.sh; its output in $WORK/runner-<file>.out
  IDD_RQ_VERBOSE= IDD_TEST_JOBS="${2:-2}" python3 "$HERE/run_parallel.py" "$HERE/fixtures/runner-$1.sh" > "$WORK/runner-$1.out" 2>&1
}
learnt() { # the line bash printed for the probe → the variables the pattern made from it finds in a block's output
  python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import run_parallel as r
p = "/x/test.sh"; pat = r.unset_pattern(sys.argv[2].replace("@", r.PROBE), p)
print("none" if pat is None else "|".join(pat.findall(sys.argv[3])))' "$HERE" "$1" "$2"
}
in_place_of_python() { sh -c 'printf "%s|%s|%s" "${PYTHONCOERCECLOCALE-unset}" "${IDD_RQ_COERCE-unset}" "${1##*/}"' sh "$1"; exit; }   # for the check of the line that starts the runner
looked_at() { grep -c -e "pulls/$1\"" -e "p=$1\"" "$G/calls.log"; }   # number → how many reads of that one pull request are in the log
kept_again() { # label key=JSON (or '') pull request → after that field of #71 changed (state and list as they were before): what next takes over
  cp "$S/state.json" "$(state_file)"; cp "$G/prs-open.json" "$S/prs-before.json"; [ -z "$2" ] || set_pr 71 "$2"
  assert_eq "kept: $1" "$3" "$(run next 2> /dev/null | jget pr)"; cp "$S/prs-before.json" "$G/prs-open.json"; rm -rf "$(dir_of 7)" "$(dir_of 9)"
}
depth_one_tree() { # T is a clone of its origin again, with one commit of history; it is on main, set up as git_tree leaves a tree
  rm -rf "${T:?}"; git clone -q --depth 1 "file://$(origin_of "$T")" "$T" 2> /dev/null; git -C "$T" remote set-url origin "$(origin_of "$T")"
  printf '.claude/.idd/state/\n.claude/.idd/local.json\n' >> "$T/.git/info/exclude"; ci_config "$T" '{"ci":{"mode":"remote"}}'
}
while_checked() { # git arguments, as a shell reads them → next is a copy whose check runs them at T when it is asked about #5
  run start --path PR --review no > /dev/null 2>&1; stand_in_check '{}'
  printf 'case " $* " in *" 5 "*) env -u GIT_DIR git -C "%s" %s ;; esac\n%s\n' "$T" "$1" "$(cat "$S/copy/check-existing-work.sh")" > "$S/copy/check-existing-work.sh"
}
last3() { tail -3 "$1" | tr '\n' '|' | sed 's/|$//'; }
recheck_premise() { # ISSUE spec of #5 → the exit code of recheck, and its reason line in $S/err
  new "premise-$1" 5; run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; issues "5${2:+:$2}"
  run recheck --issue 5 > "$S/out" 2> "$S/err"; echo $?
}
stopped_block() { awk '/^stopped \(/{f=1; next} f&&/^[^ ]/{exit} f' "$1"; }
unmade() { python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["attempts"][0]["made"]=False; json.dump(s, open(p,"w"))' "$(state_file)"; }
other_device() { # the run state as it reads after a restart that gave the volume another device number (#933): the number of each ident is another
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p))
for a in s["attempts"]:
    if a.get("ident"): a["ident"][0] += 1
json.dump(s, open(p,"w"))' "$(state_file)"; }
wait_tmp() { # issue → returns once next has made the temporary folder of its clone (it then waits before the clone)
  local i; for i in $(seq 1 150); do ls -A "$T/.claude/worktrees" 2> /dev/null | grep -q "^\.rest-$1-" && return 0; sleep 0.1; done; return 1
}
here() { (cd "${3:-$1}" && python3 "$RQ" here --cwd "$1" --repo "$REPO" --issue "$2" --token "${4:-$K}") 2> "$S/err"; }   # dir issue [the process's directory] [token]
tree_row() { # name → the state s_<name> of the directory, in a repository a person is working in: its listing before start and after report
  new "tree-$1" 5 9; person_tree
  python3 "$HERE/treecheck.py" list "$T" > "$S/before.txt"
  begin; D=$(dir_of 5); "s_$1"
  run record --issue 5 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1; run record --issue 9 --reason y > /dev/null 2>&1
  run report > "$S/report.out" 2>&1
  python3 "$HERE/treecheck.py" list "$T" > "$S/after.txt"
  assert_true "starting working tree ($1): the same before start and after report (a fetch may bring tags of origin)" 'python3 "$HERE/treecheck.py" same "$S/before.txt" "$S/after.txt"'
  python3 "$HERE/treecheck.py" same "$S/before.txt" "$S/after.txt" || diff "$S/before.txt" "$S/after.txt" | sed -n 1,8p
  assert_output_grep "starting working tree ($1): the run ended with its report" "rest run report" "$S/report.out"
}
refs_of() { git -C "$T" for-each-ref --format='%(refname) %(objectname)'; printf 'packed:'; cat "$T/.git/packed-refs" 2> /dev/null | cksum
            printf 'fetch-head:'; cat "$T/.git/FETCH_HEAD" 2> /dev/null | cksum; }
report_once() { # label → #5 occurs once in report.out, and no line that heads a part names an issue
  assert_eq "report once ($1): #5 occurs once" "1" "$(grep -o '#5\b' "$S/report.out" | grep -c .)"
  assert_eq "report once ($1): no line that heads a part names an issue" "0" "$(grep -E '^(closed|stopped|handed out, no outcome recorded) \(' "$S/report.out" | grep -c '#')"
}
age() { python3 -c 'import os,sys,time; t=time.time()-float(sys.argv[2])*3600; os.utime(sys.argv[1], (t, t))' "$1" "$2"; }
forgotten_row() { # name setup attempt-json (@T@ stands for the working tree) → start after a run of 25 hours ago with
                 # that attempt, in the working tree the setup prepared; OLD is what start printed of that run
  new "forgotten-$1" 9
  eval "$2"
  write_state 25 "$(printf '%s' "$3" | sed "s|@T@|$T|g")"
  run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "forgotten ($1): start exits 0 and begins a new run" 0 "$?"
  OLD=$(awk '/never ended with its report/{f=1; next} /^open issues:/{f=0} f' "$S/start.out")
}
init() { # review [directory] [rest root] [token] → close-stage.py init for #5 there (default: the directory of #5,
        # --rest-root T, and the token of the run when the rest root is not none)
  local rr="${3:-$T}" tk="${4:-}"
  [ -n "$tk" ] || { [ "$rr" = none ] && tk=none || tk=$(run_token); }
  python3 "$CS" init --cwd "${2:-$(dir_of 5)}" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch idd/5-x --default main --review "$1" --in-chain no --stop none --merged-branch delete --rest-root "$rr" --rest-token "$tk"
}
init_on() { # path requested-path interaction → close-stage.py init for #5 in its directory, with the token of the run
  local b=main; [ "$1" != PR ] || b=idd/5-x   # on the PR path the branch is one of the issue (#935)
  python3 "$CS" init --cwd "$(dir_of 5)" --repo "$REPO" --issue 5 --path "$1" --requested-path "$2" --interaction "$3" --branch "$b" --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$T" --rest-token "$(run_token)"
}
path_row() { # path-of-the-run path requested-path interaction exit → init for #5 with them, in the run of this scenario
  init_on "$2" "$3" "$4" > /dev/null 2>&1; assert_exit "a run on the $1 path: init with $2, requested $3, $4 exits $5" "$5" "$?"
  assert_eq "a run on the $1 path ($2, $3, $4): the run of #5 is recorded only when it exits 0" "$([ "$5" = 0 ] && echo yes || echo no)" "$(runstate)"
}
begin_direct() { run start --path direct-commit --requested-path direct-commit --review no > "$S/start.out" 2>&1; run next > /dev/null 2>&1; }   # as begin, on the direct-commit path (#583)
commit_in() { # directory file subject → one commit there
  printf 'w\n' > "$1/$2"; git -C "$1" add "$2"; git -C "$1" commit -q -m "$3"
}
gate_start() { # name exit reason-part → start at T, as the row set it up (#856)
  run start --path PR --review no > "$S/out" 2> "$S/err"; rc=$?
  assert_exit "CI configuration ($1): start exits $2" "$2" "$rc"
  [ "$2" = 0 ] || { assert_eq "CI configuration ($1): it prints no list" "" "$(cat "$S/out")"
    assert_output_grep "CI configuration ($1): and says why" "$3" "$S/err"
    assert_true "CI configuration ($1): no run was begun" '[ ! -e "$(state_file)" ]'; }
}
nextf() { # field… → those fields of what next prints, joined by |
  local out k v=""; out=$(run next 2> /dev/null); for k in "$@"; do v="$v|$(printf '%s' "$out" | jget "$k")"; done; printf '%s' "${v#|}"
}
entry_of() { awk -v n="  #$1" '$0 == n || index($0, n " ") == 1 {f = 1; next} f && !/^    / {exit} f' "$S/report.out"; }   # issue → the lines under its entry
runstate() { [ -f "${1:-$(dir_of 5)}/.claude/.idd/state/idd-all-run-5.json" ] && echo yes || echo no; }
settle_at() { python3 "$CS" settle-merge --cwd "$D" --repo "$REPO" --issue 5 "$@" 2> "$S/err"; }
sres_same() { cmp -s "$S/res-before" "$SRES" && echo same || echo changed; }
audit_case() { # kind script → the lines the watcher wrote for that run, with GIT_CONFIG set in the caller
  : > "$S/audit.log"; GIT_CONFIG="$S/x.cfg" IDD_SPAWN_AUDIT="$S/audit.log" python3 "$S/fake/$2" "$1" > /dev/null 2> "$S/audit.err" || echo "the script failed: $(tail -1 "$S/audit.err")"; cat "$S/audit.log"
}
rec_root() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("rest_root"))' "$(dir_of 5)/.claude/.idd/state/idd-all-run-5.json" 2> /dev/null || echo none; }
bind_row() { # name what-happened init-args exit the-run-of-#5-afterwards
  new "bind-$1" 5 9; begin; D=$(dir_of 5)
  eval "$2"
  eval "init no $3" > /dev/null 2> "$S/err"; rc=$?
  assert_exit "init binds ($1): exits $4" "$4" "$rc"
  local want="$5"; [ "$want" = T ] && want="$T"   # T of this scenario, which new has just made
  assert_eq "init binds ($1): the run of #5 there afterwards" "$want" "$(rec_root)"
}
crun() { python3 "$CS" run --cwd "$(dir_of 5)" --repo "$REPO" --issue 5 --rest-token "${1:-$(run_token)}" 2>/dev/null; }
fp() { # → one line: the bytes of the run state at T and of every file in the state folder of the directory of #5
  { cat "$(state_file)" 2> /dev/null || echo "no run state at T"; find "$(dir_of 5)" -path '*/.claude/.idd/state/*' -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; shasum < "$f"; done; } | shasum
}
row_setup() { # name what-became-of-it → the scenario: #5 handed out with K, init done in its directory, a result, a gate
  # answer and the unattended marker in its state folder; then what the second argument says
  new "$1" 5 9; begin; init no > /dev/null 2>&1; K=$(run_token); D=$(dir_of 5); SD="$D/.claude/.idd/state"
  printf '{"status": "stopped", "reason": "earlier"}\n' > "$SD/idd-all-result-5.json"
  printf '{"status": "clean"}\n' > "$SD/idd-all-gate-5.json"
  printf '{"active":true,"by":"idd-all","started_at":"%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$SD/unattended.json"
  verify_report   # #670: gate, given the token of the run, has a report of SHA40 to judge
  case "$2" in
    holds) ;;
    taken) run start --path PR --review no --take-over > /dev/null 2>&1 ;;
    recorded) run start --path PR --review no --take-over > /dev/null 2>&1; run record --issue 5 --reason x > /dev/null 2>&1 ;;
    stopped) run start --path PR --review no --take-over > /dev/null 2>&1; run stop --reason x > /dev/null 2>&1 ;;
    reported) run start --path PR --review no --take-over > /dev/null 2>&1; run report > /dev/null 2>&1 ;;
    ended) run report > /dev/null 2>&1 ;;
    replaced) run report > /dev/null 2>&1; issues 9; run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1 ;;
    notjson) printf 'not json' > "$(state_file)" ;;
    heldrecorded) run record --issue 5 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1 ;;
    heldsub) run record --issue 5 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1; mkdir -p "$D/src" ;;
    idle) python3 -c 'import json,sys,datetime; p=sys.argv[1]; s=json.load(open(p)); s["updated_at"]=(datetime.datetime.now(datetime.timezone.utc)-datetime.timedelta(hours=25)).strftime("%Y-%m-%dT%H:%M:%SZ"); json.dump(s,open(p,"w"))' "$(state_file)" ;;
  esac
  snap "$1"
}
verify_report() { # → comments-5.json: a clean verify report of SHA40 on #5, by the account of the fake gh, posted after the
  # init of #5 (the gate reads the reports since the run of the issue began, not since start)
  python3 - "$G/comments-5.json" "$SHA40" <<'REPORT_PY'
import json, sys, time
path, sha = sys.argv[1:3]
base = "b" * 40
t = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + 5))
body = ("## Verify: #5\n\n6 / 6 reviewers completed\nRound check: cross-model completed; severity 0 / 0 covered\n\n### Aggregate\n**PASS** — 0 blocking, 0 in-scope fix, 0 follow-up\n\n"
        f"**Reviewed**: `{base}..{sha}`\n\n### 要求覆蓋率\n1 / 1 requirements addressed\n\n### Findings（合併後）\n"
        "| # | Severity | Finding | Source | Action |\n|---|---|---|---|---|\n")
html = ("<h2>Verify: #5</h2>\n<p>6 / 6 reviewers completed</p>\n<p>Round check: cross-model completed; severity 0 / 0 covered</p>\n<h3>Aggregate</h3>\n"
        "<p><strong>PASS</strong> — 0 blocking, 0 in-scope fix, 0 follow-up</p>\n"
        f"<p><strong>Reviewed</strong>: <code>{base}..{sha}</code></p>\n<h3>要求覆蓋率</h3>\n<p>1 / 1 requirements addressed</p>\n"
        "<h3>Findings（合併後）</h3>\n<markdown-accessiblity-table><table><thead><tr><th>#</th><th>Severity</th><th>Finding</th>"
        "<th>Source</th><th>Action</th></tr></thead><tbody>\n</tbody></table></markdown-accessiblity-table>\n")
json.dump([{"id": 101, "node_id": "IC_101", "html_url": "https://example.test/c101", "login": "tester", "type": "User",
            "assoc": "MEMBER", "created_at": t, "updated_at": t, "body": body, "body_html": html}], open(path, "w"))
REPORT_PY
}
unconfirmed_merge() { # → the result of #5 records a merge of PR 9 that was not confirmed, and GitHub reports PR 9 merged
  python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"verified_sha":sys.argv[2],"repo":sys.argv[3],"issue":5},open(sys.argv[1],"w"))' "$SD/idd-all-result-5.json" "$SHA40" "$REPO"
  printf '{"state":"MERGED","mergeCommit":{"oid":"%s"},"mergedAt":"2026-12-07T00:00:00Z","headRefOid":"%s"}\n' "$MERGE40" "$SHA40" > "$G/earlier-pr.json"
}
jfield() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], "<missing>"))' "$1" "$2" 2>/dev/null || echo "<unreadable>"; }
rounds_of_5() { # → the rounds the run of #5 holds, each as round:commit:report:status
  python3 -c 'import json,sys; print(" ".join("%s:%s:%s:%s" % (r.get("round"), r.get("sha"), r.get("report_id"), r.get("status")) for r in (json.load(open(sys.argv[1])).get("rounds") or [])) or "none")' "$SD/idd-all-run-5.json" 2>/dev/null || echo "<unreadable>"; }
asked_pr() { grep -c -F '["pr", "view", "'"$1"'", ' "$G/calls.log" 2> /dev/null | head -1; }   # number → how many times gh was asked for that pull request
with_k() { # command → it, given K (in the directory of #5 for here and the commands of close-stage.py)
  case "$1" in
    next|where|report) run "$1" --token "$K" ;;
    record) run record --issue 5 --reason x --token "$K" ;;
    stop) run stop --reason x --token "$K" ;;
    here) here_in "$D" 5 "$K" ;;
    init) init no "$D" "$T" "$K" ;;
    reset) python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$K" ;;
    gate) python3 "$CS" gate --cwd "$D" --repo "$REPO" --issue 5 --sha "$SHA40" --write-answer yes --rest-token "$K" ;;
    run) python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$K" ;;
    place) python3 "$CS" place --cwd "$D" --issue 5 --rest-token "$K" ;;
  esac
}
without() { # command → it, without a token, in the directory of #5 or the folder WD below it (as /idd-all #5 runs it there)
  case "$1" in
    init) init no "$WD" none ;;
    reset) python3 "$CS" reset --cwd "$WD" --issue 5 --finish yes ;;
    gate) python3 "$CS" gate --cwd "$WD" --repo "$REPO" --issue 5 --sha "$SHA40" --write-answer yes ;;
    run) python3 "$CS" run --cwd "$WD" --repo "$REPO" --issue 5 ;;
    place) python3 "$CS" place --cwd "$WD" --issue 5 ;;
  esac
}
spelt() { # how → the directory of #5 spelt that way, or nothing when this system cannot spell it so
  local d; d=$(dir_of 5)
  case "$1" in
    claude) d=$(printf '%s' "$d" | sed 's#/\.claude/worktrees/#/.CLAUDE/worktrees/#') ;;
    tree) d=$(python3 -c 'import os,sys; t,d=sys.argv[1:3]; c=os.path.join(os.path.dirname(t), os.path.basename(t).swapcase()); print(c + d[len(t):] if c != t else "")' "$T" "$(dir_of 5)") ;;
    data) d="/System/Volumes/Data$d" ;;
  esac
  [ -n "$d" ] && [ "$d" != "$(dir_of 5)" ] && [ -d "$d" ] && [ "$(cd "$d" && pwd -P)" != "" ] && printf '%s' "$d"
}
push_setup() { new "$1" 5 9; begin; K=$(run_token); D=$(dir_of 5); git -C "$D" checkout -q -b idd/5-x; printf 'w\n' > "$D/w.txt"; git -C "$D" add w.txt; git -C "$D" -c user.email=t@example.test -c user.name=t commit -q -m "w (#5)"; }
on_origin() { git --git-dir "$(origin_of "$T")" rev-parse -q --verify refs/heads/idd/5-x > /dev/null 2>&1 && echo yes || echo no; }
on_origin_ref() { git --git-dir "$(origin_of "$T")" rev-parse -q --verify "$1" > /dev/null 2>&1 && echo yes || echo no; }
first_para() { awk -v h="$1" 'index($0, h) == 1 {f=1; next} f && NF {p=1; print; next} f && p {exit}' "$SKILL"; }
line_of() { printf '%s\n' "$REST" | grep -n -F -- "$1" | head -1 | cut -d: -f1; }
step07() { # init's code [rest root] [token] → the exit code of the block; the commands it ran in $STUB/log. RC2: the code
  # of a second init; SETTLE, SETTLE_RC: what settle-merge prints and its code
  : > "$STUB/log"
  env -i STUB_RC2="${RC2:-0}" STUB_RESET_RC="${RESET_RC:-0}" STUB_SETTLE="${SETTLE:-}" STUB_SETTLE_RC="${SETTLE_RC:-0}" PATH="$STUB/bin:$PYDIR:/usr/bin:/bin" HOME="$WORK" CLAUDE_PLUGIN_ROOT="$STUB" STUB_LOG="$STUB/log" STUB_RC="$1" \
    N=5 CWD="$WORK/x" GITHUB_REPO=o/r PATH_AXIS=PR REQUESTED_PATH=PR INTERACTION=unattended BRANCH=idd/5-x \
    REVIEW_YN=no IN_CHAIN_YN=no STOP_MODE=none MERGED_BRANCH=delete REST_ROOT="${2:-}" TOKEN="${3:-}" \
    bash -c "$B07" > "$STUB/out" 2>&1
}
ran() { tr '\n' ' ' < "$STUB/log" | sed 's/ $//'; }
step07_at() { # CWD init's code → as step07, with CWD given and every value of rest mode lost
  : > "$STUB/log"
  env -i PATH="$STUB/bin:$PYDIR:/usr/bin:/bin" HOME="$WORK" CLAUDE_PLUGIN_ROOT="$STUB" STUB_LOG="$STUB/log" STUB_RC="$2" \
    N=5 CWD="$1" GITHUB_REPO=o/r PATH_AXIS=PR REQUESTED_PATH=PR INTERACTION=unattended BRANCH=idd/5-x \
    REVIEW_YN=no IN_CHAIN_YN=no STOP_MODE=none MERGED_BRANCH=delete bash -c "$B07" > /dev/null 2>&1
}
step04() { # place's code [token] → the exit code of the Step 0.4 block
  : > "$STUB/log"
  printf 'import os, sys\nopen(os.environ["STUB_LOG"], "a").write(sys.argv[1] + "\\n")\nsys.exit(int(os.environ["STUB_RC"]))\n' > "$STUB/scripts/close-stage.py"
  env -i PATH="$STUB/bin:$PYDIR:/usr/bin:/bin" HOME="$WORK" CLAUDE_PLUGIN_ROOT="$STUB" STUB_LOG="$STUB/log" STUB_RC="$1" \
    N=5 CWD="$WORK/x" GITHUB_REPO=o/r TOKEN="${2:-}" bash -c "$B04" > /dev/null 2>&1
}
rest_review() { python3 "$CS" rest-review --cwd "${1:-$(dir_of 5)}" --repo "$REPO" --issue 5 2> /dev/null; }
set_state() { # a statement over s, the run state → the state file rewritten
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); exec(sys.argv[2]); json.dump(s, open(p,"w"))' "$(state_file)" "$1"
}
flight5() { new "$1" 5 9; run start --path PR --review "$2" > /dev/null 2>&1; run next > /dev/null 2>&1; D=$(dir_of 5); [ "${3:-}" = bare ] || init no > /dev/null 2>&1; }   # #5 in flight, its run recorded with --rest-root T
phase5() { # [directory] → the two lines of Phase 5 that take the review of the rest run, run as they are written → RUN_REVIEW
  (CLAUDE_PLUGIN_ROOT="$PLUGIN"; CWD="${1:-$(dir_of 5)}"; GITHUB_REPO="$REPO"; N=5; RUN_REVIEW=no
   eval "$(grep -F -A1 'REST_REVIEW=$(python3' "$SKILL")"; printf '%s' "$RUN_REVIEW")
}
queue_after() { # dfs|bfs → "the issue popped|the queue after the spawn X was added|the next one"
  TRAVERSAL=$1 SPAWN_NUM=X POP="$POP" PUSH="$PUSH" bash -c 'QUEUE=(44 45 50); CURRENT="${QUEUE[0]}"; eval "$POP"; eval "$PUSH"; printf "%s|%s|%s" "$CURRENT" "${QUEUE[*]}" "${QUEUE[0]}"' 2>&1
}

# ── block: the-runner ──
echo "── the runner ──"
# run_parallel.py runs the blocks of this file at the same time (#593). These are its own checks, on the small
# files fixtures/runner-*.sh: a block that stops half way must fail the suite, not shorten it.
runner selfcheck; rc=$?
assert_exit "runner: a file with a block that ends before its summary and a block with a failing check exits 1" 1 "$rc"
assert_output_grep "runner: the block that ran exit 0 half way is reported as ended before its summary" "✗ block ends-early: ended before its summary" "$WORK/runner-selfcheck.out"
assert_output_grep "runner: and the blocks that ran to their summary are fewer than the file marks" "blocks that ran to their summary: 2, blocks the file marks: 5" "$WORK/runner-selfcheck.out"
assert_output_grep "runner: a block whose shell exits 3 after a summary with no failure is reported" "✗ block exits-three: exited 3 with no failing check" "$WORK/runner-selfcheck.out"
assert_output_grep "runner: a block that reads, inside \$( ), a variable only another block set is reported" "✗ block reads-unset: read SET_BY_THE_FIRST_BLOCK, a variable that is not set" "$WORK/runner-selfcheck.out"
assert_eq "runner: its summary counts three passing checks and five failures: the failing check, the three blocks reported, the number of blocks" \
  "─── runner-selfcheck.sh (5 blocks in 5 processes, 2 at a time) ───|PASS: 3|FAIL: 5" "$(last3 "$WORK/runner-selfcheck.out")"
assert_output_grep "runner: the output of the block with the failing check is printed" "✗ selfcheck: a check that fails" "$WORK/runner-selfcheck.out"
refute_output_grep "runner: the output of the block that passed is not" "selfcheck: a check that passes" "$WORK/runner-selfcheck.out"
mkdir -p "$WORK/runner-marks"
RUNNER_MARKS="$WORK/runner-marks" runner passes 4; rc=$?
assert_exit "runner: a file whose blocks all pass exits 0" 0 "$rc"
assert_eq "runner: two blocks, a table of three rows and a block that runs alone: 4 blocks in 7 processes, 7 checks" \
  "─── runner-passes.sh (4 blocks in 7 processes, 4 at a time) ───|PASS: 7|FAIL: 0" "$(last3 "$WORK/runner-passes.out")"
[ "$rc" = 0 ] || cat "$WORK/runner-passes.out"
runner rows; rc=$?
assert_exit "runner: a file with tables that do not run one row in each process exits 1" 1 "$rc"
assert_output_grep "runner: a check outside the rows of a table is reported" "✗ block check-outside, the number of its rows: runs a check outside its rows" "$WORK/runner-rows.out"
assert_output_grep "runner: a process that ran every row is reported" "✗ block every-row, row 1: row 1 ran 2 of 2 rows (expected 1 of 2)" "$WORK/runner-rows.out"
assert_output_grep "runner: a table that prints no line of rows is reported" "✗ block no-line, the number of its rows: printed 0 lines of rows" "$WORK/runner-rows.out"
assert_output_grep "runner: a block that runs no check is reported" "✗ block nothing: ran no check" "$WORK/runner-rows.out"
assert_output_grep "runner: and so is the number of blocks that ran to their summary" "blocks that ran to their summary: 1, blocks the file marks: 5" "$WORK/runner-rows.out"
refute_output_grep "runner: the table that is written well is not" "✗ block good" "$WORK/runner-rows.out"
assert_eq "runner: its summary counts each of them as a failure" \
  "─── runner-rows.sh (5 blocks in 9 processes, 2 at a time) ───|PASS: 8|FAIL: 6" "$(last3 "$WORK/runner-rows.out")"
runner badline; rc=$?
assert_exit "runner: a block line it does not read exits 1" 1 "$rc"
assert_output_grep "runner: the line is named" "line 6: not a block line this runner reads: # ── block: Two Words ──" "$WORK/runner-badline.out"
assert_eq "runner: and no block was run" "─── runner-badline.sh (no block was run) ───|PASS: 0|FAIL: 1" "$(last3 "$WORK/runner-badline.out")"
runner latefunc; rc=$?
assert_exit "runner: a function defined after the first block line exits 1" 1 "$rc"
assert_output_grep "runner: the function and its line are named" "line 6: the function late_helper is defined after the first block line" "$WORK/runner-latefunc.out"
assert_eq "runner: and no block was run with it" "─── runner-latefunc.sh (no block was run) ───|PASS: 0|FAIL: 1" "$(last3 "$WORK/runner-latefunc.out")"
sed 's/^late_helper/  late_helper/' "$HERE/fixtures/runner-latefunc.sh" > "$WORK/indented.sh"
python3 "$HERE/run_parallel.py" "$WORK/indented.sh" > "$WORK/indented.out" 2>&1; rc=$?
assert_exit "runner: an indented function after the first block line exits 1 too" 1 "$rc"
assert_output_grep "runner: and it is named" "line 6: the function late_helper is defined after the first block line" "$WORK/indented.out"
{ grep -m1 -F '[ -z "${BASH_SOURCE[0]:-}" ]' "$HERE/test.sh"; echo 'echo "${IDD_RQ_BLOCK-unset}|${IDD_RQ_ROW-unset}"'; } > "$WORK/entry.sh"
assert_eq "runner: a block name and a row left in the environment do not make this file, started as a file, a block" "unset|unset" \
  "$(IDD_RQ_BLOCK=x IDD_RQ_ROW=0 bash "$WORK/entry.sh" 2>&1)"
assert_eq "runner: and a block, whose script arrives on stdin, keeps them" "x|0" \
  "$(IDD_RQ_BLOCK=x IDD_RQ_ROW=0 bash -c 'eval "$(cat)"' "$WORK/entry.sh" < "$WORK/entry.sh" 2>&1)"
mkdir "$WORK/logs" "$WORK/nocat"; echo "OK x" > "$WORK/logs/a.log"
ln -s "$(type -P false)" "$WORK/nocat/cat"   # find starts this one: a log that cannot be read
assert_eq "runner: a log of another block that cannot be read is reported, not passed over" "0|1" \
  "$(SPAWN_LOGS="$WORK/logs"; spawn_bad | grep -c .)|$(SPAWN_LOGS="$WORK/logs"; PATH="$WORK/nocat:$PATH"; spawn_bad | grep -c 'a log of the watcher cannot be read')"
# A check over the whole suite (#677: every process the helpers started) needs what every block saw: the runner names
# one folder for the run, and the block that runs last reads the logs the others left there.
runner logs; rc=$?
assert_exit "runner: a file in which one block leaves no log in the folder of the run, and the others do, exits 1" 1 "$rc"
assert_output_grep "runner: the process without a log is named" "✗ runner-logs.sh: 1 of 6 processes left no log in the folder of the run, and the others did: leaves-none" "$WORK/runner-logs.out"
assert_eq "runner: the last block read the logs of the two blocks and of the three processes of the table: its five checks pass, the one failure is the missing log" \
  "─── runner-logs.sh (4 blocks in 6 processes, 2 at a time) ───|PASS: 5|FAIL: 1" "$(last3 "$WORK/runner-logs.out")"
assert_eq "runner: a file whose blocks leave no log at all is not asked for one" "0" "$(grep -c 'left no log' "$WORK/runner-passes.out")"
# How bash words its report of a variable that is not set is read from bash, not written in the runner: with translated
# messages (LANG=zh_TW.UTF-8, say) the words and the word for "line" differ, and an English pattern would match nothing.
assert_eq "runner: from bash's English line it finds the variable in a later line of a block" "FOO" \
  "$(learnt '/x/test.sh: line 2: @: unbound variable' "$(printf 'a\n/x/test.sh: line 731: FOO: unbound variable\nb')")"
assert_eq "runner: from a translated line it finds the variable in a line with the same words" "FOO|BAR" \
  "$(learnt '/x/test.sh: 列 2: @: 未綁定的變數' "$(printf '/x/test.sh: 列 12: FOO: 未綁定的變數\n/x/test.sh: 列 3: BAR: 未綁定的變數\n/x/test.sh: line 3: BAZ: unbound variable')")"
assert_eq "runner: a line that is not the report (another file, no line number, nothing after the name) gives no pattern" "none|none|none" \
  "$(learnt 'other.sh: line 2: @: unbound variable' x)|$(learnt '/x/test.sh: @: unbound variable' x)|$(learnt '/x/test.sh: line 2: @' x)"
assert_eq "runner: asked here, bash's own line gives a pattern (the check of the block reads-unset above rests on it)" "yes" \
  "$(python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import run_parallel as r; print("yes" if r.learn_unset(sys.argv[2])[0] else "no")' "$HERE" "$HERE/test.sh")"
# What a block is given (#593 verify): the locale and the row setting of whoever ran `bash test.sh`, not the runner's.
(unset LC_ALL LC_CTYPE LANG; export IDD_RQ_COERCE= PYTHONCOERCECLOCALE=0 IDD_RQ_ROW=7 RUNNER_MARKS="$WORK/runner-marks"; runner env)
assert_eq "runner: started with no locale set, it gives a block no LC_CTYPE, no PYTHONCOERCECLOCALE and no row number of the caller" \
  "unset|unset|unset|unset" "$(cat "$WORK/runner-marks/given" 2>/dev/null)"
(unset LC_ALL LC_CTYPE LANG; export IDD_RQ_COERCE=warn PYTHONCOERCECLOCALE=0 RUNNER_MARKS="$WORK/runner-marks"; runner env)
assert_eq "runner: and a PYTHONCOERCECLOCALE the caller had set reaches the block as it was" \
  "unset|warn|unset|unset" "$(cat "$WORK/runner-marks/given" 2>/dev/null)"
# The line is run with every `exec python3` in it replaced by a function that ends the subshell, as exec would: this
# check starts no Python, so it cannot start this suite again. A line that still holds an exec is not run.
handed=$( (unset IDD_RQ_SERIAL IDD_RQ_BLOCK; PYTHONCOERCECLOCALE=warn; export PYTHONCOERCECLOCALE
           line=$(grep -m1 -F 'exec python3 "$HERE/run_parallel.py"' "$HERE/test.sh" | head -n 1); run=${line//exec python3/in_place_of_python}
           [ -n "$run" ] && [ "${run#*exec }" = "$run" ] && eval "$run") 2>&1)
assert_eq "runner: the line of this file that starts it tells Python to leave the locale alone, and passes on what the caller had set" \
  "0|warn|run_parallel.py" "$handed"
one_shell=$(env -u IDD_RQ_BLOCK IDD_RQ_SERIAL=1 IDD_RQ_ROW=2 bash -c 'eval "$(sed -n "1,/^rows_end()/p" "$0")"
  for r in a b c; do this_row || continue; done; printf "%s of %s|%s" "$ROWS_RAN" "$ROW_AT" "${IDD_RQ_ROW-unset}"' "$HERE/test.sh" 2>&1)
assert_eq "runner: run as one shell with a row number left in the environment, this file still runs every row of a table" "3 of 3|unset" "$one_shell"

# ── block: the-two-tables ──
echo "── the two tables ──"
# spec-example: idd-all-rest / argument forms
# spec-example: idd-all-rest / class precedence
python3 "$HERE/tables_check.py" > "$WORK/tables.out" 2>&1; rc=$?
assert_exit "tables_check.py passes (argument forms, class precedence, 2048 combinations)" 0 "$rc"
[ "$rc" = 0 ] || tail -20 "$WORK/tables.out"

OUT=$(rq args --); rc=$?
assert_exit "args: no argument exits 0" 0 "$rc"
assert_eq "args: no argument is rest" "rest" "$(printf '%s' "$OUT" | jget mode)"
OUT=$(rq args -- rest "#12"); rc=$?
assert_exit "args: rest with another positional exits 1" 1 "$rc"
assert_eq "args: rest with another positional is refused" "refuse" "$(printf '%s' "$OUT" | jget mode)"
assert_true "args: a refusal carries a reason" '[ "$(printf "%s" "$OUT" | jget reason)" != "<missing>" ]'
OUT=$(rq args -- "#12"); rc=$?
assert_exit "args: one issue exits 0" 0 "$rc"
assert_eq "args: one issue is other" "other" "$(printf '%s' "$OUT" | jget mode)"
OUT=$(rq args -- --reveiw); rc=$?
assert_exit "args: an unknown flag exits 1" 1 "$rc"
assert_eq "args: an unknown flag is refused" "refuse" "$(printf '%s' "$OUT" | jget mode)"
# spec-example: idd-all-rest / argument forms (the flags of the single-issue pipeline)
STEP02_FLAGS=$(awk '/^while \[ \$# -gt 0 \]; do$/{f=1} f&&/^# <<< arg-parse/{exit} f' "$SKILL" | grep -oE '^    --[a-z-]+\)' | tr -d ' )' | LC_ALL=C sort -u | tr '\n' ' ')
RQ_FLAGS=$(python3 -c 'import importlib.util,sys; s=importlib.util.spec_from_file_location("rq", sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print(" ".join(sorted(set(m.FLAGS) | set(m.VALUED))) + " ")' "$RQ")
assert_eq "args: the flags Step 0.2 of the skill parses are the flags rest-queue.py knows" "$STEP02_FLAGS" "$RQ_FLAGS"
OUT=$(rq args -- "#19" --stop early --keep-branch); rc=$?
assert_eq "args: a call with --stop and --keep-branch is other" "0|other" "$rc|$(printf '%s' "$OUT" | jget mode)"
OUT=$(rq args -- last); rc=$?
assert_exit "args: the word last exits 1" 1 "$rc"
assert_grep "args: and the reason names rest" "rest" "$(printf '%s' "$OUT" | jget reason)"
OUT=$(rq args -- ''); rc=$?
assert_exit "args: an empty argument exits 1" 1 "$rc"

# ── block: reading-and-ordering ──
echo "── reading and ordering ──"
# spec-example: idd-all-rest / four candidates in run order
new order 9 12:diag=Simple 3 20:diag=Plan
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "list: exits 0" 0 "$rc"
assert_eq "list: diagnosed candidates first, then by number" "[12,20,3,9]" "$(printf '%s' "$OUT" | jget order)"
assert_eq "list: the open count" "4" "$(printf '%s' "$OUT" | jget open)"

# fake gh self-check: two pages are two requests
new pages 1 2 3
echo 2 > "$G/page-size"
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "list: three issues over two pages" 0 "$rc"
assert_eq "list: all three issues are read" "[1,2,3]" "$(printf '%s' "$OUT" | jget order)"
assert_eq "list: the query ran once per page" "2" "$(grep -c '"graphql"' "$G/calls.log")"

# spec-example: idd-all-rest / second page fails
new page-fail 1 2 3
echo 2 > "$G/page-size"; echo 2 > "$G/fail-page"
OUT=$(rq list --repo "$REPO" --json 2>"$S/err"); rc=$?
assert_exit "list: a failed page exits 3" 3 "$rc"
assert_eq "list: a failed page prints no list" "" "$OUT"
assert_true "list: a failed page says why on stderr" '[ -s "$S/err" ]'

# spec-example: idd-all-rest / Diagnosis older than the last 100 comments
new long 7:diag=Simple,comments=130 8
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "list: an issue with 130 comments" 0 "$rc"
assert_eq "list: its old Diagnosis is found (actionable, not undiagnosed)" "[7]" "$(printf '%s' "$OUT" | jget diagnosed)"
assert_eq "list: and it runs before the undiagnosed issue" "[7,8]" "$(printf '%s' "$OUT" | jget order)"
assert_output_grep "list: all comments of #7 were read" "repos/o/r/issues/7/comments" "$G/calls.log"
refute_output_grep "list: comments of #8 were not read again" "repos/o/r/issues/8/comments" "$G/calls.log"

# every class from real inputs (the judgements come from actionability.sh, intent.py and ghread.py)
new classes 1:author=outsider 2:author=botty 3:author=none 4:editor=outsider 5:labels=epic \
  6:html=body-two-rows 7:labels=parking-lot 8:diag=parked 9:blocking=waiting-for-upstream 10:diag=meeting \
  11:html=body-verified 12:html=body-fenced-phase,diag=Plan 13 14:diag=Simple 15:labels=north-star \
  16:commenter=outsider 17:bot=helper-bot 18:commenter=outsider,comments=130 19:html=body-tracking
: > "$G/perm-helper-bot.500"     # a bot's permission is never read: it would end the command here
echo '{"permission": "read", "role_name": "read"}' > "$G/perm-outsider.json"
: > "$G/perm-botty.404"
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "classes: exits 0" 0 "$rc"
assert_eq "classes: outsider (author without write access, app account, gone account, outside edit, outside comment, an old outside comment)" "[1,2,3,4,16,18]" "$(printf '%s' "$OUT" | jget classes.outsider)"
assert_eq "classes: tracker (the two labels, and a body whose Phase line says tracking, #357)" "[5,15,19]" "$(printf '%s' "$OUT" | jget classes.tracker)"
assert_eq "classes: needs-person" "[6]" "$(printf '%s' "$OUT" | jget classes.needs-person)"
assert_eq "classes: parked (label, and a deferral in Complexity)" "[7,8]" "$(printf '%s' "$OUT" | jget classes.parked)"
assert_eq "classes: blocked" "[9]" "$(printf '%s' "$OUT" | jget classes.blocked)"
assert_eq "classes: meeting" "[10]" "$(printf '%s' "$OUT" | jget classes.meeting)"
assert_eq "classes: verified" "[11]" "$(printf '%s' "$OUT" | jget classes.verified)"
assert_eq "classes: candidate (a Phase line inside a code block does not count; a bot comment does not hold an issue back)" "[12,13,14,17]" "$(printf '%s' "$OUT" | jget classes.candidate)"
assert_eq "classes: run order" "[12,14,13,17]" "$(printf '%s' "$OUT" | jget order)"
assert_eq "classes: both questions of #6 are listed" "2" "$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["questions"]["6"]))')"
assert_eq "classes: every issue is in exactly one class" "19" "$(printf '%s' "$OUT" | python3 -c 'import json,sys; c=json.load(sys.stdin)["classes"]; a=[n for v in c.values() for n in v]; print(len(a) if len(a)==len(set(a)) else "duplicates")')"

# spec-example: idd-all-rest / edited by an account that cannot be read
new edited 5 6:editor=me 7:edited=yes
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "edited: exits 0" 0 "$rc"
assert_eq "edited: never edited, and edited by an account with write access, are candidates" "[5,6]" "$(printf '%s' "$OUT" | jget order)"
assert_eq "edited: edited by an account GitHub does not return is an outsider issue" "[7]" "$(printf '%s' "$OUT" | jget classes.outsider)"
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); del d[0]["lastEditedAt"]; json.dump(d, open(p,"w"))' "$G/issues.json"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_exit "edited: a node without the time of the last edit exits 3" 3 "$rc"

# spec-example: idd-all-rest / the account that released an issue
new released 1:unlabeled=parking-lot/outsider 2:unlabeled=epic/outsider 3:unlabeled=north-star/outsider 4:reopened=outsider \
  5:unlabeled=parking-lot/me 6:reopened=me 7:unlabeled=bug/outsider 8:unlabeled=parking-lot/outsider+parking-lot/me \
  9:unlabeled=parking-lot/me+parking-lot/outsider 10:reopened=none 11:unlabeled=parking-lot/bot:helper-bot \
  12:reopened=me,events=150 13 14:unlabeled=Epic/outsider 15:unlabeled=epic/me+bug/outsider,reopened=outsider+me \
  16:unlabeled=bug/none 17:reopened=none+me 18:reopened=me
: > "$G/perm-helper-bot.500"     # a bot's permission is never read: it would end the command here
echo '{"permission": "triage", "role_name": "triage"}' > "$G/perm-outsider.json"
OUT=$(rq list --repo "$REPO" --json); rc=$?
assert_exit "released: exits 0" 0 "$rc"
assert_eq "released: outsider (each of the three labels taken off by a triage account, reopened by one, the newest of two removals, an event without an account, more events than were read, a label in another letter case)" \
  "[1,2,3,4,9,10,12,14]" "$(printf '%s' "$OUT" | jget classes.outsider)"
assert_eq "released: candidates (released by an account with write access, another label, the newest removal and the newest reopening by one, a bot, no event, another label taken off by an account GitHub does not return, an event without an account that a later one by a writer supersedes)" \
  "[5,6,7,8,11,13,15,16,17,18]" "$(printf '%s' "$OUT" | jget order)"
assert_eq "released: the events came with the one query of the open issues" "1" "$(grep -c '"graphql"' "$G/calls.log" | tr -d ' ')"
assert_true "released: and the query asks for the removals and the reopenings only" 'grep -F "itemTypes:[UNLABELED_EVENT,REOPENED_EVENT]" "$G/calls.log" > /dev/null'
rq list --repo "$REPO" > "$S/list.out" 2>&1
assert_true "released: the plain list says what the class holds" 'grep -E "taken off.*reopened.*\(8\): #1 #2 #3 #4 #9 #10 #12 #14$" "$S/list.out" > /dev/null'
# one event that GitHub returns as nothing holds back its issue only (PR #854 review): the others are classified as usual
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); [x for x in d if x["number"] == 18][0]["timelineItems"]["nodes"].append(None); json.dump(d, open(p,"w"))' "$G/issues.json"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_exit "released: an event GitHub returns as nothing does not fail the command" 0 "$rc"
assert_eq "released: that issue is set aside as an outsider issue" "[1,2,3,4,9,10,12,14,18]" "$(printf '%s' "$OUT" | jget classes.outsider)"
assert_eq "released: and the others are classified as before" "[5,6,7,8,11,13,15,16,17]" "$(printf '%s' "$OUT" | jget order)"
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); del d[12]["timelineItems"]["filteredCount"]; json.dump(d, open(p,"w"))' "$G/issues.json"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_eq "released: an answer without the count of the events exits 3 and prints no list" "3|" "$rc|$OUT"
issues 5; python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); del d[0]["timelineItems"]; json.dump(d, open(p,"w"))' "$G/issues.json"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_eq "released: an answer without the events exits 3 and prints no list" "3|" "$rc|$OUT"

# spec-example: idd-all-rest / a body GitHub renders as nothing
new unreadable 5 6:html=body-comment-only 7:html=body-comment-only,author=outsider
echo '{"permission": "read", "role_name": "read"}' > "$G/perm-outsider.json"
assert_true "unreadable: the fixture has text and GitHub's rendering of it is empty" '[ -s "$HERE/fixtures/body-comment-only.md" ] && [ ! -s "$HERE/fixtures/body-comment-only.html" ]'
OUT=$(rq list --repo "$REPO" --json 2>"$S/err"); rc=$?
assert_exit "unreadable: one issue without a rendering does not fail the command" 0 "$rc"
assert_eq "unreadable: that issue has its own class" "[6]" "$(printf '%s' "$OUT" | jget classes.unreadable)"
assert_eq "unreadable: by an account without write access it is an outsider issue" "[7]" "$(printf '%s' "$OUT" | jget classes.outsider)"
assert_eq "unreadable: the run order holds the other candidate" "[5]" "$(printf '%s' "$OUT" | jget order)"
rq list --repo "$REPO" > "$S/list.out" 2>&1
assert_true "unreadable: the plain list names the class and the issue" 'grep -E "no rendering.*\(1\): #6$" "$S/list.out" >/dev/null'
refute_output_grep "list: prints no issue title" "SECRET-TITLE-TEXT" "$S/list.out"

new perm500 1:author=flaky
: > "$G/perm-flaky.500"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_exit "list: a permission read that fails (not 404) exits 3" 3 "$rc"
assert_eq "list: and prints no list" "" "$OUT"

new missing-field 1
python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); del d[0]["bodyHTML"]; json.dump(d, open(p,"w"))' "$G/issues.json"
OUT=$(rq list --repo "$REPO" --json 2>/dev/null); rc=$?
assert_exit "list: a node without an expected field exits 3" 3 "$rc"
assert_eq "list: and prints no list" "" "$OUT"

# a gate that cannot be evaluated ends the command: a copy of the helper without lib/actionability.sh
new gate-missing 1:diag=Simple
mkdir -p "$S/copy"; cp "$RQ" "$S/copy/rest-queue.py"; cp -R "$PLUGIN/scripts/lib" "$S/copy/lib"; rm "$S/copy/lib/actionability.sh"
OUT=$(python3 "$S/copy/rest-queue.py" list --repo "$REPO" --json 2>"$S/err"); rc=$?
assert_exit "list: a gate that cannot be evaluated exits 3" 3 "$rc"
assert_eq "list: and prints no list" "" "$OUT"
assert_eq "list: the reason is one line" "1" "$(wc -l < "$S/err" | tr -d ' ')"

# ── block: open-clarity-rows ──
echo "── open clarity rows ──"
# spec-example: idd-all-rest / two open rows and one resolved row
ROWS=$(python3 - "$PLUGIN/scripts/lib" "$HERE/fixtures" <<'PY'
import json, sys
sys.path.insert(0, sys.argv[1])
import intent
fx = sys.argv[2]
read = lambda n, e: open(f"{fx}/{n}.{e}", encoding="utf-8").read()
issue = {"body": read("body-three-rows", "md"), "body_html": read("body-three-rows", "html")}
rows = intent.open_clarity_rows(issue)
plain = {"body": read("body-verified", "md"), "body_html": read("body-verified", "html")}
print(json.dumps({"count": len(rows), "first": "first thing" in rows[0] if rows else False,
                  "second": "third thing" in rows[1] if len(rows) > 1 else False,
                  "single": intent.open_clarity_row(issue) == (rows[0] if rows else None),
                  "none": intent.open_clarity_rows(plain) == [] and intent.open_clarity_row(plain) is None}))
PY
)
assert_eq "clarity: two open rows, in document order, and the single-row function returns the first" \
  '{"count":2,"first":true,"second":true,"single":true,"none":true}' "$(printf '%s' "$ROWS" | python3 -c 'import json,sys; print(json.dumps(json.load(sys.stdin), separators=(",",":")))')"

# ── block: the-run ──
echo "── the run ──"
# spec-example: idd-all-rest / a spawned issue is picked up
new spawn 5 9
run start --path PR --review no > "$S/start.out" 2>&1; rc=$?
assert_exit "spawn: start exits 0" 0 "$rc"
assert_eq "spawn: first next is #5" "5" "$(run next | jget next)"
assert_eq "spawn: #5 is recorded as stopped" "stopped" "$(run record --issue 5 --reason 'verify gate: not_clean' | jget outcome)"

assert_eq "spawn: next is #9" "9" "$(run next | jget next)"
issues 5 12; echo CLOSED > "$G/state-9"     # #9 was closed, #12 was opened during the run
assert_eq "spawn: #9 is recorded as closed" "closed" "$(run record --issue 9 | jget outcome)"

assert_eq "spawn: the new issue #12 is handed out" "12" "$(run next | jget next)"
run record --issue 12 --reason "stopped at the PR" > /dev/null
OUT=$(run next)
assert_eq "spawn: then the run is done" "true" "$(printf '%s' "$OUT" | jget done)"
assert_eq "spawn: and #5 is not handed out again" "null" "$(printf '%s' "$OUT" | jget next)"

# spec-example: idd-all-rest / the in-flight issue is repeated
new inflight 5 9
run start --path PR --review no > /dev/null 2>&1
run next > /dev/null
OUT=$(run next)
assert_eq "in flight: the same issue is repeated, with its directory and no branch" "5|true|$(dir_of 5)|null|no" "$(for k in next in_flight dir branch review; do printf '%s' "$OUT" | jget $k; done | paste -sd'|' -)"
assert_eq "in flight: the state holds one attempt" "1" "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["attempts"]))' "$(state_file)")"

# spec-example: idd-all-rest / the in-flight issue names its branch
new inflight-branch 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; git -C "$(dir_of 5)" checkout -q -b idd/5-x
OUT=$(run next 2> /dev/null)
assert_eq "in flight: the issue names the branch its directory is on" "5|true|idd/5-x" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)|$(printf '%s' "$OUT" | jget branch)"
git -C "$(dir_of 5)" checkout -q -b other
assert_eq "in flight: a branch that is not one of the issue is not named" "null" "$(run next 2> /dev/null | jget branch)"

# spec-example: idd-all-rest / outcomes by issue state
new out-closed 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; echo CLOSED > "$G/state-5"
OUT=$(run record --issue 5)
assert_eq "outcome: CLOSED without a reason" "closed|" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget reason)"
new out-open-reason 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(run record --issue 5 --reason "verify gate: not_clean")
assert_eq "outcome: OPEN with a reason" "stopped|verify gate: not_clean" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget reason)"
new out-open-none 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(run record --issue 5)
assert_eq "outcome: OPEN without a reason" "stopped|no reason given" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget reason)"
new out-claimed 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(run record --issue 5 --reason "merged and closed")
assert_eq "outcome: an open issue is stopped whatever the caller says" "stopped" "$(printf '%s' "$OUT" | jget outcome)"
new out-wrong 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
cp "$(state_file)" "$S/before.json"
run record --issue 9 > /dev/null 2>&1; rc=$?
assert_exit "record: an issue that is not in flight exits 1" 1 "$rc"
require "record: and the state is unchanged" cmp -s "$S/before.json" "$(state_file)"

# spec-example: idd-all-rest / stop ends the run
new cont 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason x > /dev/null
assert_eq "one stopped issue does not end the run" "9" "$(run next | jget next)"
new stop 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason x > /dev/null
run stop --reason "default branch could not be fast-forwarded" > /dev/null 2>&1; rc=$?
assert_exit "stop: exits 0" 0 "$rc"
OUT=$(run next)
assert_eq "stop: next names the reason and hands out nothing" '{"next":null,"stopped":"default branch could not be fast-forwarded"}' \
  "$(printf '%s' "$OUT" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(json.dumps({"next": d["next"], "stopped": d["stopped"]}, separators=(",",":")))')"
assert_eq "stop: #9 was not handed out" "1" "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["attempts"]))' "$(state_file)")"

# spec-example: idd-all-rest / resume within 24 hours
new resume 5 9
write_state 2 '[{"issue": 5, "outcome": "stopped", "reason": "verify gate: not_clean"}]'
run start --path PR --review no --take-over > "$S/start.out" 2>&1; rc=$?
assert_exit "resume: start --take-over exits 0" 0 "$rc"
assert_output_grep "resume: start says the run is resumed" "resumed" "$S/start.out"
assert_output_grep "resume: with one attempt" "1 attempt" "$S/start.out"
assert_output_grep "resume: the list names issue numbers" "#9" "$S/start.out"
refute_output_grep "resume: the list prints no issue title" "SECRET-TITLE-TEXT" "$S/start.out"
refute_output_grep "resume: the list prints no issue text" "SECRET-BODY-TEXT" "$S/start.out"
assert_true "resume: the fixture issues do carry that title" 'grep -q "SECRET-TITLE-TEXT" "$G/issues.json"'
assert_eq "resume: starting counts as activity (updated_at is now, not 2 hours ago)" "fresh" "$(python3 -c 'import calendar,json,sys,time; s=json.load(open(sys.argv[1])); t=calendar.timegm(time.strptime(s["updated_at"], "%Y-%m-%dT%H:%M:%SZ")); print("fresh" if time.time()-t < 300 else "stale")' "$(state_file)")"
assert_eq "resume: next is #9, not #5" "9" "$(run next | jget next)"
run start --path PR --review no --take-over > /dev/null 2>&1    # a start that takes the run over
assert_eq "resume: a start --take-over keeps the attempts" "2" "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["attempts"]))' "$(state_file)")"

# spec-example: idd-all-rest / a state older than 24 hours starts a new run
new expired 5 9
write_state 25 '[{"issue": 5, "outcome": "stopped", "reason": "verify gate: not_clean"}]'
run start --path PR --review no > "$S/start.out" 2>&1
refute_output_grep "expired: start does not resume" "resumed" "$S/start.out"
assert_eq "expired: next is #5 again" "5" "$(run next | jget next)"

# spec-example: idd-all-rest / report with one closed, one stopped and one waiting issue
new report 5 9 14:html=body-two-rows
run start --path PR --review no > /dev/null 2>&1
run next > /dev/null; issues 9 14:html=body-two-rows; echo CLOSED > "$G/state-5"; run record --issue 5 > /dev/null
run next > /dev/null; run record --issue 9 --reason "verify gate: not_clean" > /dev/null
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report: exits 0" 0 "$rc"
assert_true "report: #5 is under closed" 'grep -A1 -E "^closed \(1\):$" "$S/report.out" | grep -qx "  #5"'
assert_output_grep "report: #9 with its reason" "#9 — verify gate: not_clean" "$S/report.out"
assert_output_grep "report: the first question of #14" "Does alpha include beta?" "$S/report.out"
assert_output_grep "report: the second question of #14" "Which file holds gamma?" "$S/report.out"
assert_file_absent "report: the run state is deleted" "$(state_file)"
run next > /dev/null 2>&1; rc=$?
assert_exit "report: a later next exits 1" 1 "$rc"

refute_output_grep "report: prints no issue title" "SECRET-TITLE-TEXT" "$S/report.out"

# spec-example: idd-all-rest / an attempted issue is not listed as not run
new report-attempted 5 8:html=body-verified
run start --path PR --review no > /dev/null 2>&1
run next > /dev/null; run record --issue 5 --reason "verify gate: not_clean" > /dev/null
issues 5:html=body-verified 8:html=body-verified      # by the time of the report #5 shows the phase verified too
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report (attempted): exits 0" 0 "$rc"
VLINE=$(grep -E '^not run — already verified' "$S/report.out")
assert_grep "report (attempted): the verified line names #8" "#8" "$VLINE"
refute_grep "report (attempted): and does not name #5" "#5" "$VLINE"
assert_output_grep "report (attempted): #5 is under stopped" "#5 — verify gate: not_clean" "$S/report.out"
assert_grep "report (attempted): a verified issue continues when it is named" "/idd-all #N" "$VLINE"
new report-existing 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason "existing work: PR #77" > /dev/null
run report > "$S/report.out" 2>&1
assert_output_grep "report: an issue with existing work is left for a person" "existing work is left for a person" "$S/report.out"
assert_output_grep "report: whose reason names what to look at" "names the pull request, the branch or the directory to look at" "$S/report.out"

# spec-example: idd-all-rest / a stopped issue carries its open questions
new report-asked 5 14:html=body-two-rows
run start --path PR --review no > /dev/null 2>&1
run next > /dev/null; run record --issue 5 --reason "verify gate: not_clean" > /dev/null
issues 5:html=body-three-rows 14:html=body-two-rows      # by the time of the report #5 shows two open rows
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report (asked): exits 0" 0 "$rc"
assert_eq "report (asked): #5 is named once" "1" "$(grep -c '#5\b' "$S/report.out")"
STOPPED_BLOCK=$(awk '/^stopped \(/{f=1; next} f&&/^[^ ]/{exit} f' "$S/report.out")
assert_grep "report (asked): under stopped, with its reason" "#5 — verify gate: not_clean" "$STOPPED_BLOCK"
assert_eq "report (asked): followed by its two open rows" "2" "$(printf '%s\n' "$STOPPED_BLOCK" | grep -c '^    - ')"
assert_grep "report (asked): the first row of #5" "first thing" "$STOPPED_BLOCK"
WAITING_BLOCK=$(awk '/^waiting for a person \(/{f=1; print; next} f&&/^[^ ]/{exit} f' "$S/report.out")
assert_grep_re "report (asked): one issue waits for a person" '^waiting for a person \(1\):' "$WAITING_BLOCK"
assert_grep "report (asked): it is #14" "#14" "$WAITING_BLOCK"
refute_grep "report (asked): and not #5" "#5" "$WAITING_BLOCK"
new report-flight 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
issues 5:html=body-two-rows
run report > "$S/report.out" 2>&1
assert_output_grep "report: an issue in flight keeps its open questions too" "Does alpha include beta?" "$S/report.out"
assert_true "report: and it is not listed as waiting" 'grep -E "^waiting for a person \(0\)" "$S/report.out" >/dev/null'

# spec-example: idd-all-rest / a question that came up in the diagnosis stops the issue before it is implemented
new recheck-after 5:diag=premise1 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(run recheck --issue 5 2> "$S/err"); rc=$?
assert_eq "recheck: no open row in the body of #5: exits 0" "0|0" "$rc|$(printf '%s' "$OUT" | jget questions)"
issues 5:html=body-two-rows 9      # the diagnosis wrote two questions into the body
run recheck --issue 5 > "$S/out" 2> "$S/err"; rc=$?
assert_exit "recheck: two open rows: exits 1" 1 "$rc"
assert_eq "recheck: on one line, which names #5 and holds both questions" "1|1" "$(grep -c '#5 has 2 open question(s).*Does alpha include beta?.*Which file holds gamma?' "$S/err")|$(wc -l < "$S/err" | tr -d ' ')"
sed 's/^rest-queue: //' "$S/err" | run record --issue 5 --reason-stdin > /dev/null 2>&1; rc=$?
assert_exit "recheck: that line is recorded as the reason of #5" 0 "$rc"
assert_grep_re "recheck: and the run holds both questions as that reason" 'alpha include beta\?.*holds gamma\?' "$(python3 -c 'import json,sys; print([x.get("reason") for x in json.load(open(sys.argv[1]))["attempts"] if x["issue"] == 5][0])' "$(state_file)")"
assert_eq "recheck: and next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
run recheck --issue 5 > /dev/null 2> "$S/err"; assert_exit "recheck: #5 is no longer in flight: exits 1" 1 "$?"
: > "$G/issue-9.fail"; run recheck --issue 9 > /dev/null 2>&1; assert_exit "recheck: the issue cannot be read: exits 3, not 0" 3 "$?"
rm "$G/issue-9.fail"; issues 9:html=body-comment-only
run recheck --issue 9 > /dev/null 2> "$S/err"; rc=$?
assert_eq "recheck: a body GitHub renders as nothing: exits 1 and says it cannot be read" "1|1" "$rc|$(grep -c 'cannot be read as GitHub renders it' "$S/err")"
# spec-example: idd-all-rest / the diagnosis says whether the premise of the issue still holds
for k in 1 2 3; do assert_eq "recheck (premise $k of 6): exits 0" "0" "$(recheck_premise "s$k" "diag=premise$k")"; done
for k in 4 5 6; do
  assert_eq "recheck (premise $k of 6): exits 1" "1" "$(recheck_premise "s$k" "diag=premise$k")"
  assert_grep "recheck (premise $k of 6): its line gives the score and the reason" "may no longer hold ($k of 6: src/old.py of the body (line 3) is read)" "$(cat "$WORK/premise-s$k/err")"
done
for spec in "none|" "unsaid|diag=Simple" "hidden|diag=premisehidden"; do
  assert_eq "recheck (premise, ${spec%%|*}): exits 1" "1" "$(recheck_premise "${spec%%|*}" "${spec#*|}")"
  assert_grep "recheck (premise, ${spec%%|*}): its line says the Diagnosis does not say" "does not say whether the premise" "$(cat "$WORK/premise-${spec%%|*}/err")"
done
# The program is written to a file first, then run (#785): bash 3.2, the /bin/bash of macOS, cannot parse a
# here-document with backquotes inside $(...).
cat > "$WORK/premise.py" <<'PREMISE_PY'
import sys
sys.path.insert(0, sys.argv[1]); import intent
D = "## Diagnosis\n\n### Type\nbug\n\n"; L = "- **Premise**: 2 — ok\n"
def said(body, assoc="OWNER", more=()):
    return intent.premise([{"assoc": assoc, "body": body}, *more])
print(said(D + "### Premise\n" + L), said(D + "### Premise\n\n" + L), said(D + "```\n### Premise\n" + L + "```\n"),
      said(D + "### Premise\n" + L + "\n###   Premise\n- **Premise**: 5 — gone\n"), said(D + "### Premise\n" + L + "\n###\tPremise\n- **Premise**: 5 — gone\n"), said(D + "### Premise\n" + L + "\n  ### Premise ##\n- **Premise**: 5 — gone\n"), said(D + "```x``` is text\n\n```\n### Premise\n" + L + "```\n"), said(D + "### Premise\n    " + L), said(D + "### Premise\n```\nx\n```\n" + L), said(D + "```\nx\n```~\n### Premise\n" + L + "```\n"), said(D + "### Premise\n" + L + "\n### Premise\n" + L), said(D + "### Premise\n- **Premise**: 7 — ok\n"),
      said(D + "### Premise\n- **Premise**: 2 —\n"), said(D + "### Premise\n\n### Impact\n" + L), said(D + "### Premise\n" + L, "NONE"),
      said(D + "### Premise\n" + L, more=[{"assoc": "OWNER", "body": D + "### Premise\n- **Premise**: 5 — gone\n"}]), sep="|")
PREMISE_PY
OUT=$(python3 "$WORK/premise.py" "$PLUGIN/scripts/lib")
assert_eq "premise: read from the newest trusted Diagnosis, one section outside a fence, score and reason both there" \
  "(2, 'ok')|(2, 'ok')|None|None|None|None|None|None|None|None|None|None|None|None|None|(5, 'gone')" "$OUT"
# #761: an HTML comment is not drawn, so what it holds is no section, no line of one, and no fence
cat > "$WORK/premise-hidden.py" <<'HIDDEN_PY'
import sys
sys.path.insert(0, sys.argv[1]); import intent
D = "## Diagnosis\n\n### Type\nbug\n\n"; L = "- **Premise**: 2 — ok\n"; P = "### Premise\n"
def said(body):
    return intent.premise([{"assoc": "OWNER", "body": body}])
print(said(D + "<!--\n" + P + L + "-->\n"), said(D + "  <!-- a\n\n" + P + L), said(D + "<!--\n" + P + "- **Premise**: 1 — x\n-->\n" + P + "- **Premise**: 5 — gone\n"),
      said(D + P + "<!-- why -->\n" + L), said(D + "<!--\n```\n-->\n" + P + L), said(D + "```\n<!--\n```\n" + P + L),
      said(D + "`<!--` is text\n\n" + P + L), said(D + "    <!--\n\n" + P + L), sep="|")
HIDDEN_PY
assert_eq "premise: what stands in an HTML comment is not read, and one inside a code fence hides nothing (#761)" \
  "None|None|(5, 'gone')|(2, 'ok')|(2, 'ok')|(2, 'ok')|(2, 'ok')|(2, 'ok')" "$(python3 "$WORK/premise-hidden.py" "$PLUGIN/scripts/lib")"
DIAG_SKILL="$PLUGIN/skills/idd-diagnose/SKILL.md"
S25=$(awk '/^### Step 2.5: Premise check/{f=1; next} f&&/^### /{exit} f' "$DIAG_SKILL")
assert_eq "skill: idd-diagnose Step 2.5 has one row for each score, 1 to 6" "1 2 3 4 5 6" "$(printf '%s\n' "$S25" | sed -n 's/^| \([0-9]\) |.*| .*|$/\1/p' | tr '\n' ' ' | sed 's/ $//')"
assert_eq "skill: that step stands before the step that posts the report" "2.5 3" "$(sed -E -n 's/^### Step (2\.5|3): .*/\1/p' "$DIAG_SKILL" | tr '\n' ' ' | sed 's/ $//')"
assert_eq "skill: the line of the report template, filled in, is one the function reads" "(4, 'a reason')" "$(
  sed -n 's/^- \*\*Premise\*\*: {1-6} — {.*}$/- **Premise**: 4 — a reason/p' "$DIAG_SKILL" | python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import intent; print(intent.premise([{"assoc": "OWNER", "body": "## Diagnosis\n\n### Premise\n" + sys.stdin.read()}]))' "$PLUGIN/scripts/lib")"
S4=$(awk '/^4\. /{f=1} /^5\. 記下/{exit} f' "$SKILL")
assert_grep "skill: step 4 runs recheck between Phase 2 and Phase 3 (#666)" 'rest-queue.py" recheck --cwd "$REST_ROOT" --repo "$GITHUB_REPO" --issue "$N" --token "$TOKEN"' "$S4"

# spec-example: idd-all-rest / a closed issue that was reopened carries its open questions
new report-reopened 5 9
run start --path PR --review no > /dev/null 2>&1
run next > /dev/null; echo CLOSED > "$G/state-5"; run record --issue 5 > /dev/null
issues 5:html=body-two-rows 9      # #5 is open again, with two open clarity rows
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report (reopened): exits 0" 0 "$rc"
CLOSED_BLOCK=$(awk '/^closed \(/{f=1; print; next} f&&/^[^ ]/{exit} f' "$S/report.out")
assert_grep_re "report (reopened): #5 is under closed" '^  #5$' "$CLOSED_BLOCK"
assert_grep_re "report (reopened): with a note that it is open again" '^    open again$' "$CLOSED_BLOCK"
assert_eq "report (reopened): followed by its two open rows" "2" "$(printf '%s\n' "$CLOSED_BLOCK" | grep -c '^    - ')"
WAITING_BLOCK=$(awk '/^waiting for a person \(/{f=1; print; next} f&&/^[^ ]/{exit} f' "$S/report.out")
refute_grep "report (reopened): and #5 is not listed as waiting" "#5" "$WAITING_BLOCK"
assert_eq "report (reopened): #5 is named nowhere outside the closed part" "0" "$(awk '/^closed \(/{f=1; next} f&&/^[^ ]/{f=0} !f' "$S/report.out" | grep -c '#5\b')"

# spec-example: idd-all-rest / a reason with a line break is printed on one line
new one-line 5 9
mkdir -p "$T/.claude/.idd/state"
python3 - "$(state_file)" <<'PY'
import json, sys, time
stamp = lambda t: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))
now = time.time()
json.dump({"version": 7, "repo": "o/r", "path": "PR", "default": "main", "origin": sys.argv[1][:-len("/.claude/.idd/state/idd-all-rest.json")] + ".origin/o/r.git", "review": False, "started_at": stamp(now - 600), "updated_at": stamp(now - 300),
           "token_digest": __import__("hashlib").sha256(b"00112233445566778899aabb").hexdigest(),
           "attempts": [{"issue": 5, "handed_at": stamp(now - 500), "outcome": "stopped",
                         "reason": "verify gate\nSECOND-LINE of the issue reason", "recorded_at": stamp(now - 400)},
                        {"issue": 6, "handed_at": stamp(now - 450), "outcome": "stopped",
                         "reason": "a\tTAB-FOLLOWS " + "x" * 400, "recorded_at": stamp(now - 350)}],
           "stop": {"reason": "first line\nSECOND-LINE of the stop reason", "at": stamp(now - 300)}}, open(sys.argv[1], "w"))
PY
run start --path PR --review no --take-over > "$S/start.out" 2>&1; rc=$?
assert_exit "one line: start exits 0" 0 "$rc"
assert_true "one line: no line of start begins with the second line" '! grep -E "^SECOND-LINE" "$S/start.out" >/dev/null'
assert_true "one line: start holds both parts of the stop reason on one line" 'grep -E "first line SECOND-LINE of the stop reason" "$S/start.out" >/dev/null'
OUT=$(run next)
assert_eq "one line: next gives the stop reason on one line" "first line SECOND-LINE of the stop reason" "$(printf '%s' "$OUT" | jget stopped)"
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "one line: report exits 0" 0 "$rc"
assert_true "one line: no line of report begins with the second line" '! grep -E "^SECOND-LINE" "$S/report.out" >/dev/null'
assert_true "one line: report holds both parts of the stop reason on one line" 'grep -E "first line SECOND-LINE of the stop reason" "$S/report.out" >/dev/null'
assert_true "one line: and the issue reason on one line" 'grep -E "#5 — verify gate SECOND-LINE of the issue reason" "$S/report.out" >/dev/null'
L6=$(grep -F '#6 — ' "$S/report.out")
assert_true "one line: a tab in a reason is not printed" "! printf '%s' \"\$L6\" | grep -q \"\$(printf '\\t')\""
assert_true "one line: and a long reason is cut to the limit" '[ "$(printf "%s" "$L6" | sed "s/^  #6 — //" | wc -m)" -le 301 ]'

# spec-example: idd-all-rest / a long clarity row is printed in full
new report-long 5 14:html=body-long-row
assert_true "long row: the open row of the fixture is longer than 300 characters" '[ "$(grep -c "END-OF-QUESTION" "$HERE/fixtures/body-long-row.md")" = 1 ] && [ "$(grep "END-OF-QUESTION" "$HERE/fixtures/body-long-row.md" | wc -m)" -gt 300 ]'
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason x > /dev/null
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report (long row): exits 0" 0 "$rc"
assert_true "report (long row): the row is printed up to its last words" 'grep -E "^    - .*END-OF-QUESTION" "$S/report.out" >/dev/null'
assert_eq "report (long row): on one line" "1" "$(grep -c "END-OF-QUESTION" "$S/report.out")"

new report-unreadable 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason "stopped at the PR" > /dev/null
echo 1 > "$G/fail-page"
run report > "$S/report.out" 2>&1; rc=$?
assert_exit "report: still exits 0 when the list cannot be re-read" 0 "$rc"
assert_output_grep "report: the recorded result is still printed" "#5 — stopped at the PR" "$S/report.out"
assert_output_grep "report: and it says the list could not be read" "could not be read" "$S/report.out"
assert_file_absent "report: the run state is deleted" "$(state_file)"

new report-crash 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; run record --issue 5 --reason "stopped at the PR" > /dev/null
mkdir -p "$S/copy"; cp "$RQ" "$S/copy/rest-queue.py"; cp -R "$PLUGIN/scripts/lib" "$S/copy/lib"
printf '\n\ndef latest_diagnosis(comments):\n    raise RuntimeError("a failure nobody planned for")\n' >> "$S/copy/lib/ghread.py"
python3 "$S/copy/rest-queue.py" report --cwd "$T" --repo "$REPO" --token "$(run_token)" > "$S/report.out" 2>&1; rc=$?
assert_exit "report: an unplanned failure while re-reading the list still exits 0" 0 "$rc"
assert_output_grep "report: the recorded result is still printed after it" "#5 — stopped at the PR" "$S/report.out"
assert_output_grep "report: and it says the list could not be read" "could not be read" "$S/report.out"
assert_file_absent "report: and the run state is deleted" "$(state_file)"

# ── block: refusals ──
echo "── refusals ──"
new norun 5
for sub in next where record stop report; do
  case "$sub" in record) extra=(--issue 5) ;; stop) extra=(--reason x) ;; *) extra=() ;; esac
  if [ "$sub" = stop ]; then rq stop --cwd "$T" --token "$NO_TOKEN_YET" "${extra[@]}" > /dev/null 2>&1; rc=$?
  else run "$sub" ${extra[@]+"${extra[@]}"} > /dev/null 2>&1; rc=$?; fi
  assert_exit "no run: $sub exits 1" 1 "$rc"
done
rq next > /dev/null 2>&1; assert_exit "usage: next without arguments exits 2" 2 "$?"
rq bogus > /dev/null 2>&1; assert_exit "usage: an unknown subcommand exits 2" 2 "$?"
rq next --cwd "$T" --repo "not a repo" > /dev/null 2>&1; assert_exit "usage: a malformed repo exits 2" 2 "$?"
new symlink 5
mkdir -p "$S/elsewhere"; rm -rf "$T/.claude"; ln -s "$S/elsewhere" "$T/.claude"
run start --path PR --review no > /dev/null 2>&1; rc=$?
assert_exit "start: refuses a state directory behind a symlink (exit 3)" 3 "$rc"
assert_true "start: and writes nothing through it" '[ -z "$(ls -A "$S/elsewhere")" ]'
new start-fail 5
echo 1 > "$G/fail-page"
run start --path PR --review no > /dev/null 2>&1; rc=$?
assert_exit "start: exits 3 when the issues cannot be read" 3 "$rc"
assert_file_absent "start: and leaves no run state" "$(state_file)"
run stop --reason "the open issues could not be read" > /dev/null 2>&1; rc=$?
assert_exit "start failed: there is no run, so stop exits 1" 1 "$rc"
run report > /dev/null 2>&1; rc=$?
assert_exit "start failed: and report exits 1" 1 "$rc"
new start-fail-resume 5 9
write_state 2 '[{"issue": 5, "outcome": "stopped", "reason": "verify gate: not_clean"}]'
cp "$(state_file)" "$S/before.json"; echo 1 > "$G/fail-page"
run start --path PR --review no --take-over > /dev/null 2>&1; rc=$?
assert_exit "start failed on a run it would have resumed: exits 3" 3 "$rc"
require "start failed on a run it would have resumed: the state of that run is untouched" cmp -s "$S/before.json" "$(state_file)"
rm "$G/fail-page"
run start --path PR --review no --take-over > "$S/start.out" 2>&1
assert_output_grep "start failed on a run it would have resumed: a later start resumes it" "resumed" "$S/start.out"
assert_eq "start failed on a run it would have resumed: and #5 is not handed out again" "9" "$(run next | jget next)"

# ── block: failures-of-the-helper-itself ──
echo "── failures of the helper itself ──"
new unwritable 5
mkdir -p "$T/.claude/.idd"; : > "$T/.claude/.idd/state"      # the state directory cannot be created: a file is in the way
run start --path PR --review no > "$S/out" 2> "$S/err"; rc=$?
assert_exit "start: a run state that cannot be written exits 3" 3 "$rc"
assert_eq "start: with one reason line" "1" "$(wc -l < "$S/err" | tr -d ' ')"
refute_output_grep "start: and no traceback" "Traceback" "$S/err"
new empty-reason 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(run record --issue 5 --reason ""); rc=$?
assert_exit "record: an empty reason is accepted" 0 "$rc"
assert_eq "record: and reads as no reason" "stopped|no reason given" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget reason)"
new broken-state 5
mkdir -p "$T/.claude/.idd/state"; printf '{"version": 1, "repo"' > "$(state_file)"
run start --path PR --review no > "$S/start.out" 2>&1; rc=$?
assert_exit "start: a run state that cannot be used and was written just now stops it" 3 "$rc"
assert_output_grep "start: and it says so" "cannot be used" "$S/start.out"
new null-reason 5
write_state 1 '[{"issue": 5, "outcome": "stopped", "reason": null}]'
run start --path PR --review no > "$S/start.out" 2>&1; rc=$?
assert_exit "start: an attempt without a usable reason makes the state unusable: start stops (exit 3)" 3 "$rc"
assert_output_grep "start: and it says so" "cannot be used" "$S/start.out"
# spec-example: idd-all-rest / a run for another repository is not replaced without --take-over
new other-repo-case 5
write_state 1 '[]'; python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["repo"]="O/R"; json.dump(s, open(p,"w"))' "$(state_file)"
cp "$(state_file)" "$S/before.json"
run start --path PR --review no > /dev/null 2>&1; assert_exit "another repository (O/R, the same one): start exits 4" 4 "$?"
require "another repository (O/R): the state file is as it was" cmp -s "$S/before.json" "$(state_file)"
run start --path PR --review no --take-over > "$S/start.out" 2>&1; assert_exit "another repository (O/R): start --take-over exits 0" 0 "$?"
assert_output_grep "another repository (O/R): and resumes that run" "resumed" "$S/start.out"
new other-repo-state 5
mkdir -p "$(dir_of 5)"; printf 'x\n' > "$(dir_of 5)/a.txt"
write_state 1 '[{"issue": 5, "outcome": null, "reason": "", "dir": "'"$(dir_of 5)"'", "made": true}]'
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["repo"]="o/other"; json.dump(s, open(p,"w"))' "$(state_file)"
cp "$(state_file)" "$S/before.json"
run start --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "another repository (o/other): start exits 4" 4 "$rc"
assert_output_grep "another repository (o/other): and its reason line names it" "o/other" "$S/err"
require "another repository (o/other): the state file is as it was" cmp -s "$S/before.json" "$(state_file)"
run start --path PR --review no --take-over > "$S/start.out" 2>&1; rc=$?
assert_exit "another repository (o/other): start --take-over begins a new run" 0 "$rc"
assert_output_grep "another repository (o/other): and says whose it was" "o/other" "$S/start.out"
assert_grep "another repository (o/other): and before the list prints the directory of #5" "$(dir_of 5)" "$(awk '/never ended with its report/{f=1; next} /^open issues:/{f=0} f' "$S/start.out")"
refute_grep "another repository (o/other): and does not call a state written an hour ago older than 24 hours" "older than 24 hours" "$(cat "$S/start.out")"
rq next --cwd "$T" --repo o/other --token "$TEST_TOKEN" > /dev/null 2>&1; assert_exit "another repository (o/other): a next of the run that was replaced exits 4" 4 "$?"
for bad in "../x" "o/.." "./r" "o/."; do
  rq list --repo "$bad" > /dev/null 2>&1; assert_exit "usage: --repo $bad exits 2" 2 "$?"
done
rq list --repo "o/.github" > /dev/null 2>&1; assert_exit "usage: a repository name that begins with a dot is fine" 0 "$?"

# ── block: the-directory-of-an-issue ──
echo "── the directory of an issue ──"
python3 "$HERE/treecheck.py" --self-test > "$WORK/treecheck.out" 2>&1; assert_exit "treecheck: the listing of a repository passes its own test" 0 "$?"

# Scenario: an issue is handed out with its directory
# spec-example: idd-all-rest / the directory is a repository of its own
new dir-own 5
remote_ahead
git -C "$T" config user.name "Local Name"
printf '#!/bin/sh\nexit 0\n' > "$T/.git/hooks/pre-commit"; /bin/chmod u+x "$T/.git/hooks/pre-commit"
run start --path PR --review no > /dev/null 2>&1; OUT=$(run next 2> /dev/null); D=$(dir_of 5)
assert_eq "directory: next prints it as dir, and the directory the run was started in as root" "$D|$T" "$(printf '%s' "$OUT" | jget dir)|$(printf '%s' "$OUT" | jget root)"
assert_eq "directory: next prints no token" "<missing>" "$(printf '%s' "$OUT" | jget token)"
assert_true "directory: no file below T or its origin holds the token of the run" '! grep -rqF "$(run_token)" "$T" "$T.origin.git"'
assert_true "directory: it holds a git directory of its own" '[ -d "$D/.git" ] && [ ! -L "$D/.git" ]'
assert_eq "directory: it is on main, at the commit origin has" "main|$(git -C "$T.origin.git" rev-parse main)" "$(git -C "$D" symbolic-ref --short HEAD)|$(git -C "$D" rev-parse HEAD)"
assert_true "directory: which the repository the run was started in does not have checked out" '[ "$(git -C "$T" rev-parse HEAD)" != "$(git -C "$D" rev-parse HEAD)" ]'
assert_eq "directory: it is not a linked worktree of that repository" "1" "$(git -C "$T" worktree list | grep -c .)"
assert_eq "directory: its origin is the origin of that repository" "$(git -C "$T" remote get-url origin)" "$(git -C "$D" remote get-url origin)"
assert_eq "directory: user.name is carried over" "Local Name" "$(git -C "$D" config --local user.name)"
assert_true "directory: the hook is not" '[ ! -e "$D/.git/hooks/pre-commit" ]'
assert_true "directory: it borrows no objects once it is made" '[ ! -e "$D/.git/objects/info/alternates" ]'
assert_eq "directory: git ignores the plugin's own places in it" "4" "$(cd "$D" && git check-ignore .claude/.idd/state/x .claude/worktrees/x .claude/.idd/tree-lock.reclaim .claude/.idd/local.json | grep -c .)"
assert_eq "directory: the helper wrote one file into the clone, the ignored configuration (and nothing into its state folder)" "!! .claude/.idd/local.json|0" "$(git -C "$D" status --porcelain --untracked-files=all --ignored)|$(ls -A "$D/.claude/.idd/state" 2>/dev/null | grep -c .)"
assert_eq "directory: its git directory holds the mark stored with the issue" "$(attempt 5 mark)" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["mark"])' "$D/.git/idd-rest-mark" 2>/dev/null)"
assert_true "directory: the mark is a value of its own" '[ "$(attempt 5 mark | wc -c)" -gt 16 ]'
assert_eq "directory: the URL it was cloned from is stored with the issue" "$(git -C "$T" remote get-url origin)" "$(attempt 5 origin)"
assert_eq "directory: no temporary folder is left once it is made" "0" "$(ls -A "$T/.claude/worktrees" | grep -c '^\.rest-')"
here_in "$D" 5 > /dev/null 2>&1; assert_exit "directory: here exits 0 for it, the issue and the token of the run, run there" 0 "$?"

# spec-example: idd-all-rest / the working tree the run was started in is not needed clean
new not-clean-a 5
run start --path PR --review no > /dev/null 2>&1; assert_exit "not clean (on main, clean): start exits 0" 0 "$?"
assert_eq "not clean (on main, clean): next hands out #5" "5" "$(run next 2> /dev/null | jget next)"
new not-clean-b 5
git -C "$T" checkout -q -b wip; printf 'changed\n' >> "$T/a.txt"; printf 'b\n' > "$T/b.txt"
BEFORE="$(git -C "$T" symbolic-ref --short HEAD)|$(git -C "$T" status --porcelain -- a.txt b.txt)|$(cat "$T/a.txt" "$T/b.txt")"
run start --path PR --review no > /dev/null 2> "$S/err"; assert_exit "not clean (on wip, with changes): start exits 0" 0 "$?"
assert_eq "not clean (on wip, with changes): next hands out #5" "5" "$(run next 2> /dev/null | jget next)"
assert_eq "not clean: the working tree is on the same branch with the same files" "$BEFORE" "$(git -C "$T" symbolic-ref --short HEAD)|$(git -C "$T" status --porcelain -- a.txt b.txt)|$(cat "$T/a.txt" "$T/b.txt")"
assert_eq "not clean: the directory of #5 is on main" "main" "$(git -C "$(dir_of 5)" symbolic-ref --short HEAD)"

# spec-example: idd-all-rest / a directory that was not finished
new dir-unfinished-empty 5 9
begin; D=$(dir_of 5); unmade; rm -rf "$D"
OUT=$(run next 2> /dev/null); rc=$?
assert_exit "unfinished directory (nothing at its place): next exits 0" 0 "$rc"
assert_eq "unfinished directory (nothing at its place): it prints #5 in flight with the same dir" "5|true|$D" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)|$(printf '%s' "$OUT" | jget dir)"
assert_true "unfinished directory (nothing at its place): the directory is a repository of its own" '[ -d "$D/.git" ] && git --git-dir "$D/.git" rev-parse --git-dir > /dev/null 2>&1'
new dir-unfinished-taken 5 9
begin; D=$(dir_of 5); unmade; rm -rf "$D"; mkdir -p "$D"; printf 'half\n' > "$D/partial.txt"   # what a next that was ended during the clone leaves
OUT=$(run next 2> /dev/null); rc=$?
assert_exit "unfinished directory (a folder at its place): next exits 0" 0 "$rc"
assert_eq "unfinished directory (a folder at its place): it hands out #9" "9" "$(printf '%s' "$OUT" | jget next)"
assert_eq "unfinished directory (a folder at its place): #5 is recorded as stopped" "stopped" "$(attempt 5 outcome)"
assert_grep "unfinished directory (a folder at its place): and its reason names the place" "$D" "$(attempt 5 reason)"
assert_eq "unfinished directory (a folder at its place): partial.txt is still there" "half" "$(cat "$D/partial.txt" 2>/dev/null)"
new dir-unfinished-moved 5 9
begin; D=$(dir_of 5); unmade; printf 'keep\n' > "$D/keep.txt"   # the clone the earlier next moved there, before it said so
OUT=$(run next 2> /dev/null); rc=$?
assert_exit "unfinished directory (the clone the earlier next moved there): next exits 0" 0 "$rc"
assert_eq "unfinished directory (the clone the earlier next moved there): it prints #5 in flight with the same dir" "5|true|$D" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)|$(printf '%s' "$OUT" | jget dir)"
assert_eq "unfinished directory (the clone the earlier next moved there): and it is the one that was there" "keep" "$(cat "$D/keep.txt" 2>/dev/null)"
new dir-unfinished-other 5 9
begin; D=$(dir_of 5); unmade; rm -rf "$D"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null   # another clone of the same origin (its URL as recorded), without the mark
python3 "$HERE/treecheck.py" whole "$D" > "$S/other-before.txt"
OUT=$(run next 2> /dev/null)
assert_eq "unfinished directory (another clone without the mark): it hands out #9" "9" "$(printf '%s' "$OUT" | jget next)"
assert_eq "unfinished directory (another clone without the mark): #5 is recorded as stopped" "stopped" "$(attempt 5 outcome)"
assert_grep "unfinished directory (another clone without the mark): and its reason names the place" "$D" "$(attempt 5 reason)"
python3 "$HERE/treecheck.py" whole "$D" > "$S/other-after.txt"
require "unfinished directory (another clone without the mark): that clone is as it was" cmp -s "$S/other-before.txt" "$S/other-after.txt"

# ── block: the-submodules-of-a-directory ──
# spec-example: idd-all-rest / the directory of an issue holds its submodules
new submodules 5 9
git_fixture_init "$S/sub.git" --bare -b main; git_fixture_init "$S/subw" -b main; printf 's\n' > "$S/subw/s.txt"
git -C "$S/subw" add s.txt; git -C "$S/subw" commit -q -m s; git -C "$S/subw" push -q "$S/sub.git" main
git clone -q "$T.origin.git" "$S/other" 2> /dev/null
git -C "$S/other" -c protocol.file.allow=always submodule add -q "$S/sub.git" lib/sub > /dev/null 2>&1
git -C "$S/other" commit -q -m "a submodule"; git -C "$S/other" push -q origin main 2> /dev/null
git config --file "$S/allow" protocol.file.allow always
run start --path PR --review no > /dev/null 2>&1
mv "$S/sub.git" "$S/sub.gone"
GIT_CONFIG_GLOBAL="$S/allow" run next > "$S/out" 2> "$S/err"; rc=$?
assert_eq "a submodule that cannot be fetched: next exits 3 and hands out nothing" "3|" "$rc|$(cat "$S/out")"
assert_output_grep "a submodule that cannot be fetched: its reason says so" "could not check out the submodules in the directory of #5" "$S/err"
assert_true "a submodule that cannot be fetched: nothing is at the place of the directory" '[ ! -e "$(dir_of 5)" ]'
mv "$S/sub.gone" "$S/sub.git"
GIT_CONFIG_GLOBAL="$S/allow" run next > "$S/out" 2> "$S/err"; rc=$?
assert_eq "a repository with a submodule: next hands out #5" "0|5" "$rc|$(jget next < "$S/out")"
assert_eq "a repository with a submodule: the directory holds its content, and is clean" "s|" \
  "$(cat "$(dir_of 5)/lib/sub/s.txt" 2> /dev/null)|$(git -C "$(dir_of 5)" status --porcelain)"

# ── block: the-ci-configuration ──
echo "── the CI configuration of a run (#856) ──"
# spec-example: idd-all-rest / a run without a configured CI gate does not begin
new ci-none 5; rm "$T/.claude/.idd/local.json"; gate_start "no local.json" 3 "not configured"
new ci-empty 5; ci_config "$T" '{"github_repo":"o/r"}'; gate_start "a file without ci" 3 "not configured"
new ci-tracked 5; git -C "$T" add -f .claude/.idd/local.json; git -C "$T" commit -q -m cfg; gate_start "tracked by git" 3 "is tracked by git"
new ci-open 5; /bin/chmod g+w "$T/.claude/.idd/local.json"; gate_start "writable by the group" 3 "writable by group or others"
new ci-remote 5; gate_start "ci.mode remote" 0
new ci-command 5; ci_config "$T" '{"ci":{"command":"touch '"$S"'/ran-by-start"},"pr_policy":"always"}'; gate_start "ci.command" 0
assert_true "CI configuration: start does not run the command" '[ ! -e "$S/ran-by-start" ]'

# spec-example: idd-all-rest / the directory of an issue has the configuration of the run
run next > "$S/out" 2> "$S/err"; rc=$?; D=$(dir_of 5)
assert_eq "CI configuration: next hands out #5" "0|5" "$rc|$(jget next < "$S/out")"
require "CI configuration: the directory holds the same file, whole" cmp -s "$T/.claude/.idd/local.json" "$D/.claude/.idd/local.json"
assert_eq "CI configuration: and git status is empty there" "" "$(git -C "$D" status --porcelain --untracked-files=all)"
bash "$PLUGIN/scripts/idd-ci-gate.sh" status --cwd "$D" > "$S/gate.out" 2>&1; assert_exit "CI configuration: the gate, asked in the directory, is configured" 0 "$?"
new ci-linked 5; W="$S/linked"; git -C "$T" worktree add -q "$W" -b side 2> /dev/null; main_tree="$T"; T="$W"
run start --path PR --review no > "$S/out" 2> "$S/err"; assert_exit "CI configuration (started in a linked worktree): start exits 0" 0 "$?"
run next > /dev/null 2> "$S/err"
require "CI configuration (started in a linked worktree): the directory has the main working tree's file" cmp -s "$main_tree/.claude/.idd/local.json" "$W/.claude/worktrees/rest-5/.claude/.idd/local.json"
new ci-gone 5; run start --path PR --review no > /dev/null 2>&1; mv "$T/.claude/.idd/local.json" "$S/kept.json"
run next > "$S/out" 2> "$S/err"; rc=$?
assert_eq "CI configuration (removed after start): next exits 3 and hands out nothing" "3|" "$rc|$(cat "$S/out")"
assert_true "CI configuration (removed after start): and made no directory" '[ ! -e "$(dir_of 5)" ]'
mv "$S/kept.json" "$T/.claude/.idd/local.json"
assert_eq "CI configuration (put back): next hands out #5" "5" "$(run next 2> /dev/null | jget next)"

# spec-example: idd-all-rest / a configuration that could be committed is not taken along
new ci-unignored 5; printf '!/.claude/\n!/.claude/.idd/\n!/.claude/.idd/local.json\n' > "$T/.gitignore"
git -C "$T" add .gitignore; git -C "$T" commit -q -m "un-ignore"; git -C "$T" push -q origin main 2> /dev/null
run start --path PR --review no > /dev/null 2>&1; run next > "$S/out" 2> "$S/err"; rc=$?
assert_eq "CI configuration (the repository un-ignores the file): next exits 3 and hands out nothing" "3|" "$rc|$(cat "$S/out")"
assert_output_grep "CI configuration (the repository un-ignores the file): and says why" "git would not ignore .claude/.idd/local.json" "$S/err"
assert_eq "CI configuration (the repository un-ignores the file): no copy is left in the clone" "0" "$(ls "$T"/.claude/worktrees/.rest-5-*/.claude/.idd/local.json 2> /dev/null | grep -c .)"
assert_true "CI configuration (the repository un-ignores the file): and nothing is at the place of the directory" '[ ! -e "$(dir_of 5)" ]'
# spec-example: idd-all-rest / the gate is asked in the clone about the file that was copied
new ci-changed 5; run start --path PR --review no > /dev/null 2>&1
IDD_REST_SLEEP_BEFORE_CLONE=8 run next > "$S/out" 2> "$S/err" & NEXT=$!
wait_tmp 5; ci_config "$T" '{"github_repo":"o/r"}'; wait "$NEXT"; rc=$?
assert_eq "CI configuration (ci taken out while the clone was made): next exits 3 and hands out nothing" "3|" "$rc|$(cat "$S/out")"
assert_output_grep "CI configuration (ci taken out while the clone was made): and says the gate is not configured" "not configured" "$S/err"
ci_config "$T" '{"ci":{"mode":"remote"}}'
assert_eq "CI configuration (set again, now remote): next hands out #5" "5" "$(run next 2> /dev/null | jget next)"

# ── block: a-branch-with-several-issues ──
echo "── a local branch that holds the work of several issues (#857) ──"
# spec-example: idd-all-rest / a branch that holds the work of several issues
new shared-branch 5 6 7 8 9 10 11 14
git -C "$T" checkout -q -b idd/4-5-many
for m in "feat: one (#5)" "$(printf 'feat: two\n\nRefs #6')" "feat: three (#7) (#12)" "feat: four (#8, #13)" "mentions #9 only" "Refs other/repo#10" "$(printf 'feat: a subject\nof two lines (#14)')"; do git -C "$T" commit -q --allow-empty -m "$m"; done
git -C "$T" checkout -q main; git -C "$T" commit -q --allow-empty -m "feat: on main (#11)"; git -C "$T" push -q origin main 2> /dev/null
git -C "$T" branch idd/99-old main   # its commits are on the default branch
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "shared branch: the run order leaves out what the branch has" "to run (3): #9 #10 #11" "$S/start.out"
assert_grep "shared branch: the line of existing work names the issues and the branch" "#7 has commits on idd/4-5-many" "$(grep -F 'recorded as existing work when their turn comes (5): #5 #6 #7 #8 #14' "$S/start.out")"
assert_eq "shared branch: next hands out the first issue nobody worked on" "9" "$(run next 2> /dev/null | jget next)"
for n in 5 6 7 8; do
  assert_eq "shared branch: #$n is recorded as stopped" "stopped" "$(attempt "$n" outcome)"
  assert_grep "shared branch: the reason for #$n names the branch" "existing work: local branch idd/4-5-many has a commit of it (" "$(attempt "$n" reason)"
done

# ── block: commits-on-the-local-default-branch ──
echo "── commits on the local default branch that origin does not have (#976) ──"
# spectra-scenario: idd-all-rest / work that was committed on the default branch and not pushed / what a commit on the local default branch holds back
new default-ahead 5 6 7 8 9 11
for m in "feat: one (#5)" "$(printf 'feat: two\n\nRefs #6')" "feat: three (#8, #13)" "feat: another (#70)" "$(printf 'mentions #7 only\n\nCloses #7')" "Refs other/repo#7"; do git -C "$T" commit -q --allow-empty -m "$m"; done
L=$(git -C "$T" rev-parse --short main~5)
remote_ahead; git -C "$S/other" commit -q --allow-empty -m "feat: there (#11)"; git -C "$S/other" push -q origin main 2> /dev/null
git -C "$T" fetch -q origin; git -C "$T" checkout -q -b wip; git -C "$T" commit -q --allow-empty -m "on wip (#9)"
assert_eq "default branch: the two have grown apart" "2 6" "$(git -C "$T" rev-list --left-right --count origin/main...main | tr '\t' ' ')"
git -C "$T" for-each-ref > "$S/refs-before"; git -C "$T" symbolic-ref HEAD >> "$S/refs-before"
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "default branch: the run order leaves out what it has" "to run (3): #7 #9 #11" "$S/start.out"
assert_grep "default branch: the line of existing work names the issues and the branch" "; #5 has commits on main; #6 has commits on main; #8 has commits on main" "$(grep -F 'recorded as existing work when their turn comes (3): #5 #6 #8' "$S/start.out")"
refute_grep "default branch: nothing is said about a comparison that could not be made" "has no origin/main" "$(cat "$S/start.out")"
assert_eq "default branch: next hands out the first issue it has no commit of" "7" "$(run next 2> /dev/null | jget next)"
assert_eq "default branch: the reason names the branch and the commit" "stopped|existing work: local branch main has a commit of it ($L) that origin/main does not have — push it; or, when origin has it by now, run git fetch origin +refs/heads/main:refs/remotes/origin/main there and rebase (origin/main is as of the last fetch)" "$(attempt 5 outcome)|$(attempt 5 reason)"
assert_grep "default branch: a line that starts with Refs counts as well" "existing work: local branch main has a commit of it (" "$(attempt 6 reason)"
assert_true "default branch: no directory was made for #5" '[ ! -e "$(dir_of 5)" ]'
run record --issue 7 --reason x > /dev/null 2>&1
assert_eq "default branch: #8 is recorded too, and neither the branch that is checked out nor a commit only origin has holds an issue back" "9|existing work: local branch main has a commit of it (" "$(run next 2> /dev/null | jget next)|$(attempt 8 reason | sed 's/(.*/(/')"
run record --issue 9 --reason x > /dev/null 2>&1; assert_eq "default branch: … #11 is handed out" "11" "$(run next 2> /dev/null | jget next)"
{ git -C "$T" for-each-ref; git -C "$T" symbolic-ref HEAD; } > "$S/refs-after"
require "default branch: every ref and the branch that is checked out are as before" cmp -s "$S/refs-before" "$S/refs-after"
new default-pushed 5 9
git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" push -q origin main 2> /dev/null
assert_eq "default branch (pushed since): #5 is handed out, as with any commit on origin's" "5" "$(begin; attempt 5 issue)"
new default-behind 5 9
remote_ahead; git -C "$S/other" commit -q --allow-empty -m "feat: there (#5)"; git -C "$S/other" push -q origin main 2> /dev/null; git -C "$T" fetch -q origin
assert_eq "default branch (behind only): #5 is handed out" "5" "$(begin; attempt 5 issue)"
new default-trunk 5 6 9
printf 'trunk' > "$G/default-branch"; git -C "$T" branch -m main trunk; git -C "$T" push -q -u origin trunk 2> /dev/null; git -C "$T" config --unset-all branch.trunk.remote
git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" checkout -q -b main; git -C "$T" commit -q --allow-empty -m "feat: two (#6)"
run start --path PR --review no > /dev/null 2>&1
assert_eq "default branch (another name, no upstream set, not checked out): it is the one GitHub names that is read" "6" "$(run next 2> /dev/null | jget next)"
assert_grep "default branch (another name): the reason names it" "local branch trunk has a commit of it (" "$(attempt 5 reason)"
new default-linked 5 9
git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" worktree add -q -b other "$S/second" origin/main 2> /dev/null; ci_config "$S/second" '{"ci":{"mode":"remote"}}'; T="$S/second"
run start --path PR --review no > /dev/null 2>&1
assert_eq "default branch (the run is started in a linked worktree): #5 is held back" "9|existing work: local branch main has a commit of it (" "$(run next 2> /dev/null | jget next)|$(attempt 5 reason | sed 's/(.*/(/')"
new default-shallow 5 9
depth_one_tree; git -C "$T" commit -q --allow-empty -m "feat: one (#5)"
run start --path PR --review no > /dev/null 2>&1
assert_eq "default branch (a shallow clone): #5 is held back and #9 is not" "true|9|existing work: local branch main has a commit of it (" "$(git -C "$T" rev-parse --is-shallow-repository)|$(run next 2> /dev/null | jget next)|$(attempt 5 reason | sed 's/(.*/(/')"

# spectra-scenario: idd-all-rest / a commit of the issue is on the local default branch and on an idd/ branch / which branch the reason names
new default-and-branch 5 6 7 9
git -C "$T" checkout -q -b idd/7-y; git -C "$T" commit -q --allow-empty -m "feat: mine (#7)"
git -C "$T" checkout -q -b idd/8-x main; git -C "$T" commit -q --allow-empty -m "feat: a part (#6)"; L=$(git -C "$T" rev-parse --short idd/8-x); git -C "$T" checkout -q main
for m in "feat: one (#5)" "feat: another part (#6)" "feat: also (#7)"; do git -C "$T" commit -q --allow-empty -m "$m"; done
git -C "$T" branch idd/10-z main   # cut from the local main: every commit it has, main has too
run start --path PR --review no > "$S/start.out" 2>&1
assert_grep "default branch (and a branch cut from it): start names the one that holds the work" "#5 has commits on main; #6 has commits on idd/8-x" "$(cat "$S/start.out")"
assert_eq "default branch (and a branch cut from it): next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
assert_eq "default branch (and a branch cut from it): the reason of #5 names main, not the branch that was cut from it" "existing work: local branch main has a commit of it ($(git -C "$T" rev-parse --short main~2)) that origin/main does not have" "$(attempt 5 reason | sed 's/ — .*//')"
assert_eq "default branch (and a commit of #6 only idd/8-x has): that branch is the reason" "existing work: local branch idd/8-x has a commit of it ($L) that main does not have" "$(attempt 6 reason)"
assert_eq "default branch (and a branch of #7 itself): that branch is the reason" "existing work: local branch idd/7-y" "$(attempt 7 reason)"

# spectra-scenario: idd-all-rest / the commit has reached the default branch of origin / a change that origin has by another commit
new default-cherry 5 6 8 9
commit_in "$T" five.txt "feat: five (#5)"; git -C "$T" commit -q --allow-empty -m "feat: six (#6)"; commit_in "$T" a8.txt "feat: eight, a (#8)"; commit_in "$T" b8.txt "feat: eight, b (#8)"
git -C "$T" branch idd/10-z main
remote_ahead; git -C "$S/other" fetch -q "$T" main 2> /dev/null; git -C "$S/other" tag l FETCH_HEAD
git -C "$S/other" cherry-pick l~3 > /dev/null; git -C "$S/other" commit -q --amend -m "five, taken over"
git -C "$S/other" cherry-pick -n l~1 l; git -C "$S/other" commit -q -m "eight, squashed"; git -C "$S/other" commit -q --allow-empty -m "nothing in it"
git -C "$S/other" push -q origin main 2> /dev/null; git -C "$T" fetch -q origin
run start --path PR --review no > /dev/null 2>&1
assert_eq "default branch (origin has the same change by another commit): #5 is handed out" "5" "$(run next 2> /dev/null | jget next)"
run record --issue 5 --reason x > /dev/null 2>&1
assert_eq "default branch (origin has another commit that changes nothing): a commit of #6 that changes nothing holds it back" "9|existing work: local branch main has a commit of it (" "$(run next 2> /dev/null | jget next)|$(attempt 6 reason | sed 's/(.*/(/')"
assert_grep "default branch (origin has the commits of #8 as one): it is held back, and the reason says how to go on" "when origin has it by now, run git fetch origin +refs/heads/main:refs/remotes/origin/main there and rebase" "$(attempt 8 reason)"

# spectra-scenario: idd-all-rest / nothing to compare the local default branch with / a repository without origin's default branch
new default-no-origin-ref 5 9
git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" push -q origin main 2> /dev/null; L=$(git -C "$T" rev-parse --short main)
git -C "$T" update-ref -d refs/remotes/origin/main; git -C "$T" config remote.origin.fetch +refs/heads/other:refs/remotes/origin/other   # as in a clone of one branch
run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "default branch (nothing to compare with): start exits 0" 0 "$?"
assert_output_grep "default branch (nothing to compare with): start says so" "this repository has no origin/main: whether the commits of the local branch main were pushed cannot be told, and an issue one of them names is recorded as existing work — run git fetch origin +refs/heads/main:refs/remotes/origin/main there" "$S/start.out"
assert_eq "default branch (nothing to compare with): #5 is not handed out, #9 is" "9" "$(run next 2> /dev/null | jget next)"
assert_eq "default branch (nothing to compare with): the reason says that it could not be told" "existing work: could not be determined (local branch main has a commit of it ($L), and this repository has no origin/main to tell whether it was pushed) — run git fetch origin +refs/heads/main:refs/remotes/origin/main there, or look at that commit" "$(attempt 5 reason)"
new default-no-origin-ref-quoted 5 9; Q="a'b\$(x)"
printf '%s' "$Q" > "$G/default-branch"; git -C "$T" branch -m main "$Q"; git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" push -q origin "$Q" 2> /dev/null
git -C "$T" update-ref -d "refs/remotes/origin/$Q"; git -C "$T" config remote.origin.fetch +refs/heads/main:refs/remotes/origin/main
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
(cd "$T" && eval "$(attempt 5 reason | sed 's/.* — run //; s/ there, or look at that commit$//')") > /dev/null 2>&1
assert_eq "default branch (a name with a quote): the command the reason names gets origin's branch as it stands" "$(git -C "$T" rev-parse "refs/heads/$Q")" "$(git -C "$T" rev-parse --verify -q "refs/remotes/origin/$Q")"

new default-unreadable 5 9
run start --path PR --review no > /dev/null 2>&1; git -C "$T" checkout -q --detach; printf '%040d\n' 1 > "$T/.git/refs/heads/main"   # a branch whose commit is not there
run next > "$S/out" 2> "$S/err"; rc=$?
assert_eq "default branch (it cannot be read): next exits 3, hands out nothing and records nothing" "3||" "$rc|$(cat "$S/out")|$(recorded)"
assert_output_grep "default branch (it cannot be read): and says what it could not read" "could not read the commits of refs/heads/main" "$S/err"
# spectra-scenario: idd-all-rest / a local branch that git ignores as broken / an empty file in place of a branch
while IFS='|' read -r ref want; do
  new "default-broken-${ref##*/}" 5 9; git -C "$T" commit -q --allow-empty -m "feat: one (#5)"; git -C "$T" push -q origin main 2> /dev/null
  run start --path PR --review no > /dev/null 2>&1; git -C "$T" checkout -q --detach; mkdir -p "$T/.git/refs/heads/idd"; : > "$T/.git/refs/heads/$ref"
  run next > "$S/out" 2> "$S/err"; rc=$?
  assert_eq "a broken local branch ($ref): next exits with the code and hands out what it should" "$want" "$rc|$([ ! -s "$S/out" ] && echo nothing || jget next < "$S/out")"
  [ "$want" = "0|5" ] || assert_output_grep "a broken local branch ($ref): it says which one" "ignoring broken ref refs/heads/$ref" "$S/err"
done <<'ROWS'
main|3|nothing
idd/5-x|3|nothing
main2|0|5
ROWS

# spectra-scenario: idd-all-rest / a commit that is made while next runs / the last look before the hand-out
new default-meanwhile 5 9; while_checked 'commit -q --allow-empty -m "feat: one (#5)"'
assert_eq "default branch (a commit made while the check ran): #5 is not handed out" "9|existing work: local branch main has a commit of it (" "$(copy_next | jget next)|$(attempt 5 reason | sed 's/(.*/(/')"
assert_true "default branch (a commit made while the check ran): no directory was made for it" '[ ! -e "$(dir_of 5)" ]'
new branch-meanwhile 5 9; while_checked 'branch idd/5-x'
assert_eq "default branch (a branch of #5 without a commit made while the check ran): #5 is not handed out" "9|existing work: local branch idd/5-x" "$(copy_next | jget next)|$(attempt 5 reason)"

# spectra-scenario: idd-all-rest / the commits a direct-commit run makes itself / an issue that stopped before its push
new default-direct 5 9
run start --path direct-commit --requested-path direct-commit --review no > /dev/null 2>&1; run next > /dev/null 2>&1; D=$(dir_of 5)
git -C "$D" commit -q --allow-empty -m "$(printf 'work (#5)\n\nRefs #9')"
assert_eq "default branch (direct-commit): the issue in flight is handed out again, with its commits" "5|true|1" "$(run next 2> /dev/null | python3 -c 'import json,sys; o=json.load(sys.stdin); print("%s|%s|%s" % (o["next"], str(o["in_flight"]).lower(), o["ahead"]))')"
run record --issue 5 --reason x > /dev/null 2>&1
assert_eq "default branch (direct-commit): what the run committed in the directory of #5 holds no other issue back" "9" "$(run next 2> /dev/null | jget next)"

# ── block: a-place-taken-during-the-clone (serial) ──
# next waits 4 s before its clone, and the test must put a folder at the place within them
# spec-example: idd-all-rest / a clone that fails touches only its temporary folder
new clone-fails 5 9
run start --path PR --review no > /dev/null 2>&1
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["default"]="nosuch"; json.dump(s, open(p,"w"))' "$(state_file)"   # a branch origin does not have: the clone fails
D=$(dir_of 5)
IDD_REST_SLEEP_BEFORE_CLONE=4 run next > "$S/next.out" 2> "$S/next.err" & P=$!
wait_tmp 5; mkdir -p "$D"; printf 'mine\n' > "$D/mine.txt"
wait "$P"; rc=$?
assert_exit "a clone that fails: next exits 3" 3 "$rc"
assert_eq "a clone that fails: mine.txt at the place is there with its content" "mine" "$(cat "$D/mine.txt" 2>/dev/null)"
assert_eq "a clone that fails: the place holds nothing else" "mine.txt" "$(ls -A "$D" | tr '\n' ' ' | sed 's/ $//')"
new clone-place-taken 5 9
run start --path PR --review no > /dev/null 2>&1
D=$(dir_of 5)
IDD_REST_SLEEP_BEFORE_CLONE=4 run next > "$S/next.out" 2> "$S/next.err" & P=$!
wait_tmp 5; mkdir -p "$D"; printf 'mine\n' > "$D/mine.txt"
wait "$P"; rc=$?
assert_exit "a place taken during the clone: next exits 0" 0 "$rc"
assert_eq "a place taken during the clone: it hands out #9" "9" "$(jget next < "$S/next.out")"
assert_eq "a place taken during the clone: #5 is recorded as stopped" "stopped" "$(attempt 5 outcome)"
assert_grep "a place taken during the clone: and its reason names the place" "$D" "$(attempt 5 reason)"
assert_eq "a place taken during the clone: mine.txt is there with its content" "mine|mine.txt" "$(cat "$D/mine.txt" 2>/dev/null)|$(ls -A "$D" | tr '\n' ' ' | sed 's/ $//')"
TMP5=$(python3 -c 'import json,sys; a=[x for x in json.load(open(sys.argv[1]))["attempts"] if x["issue"]==5][0]; print((a.get("tmps") or [""])[0])' "$(state_file)")
assert_true "a place taken during the clone: the temporary folder of #5 is recorded and holds the clone" '[ -n "$TMP5" ] && [ -d "$TMP5/.git" ] && git --git-dir "$TMP5/.git" rev-parse --git-dir > /dev/null 2>&1'
assert_true "a place taken during the clone: its name is not the name of a directory" 'case "$(basename "$TMP5")" in .rest-5-*) true ;; *) false ;; esac'
new clone-place-empty 5 9
run start --path PR --review no > /dev/null 2>&1
D=$(dir_of 5)
IDD_REST_SLEEP_BEFORE_CLONE=4 run next > "$S/next.out" 2> "$S/next.err" & P=$!
wait_tmp 5; mkdir -p "$D"   # an empty folder: a rename onto it would replace it
wait "$P"; rc=$?
assert_exit "an empty folder put at the place during the clone: next exits 0" 0 "$rc"
assert_eq "an empty folder put at the place during the clone: it hands out #9 and records #5 as stopped" "9|stopped" "$(jget next < "$S/next.out")|$(attempt 5 outcome)"
assert_true "an empty folder put at the place during the clone: the folder is there and empty" '[ -d "$D" ] && [ -z "$(ls -A "$D")" ]'
TMP5=$(python3 -c 'import json,sys; a=[x for x in json.load(open(sys.argv[1]))["attempts"] if x["issue"]==5][0]; print((a.get("tmps") or [""])[0])' "$(state_file)")
assert_true "an empty folder put at the place during the clone: the temporary folder of #5 holds the clone" '[ -n "$TMP5" ] && [ -d "$TMP5/.git" ]'

# spec-example: idd-all-rest / the folder of the directories is replaced before a clone starts
new clone-swap 5 9
run start --path PR --review no > /dev/null 2>&1
D=$(dir_of 5); mkdir -p "$S/X"
IDD_REST_SLEEP_BEFORE_CLONE=4 run next > "$S/next.out" 2> "$S/next.err" & P=$!
wait_tmp 5; mv "$T/.claude/worktrees" "$T/.claude/moved"; ln -s "$S/X" "$T/.claude/worktrees"
wait "$P"; rc=$?
assert_exit "a folder replaced during the clone: next exits 3" 3 "$rc"
assert_eq "a folder replaced during the clone: #5 is recorded as stopped" "stopped" "$(attempt 5 outcome)"
assert_grep "a folder replaced during the clone: and its reason says the folder was moved or replaced" "was moved or replaced" "$(attempt 5 reason)"
assert_eq "a folder replaced during the clone: the folder the link points at is empty" "" "$(ls -A "$S/X")"
assert_true "a folder replaced before the clone starts: the temporary folder of #5 is in the moved folder, holding the clone" \
  'ls -d "$T/.claude/moved"/.rest-5-*/.git > /dev/null 2>&1'
TMPN=$(basename "$(ls -d "$T/.claude/moved"/.rest-5-* 2> /dev/null | head -1)")
assert_grep "a folder replaced during the clone: its reason names the temporary folder of #5" "$TMPN" "$(attempt 5 reason)"
rm -f "$T/.claude/worktrees"
run report > "$S/report.out" 2>&1
assert_grep "a folder replaced during the clone: the report names that temporary folder under #5" "#5 — the folder of the directories (.claude/worktrees/) or the temporary folder of the clone was moved or replaced while the clone of #5 was made: the clone is in its temporary folder $TMPN" "$(cat "$S/report.out")"

# ── block: the-directory-of-an-issue-2 ──
# spec-example: idd-all-rest / a directory is not removed because of its name
new dir-name 5 9
mkdir -p "$T/.claude/worktrees/rest-5"; printf 'mine\n' > "$T/.claude/worktrees/rest-5/mine.txt"
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "a directory at the place: start lists #5 apart" "candidates with a local branch or a directory an earlier run kept, recorded as existing work when their turn comes (1): #5" "$S/start.out"
assert_eq "a directory at the place: next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
assert_grep_re "a directory at the place: #5 is recorded as existing work" '^stopped\|existing work: directory ' "$(attempt 5 outcome)|$(attempt 5 reason)"
assert_grep "a directory at the place: the reason names it and says rest mode removes no directory" "$T/.claude/worktrees/rest-5 — rest mode removes no directory: look at it and delete it" "$(attempt 5 reason)"
assert_eq "a directory at the place: the file in it is still there" "mine" "$(cat "$T/.claude/worktrees/rest-5/mine.txt" 2>/dev/null)"

# spec-example: idd-all-rest / here names the directory an issue runs in
new here 5 9
begin; D=$(dir_of 5); K=$(run_token)
here "$D" 5 > /dev/null; assert_exit "here: the directory of #5, issue 5, its token: exit 0" 0 "$?"
here "$T" 5 > /dev/null; assert_exit "here: the directory the run was started in, issue 5: exit 1" 1 "$?"
assert_output_grep "here: and the reason says T is not the directory of #5" "is not the directory of #5" "$S/err"
here "$D" 9 > /dev/null; assert_exit "here: the directory of #5, issue 9: exit 1" 1 "$?"
assert_output_grep "here: and the reason says it is not the directory of #9" "is not the directory of #9" "$S/err"
here "$D" 5 "$D" "$NO_TOKEN_YET" > /dev/null; assert_exit "here: another token: exit 4" 4 "$?"
assert_output_grep "here: and the reason says the token is not the one of this rest run" "the token is not the one of this rest run" "$S/err"
mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null   # another clone of the same origin (its URL as recorded) at the place
here "$D" 5 > /dev/null; assert_exit "here: another clone of the same origin at its place: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not bound to #5" "is not bound to #5" "$S/err"
rm -rf "$D"; mv "$S/orig" "$D"
URL=$(git -C "$D" remote get-url origin); git -C "$D" remote set-url origin "$S/elsewhere.git"
here "$D" 5 > /dev/null; assert_exit "here: its origin set to another URL: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not bound to #5" "is not bound to #5" "$S/err"
git -C "$D" remote set-url origin "$URL"
here "$D" 5 > /dev/null; assert_exit "here: back as it was: exit 0" 0 "$?"
git -C "$D" config remote.origin.pushurl "$S/elsewhere.git"
here "$D" 5 > /dev/null; assert_exit "here: its origin given a push URL: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not bound to #5 (push URL)" "is not bound to #5" "$S/err"
git -C "$D" config --unset remote.origin.pushurl
git -C "$D" config core.worktree "$T"
here "$D" 5 > /dev/null; assert_exit "here: its configuration names T as its working tree (core.worktree): exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not bound to #5 (core.worktree)" "is not bound to #5" "$S/err"
git --git-dir "$D/.git" config --unset core.worktree
here "$D" 5 > /dev/null; assert_exit "here: back as it was again: exit 0" 0 "$?"
printf '%s\n' "$T/.git" > "$D/.git/commondir"
here "$D" 5 > /dev/null; assert_exit "here: a commondir file in its git directory that names T's: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not bound to #5 (commondir)" "is not bound to #5" "$S/err"
rm "$D/.git/commondir"
git_fixture_init "$S/nowhere"
here "$S/nowhere" 5 > /dev/null; assert_exit "here: a directory that is not below a working tree with a run: exit 1" 1 "$?"
assert_output_grep "here: and the reason says no rest run has #5 in flight there" "no rest run has #5 in flight" "$S/err"
here "$D" 5 "$T" > /dev/null; assert_exit "here: the directory of #5 with the process in T: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the current directory is not the directory of #5" "current directory" "$S/err"
mv "$D" "$S/moved"; ln -s "$S/moved" "$D"
here "$S/moved" 5 > /dev/null; assert_exit "here: a moved clone, given where it is now: exit 1" 1 "$?"
assert_output_grep "here: and the reason says no rest run has #5 in flight there" "no rest run has #5 in flight" "$S/err"
here "$D" 5 > /dev/null; assert_exit "here: a moved clone, given as the place of the link: exit 1" 1 "$?"
assert_output_grep "here: and the reason says a symbolic link is on the way" "symbolic link" "$S/err"
rm "$D"
here "$D" 5 "$T" > /dev/null; assert_exit "here: the directory of #5 after it was removed: exit 1" 1 "$?"
assert_output_grep "here: and the reason says the directory is not there" "the directory of #5 is not there" "$S/err"
mv "$S/moved" "$D"

# spec-example: idd-all-rest / where names a directory that is gone
new where-gone 5 9
begin; D=$(dir_of 5)
assert_eq "where: the directory of #5 is printed while it is there" "$D" "$(run where 2> /dev/null)"
mv "$D" "$S/away"
run where > "$S/out" 2> "$S/err"; assert_exit "where: after the directory of #5 was moved away: exit 1" 1 "$?"
assert_output_grep "where: and its reason line says the directory of #5 is not there" "the directory of #5 is not there" "$S/err"
assert_eq "where: and it prints no directory" "" "$(cat "$S/out")"
mv "$S/away" "$D"; git -C "$D" remote set-url origin "$S/elsewhere.git"
run where > /dev/null 2> "$S/err"; assert_exit "where: a directory that is not bound to #5 any more: exit 1" 1 "$?"
assert_output_grep "where: and its reason line says it is not bound to #5" "is not bound to #5" "$S/err"

# spec-example: idd-all-rest / the token belongs to the run
new token 5 9
begin; K=$(run_token); D=$(dir_of 5)
run start --path PR --review no --take-over > "$S/start.out" 2>&1; L=$(run_token)
assert_true "token: start --take-over prints a new token" '[ -n "$L" ] && [ "$L" != "$K" ]'
assert_output_grep "token: and says the run is taken over" "taken over" "$S/start.out"
for sub in here where record; do
  case "$sub" in
    here) here_in "$D" 5 "$K" > /dev/null 2> "$S/err" ;;
    where) run where --token "$K" > /dev/null 2> "$S/err" ;;
    record) run record --issue 5 --reason x --token "$K" > /dev/null 2> "$S/err" ;;
  esac
  rc=$?
  assert_exit "token: $sub with the earlier token exits 4" 4 "$rc"
  assert_output_grep "token: and says the token is not the one of this rest run" "the token is not the one of this rest run" "$S/err"
  assert_output_grep "token: and that the invocation is to end" "end this invocation" "$S/err"
done
assert_eq "token: the outcome of #5 is not recorded" "null" "$(attempt 5 outcome)"
OUT=$(run next 2> /dev/null)
assert_eq "token: next with the new token prints #5 in flight, and no token" "5|true|<missing>" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)|$(printf '%s' "$OUT" | jget token)"
here_in "$D" 5 "$L" > /dev/null 2>&1; assert_exit "token: here with the new token exits 0" 0 "$?"
assert_eq "token: where with the new token prints the directory of #5" "$D" "$(run where 2> /dev/null)"

# spec-example: idd-all-rest / an unfinished run is taken over only with --take-over
new take-over 5 9
begin; K=$(run_token); cp "$(state_file)" "$S/before.json"
run start --path PR --review no > "$S/out" 2> "$S/err"; rc=$?
assert_exit "take over: start without --take-over on an unfinished run exits 4" 4 "$rc"
assert_output_grep "take over: and says an unfinished rest run is in this working tree" "an unfinished rest run is in this working tree" "$S/err"
assert_output_grep "take over: and names start --take-over" "start --take-over" "$S/err"
require "take over: the run state is as it was" cmp -s "$S/before.json" "$(state_file)"
assert_eq "take over: and the token is still the one it was" "$K" "$(run_token)"
run start --path PR --review no --take-over > /dev/null 2>&1; rc=$?; L=$(run_token)
assert_exit "take over: start --take-over exits 0" 0 "$rc"
assert_true "take over: and prints a token that is not the earlier one" '[ "$L" != "$K" ]'
run next --token "$K" > /dev/null 2>&1; assert_exit "take over: next with the earlier token exits 4" 4 "$?"
assert_eq "take over: next with the new token prints #5 in flight" "5|true" "$(run next | jget next)|$(run next | jget in_flight)"
assert_true "take over: no file below T holds either token" '! grep -rqF -e "$K" -e "$L" "$T"'

# spec-example: idd-all-rest / start runs only at the top of a repository
new top-only 5
mkdir -p "$T/sub"
rq start --cwd "$T/sub" --repo "$REPO" --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "top only (a folder below the top): start exits 3" 3 "$rc"
assert_output_grep "top only (a folder below the top): its reason line names the top" "$T," "$S/err"
assert_true "top only (a folder below the top): no .claude folder below it and no run state at the top" '[ ! -e "$T/sub/.claude" ] && [ ! -e "$(state_file)" ]'
rq next --cwd "$T/sub" --repo "$REPO" --token "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "top only (a folder below the top): next exits 3" 3 "$?"
run start --path PR --review no > /dev/null 2>&1; assert_exit "top only (the top): start exits 0" 0 "$?"
assert_true "top only (the top): a run state below it" '[ -f "$(state_file)" ]'
NL="$WORK/line"$'\n'"feed"; mkdir -p "$NL"; git_tree "$NL/tree"
rq start --cwd "$NL/tree" --repo "$REPO" --path PR --review no > /dev/null 2>&1; assert_exit "top only (a path with a line feed): start exits 3" 3 "$?"
assert_true "top only (a path with a line feed): no run state below it" '[ ! -e "$NL/tree/.claude/.idd/state/idd-all-rest.json" ]'
rq next --cwd "$NL/tree" --repo "$REPO" --token "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "top only (a path with a line feed): next exits 3" 3 "$?"

# spec-example: idd-all-rest / existing work on GitHub is found by next
PR12='[{"number": 12, "body": "Refs #5", "headRefName": "feature-x", "headRefOid": "1111111111111111111111111111111111111111", "createdAt": "2021-01-01T00:00:00Z", "url": "https://example.invalid/pull/12"}]'
new ew-clear 5 9
run start --path PR --review no > /dev/null 2>&1
assert_eq "existing work (nothing): next hands out #5" "5" "$(run next 2> /dev/null | jget next)"
new ew-pr 5 9
printf '%s' "$PR12" > "$G/prs-open.json"
run start --path PR --review no > /dev/null 2>&1
assert_eq "existing work (an open pull request declares #5): next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
assert_grep_re "existing work (pull request): the reason begins with existing work and names pull request #12" '^existing work: .*#12' "$(attempt 5 reason)"
assert_true "existing work (pull request): no directory was made for #5" '[ ! -e "$(dir_of 5)" ]'
new ew-branch 5 9
git clone -q "$T.origin.git" "$S/other" 2>/dev/null; git -C "$S/other" checkout -q -b idd/5-x; printf 'w\n' > "$S/other/w.txt"
git -C "$S/other" add w.txt; git -C "$S/other" commit -q -m "work (#5)"; git -C "$S/other" push -q origin idd/5-x 2>/dev/null
run start --path PR --review no > /dev/null 2>&1
assert_eq "existing work (a branch of #5 on origin): next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
assert_grep_re "existing work (branch): the reason begins with existing work and names the branch" '^existing work: .*idd/5-x' "$(attempt 5 reason)"
assert_true "existing work (branch): no directory was made for #5" '[ ! -e "$(dir_of 5)" ]'
new ew-unknown 5 9
: > "$G/prs-open.fail"
run start --path PR --review no > /dev/null 2>&1
assert_eq "existing work (the pull requests cannot be read): next hands out neither #5 nor #9" "null" "$(run next 2> /dev/null | jget next)"
assert_grep_re "existing work (not determined): the reason says so" '^existing work: could not be determined' "$(attempt 5 reason)"
assert_true "existing work (not determined): no directory was made for #5" '[ ! -e "$(dir_of 5)" ]'
assert_grep_re "existing work (not determined): #9 is recorded for the same reason" '^existing work: could not be determined' "$(attempt 9 reason)"

new ew-crash 5 9
mkdir -p "$S/copy/lib"; cp "$RQ" "$S/copy/rest-queue.py"; cp -R "$PLUGIN/scripts/lib/." "$S/copy/lib/"
printf '#!/bin/sh\necho "check: crashed" >&2\nexit 1\n' > "$S/copy/check-existing-work.sh"
cp "$PLUGIN/scripts/idd-ci-gate.sh" "$S/copy/idd-ci-gate.sh"
printf '.claude/worktrees/\n' >> "$T/.git/info/exclude"   # the copy has no writer for that rule beside it
TOKC=$(python3 "$S/copy/rest-queue.py" start --cwd "$T" --repo "$REPO" --path PR --review no 2> /dev/null | sed -n 's/^token: //p')
OUT=$(python3 "$S/copy/rest-queue.py" next --cwd "$T" --repo "$REPO" --token "$TOKC" 2> /dev/null)
assert_eq "existing work (the check itself fails): nothing is handed out" "null" "$(printf '%s' "$OUT" | jget next)"
assert_grep_re "existing work (the check itself fails): the reason says it could not be determined" '^existing work: could not be determined' "$(attempt 5 reason)"

# ── block: many-candidates-with-existing-work ──
echo "── the existing-work check is asked about many candidates at once (#954) ──"
# spectra-scenario: idd-all-rest / candidates with work before the first free one / the calls of the existing-work check
new ask-first 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{}'
assert_eq "asked at once: the first candidate is clear: one call, for it alone" "5|5|" "$(copy_next | jget next)|$(calls)"
new ask-many 5 6 7 8 9 10 11
git -C "$T" branch -q idd/7-here
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["blocked"],"8":["blocked"]}'
assert_eq "asked at once: the first by itself, the others in one call, the one that is handed out once more; none for a local branch" \
  "9|5|6 8 9 10 11|9|" "$(copy_next | jget next)|$(calls)"
assert_eq "asked at once: the ones before it are recorded in their order" "5 stopped, 6 stopped, 7 stopped, 8 stopped, 9 null" "$(recorded | sed s/None/null/)"
assert_eq "asked at once: with the reason of their own" "existing work: PR #98 (E1)" "$(attempt 8 reason)"
new ask-again 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["clear","blocked"]}'
assert_eq "asked at once: work that began after the one call is found by the last look" "7|5|6 7|6|7|" "$(copy_next | jget next)|$(calls)"
assert_eq "asked at once: … and recorded as what that look said" "stopped|existing work: PR #96 (E1)" "$(attempt 6 outcome)|$(attempt 6 reason)"
new ask-unread 5 6 7 8
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["fail"],"7":["blocked"],"8":["fail","clear"]}'
assert_eq "asked at once: an issue that could not be read is asked about by itself, and spoils no other" "8|5|6 7 8|6|8|" "$(copy_next | jget next)|$(calls)"
assert_grep_re "asked at once: … it is recorded when that read fails too" '^existing work: could not be determined \(could not read issue #6\)' "$(attempt 6 reason)"
assert_eq "asked at once: … and the one between them has the answer of the one call" "existing work: PR #97 (E1)" "$(attempt 7 reason)"
new ask-limit 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["limit"],"6":["limit"],"7":["fail","limit"]}'
assert_eq "asked at once: a limit of the check is not asked about again, also beside a read that failed" "null|5|6 7|7|" "$(copy_next | jget next)|$(calls)"
assert_grep_re "asked at once: … and is the reason" '^existing work: could not be determined \(a list reached its limit' "$(attempt 6 reason)"
new ask-limit-beside 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["limit-beside"],"6":["limit-beside"],"7":["limit"]}'
assert_eq "asked at once: … nor when the reason goes on with what is only shown" "null|5|6 7|" "$(copy_next | jget next)|$(calls)"
# a read that failed for all of them (#954): what the check found stands when no other read could change it
new ask-shared 5 6 7 8 9
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"shared":[2],"5":["blocked"],"6":["resume","clear"],"7":["merged"],"8":["named"]}'
assert_eq "asked at once: a read for all of them failed: a branch to resume is asked about by itself, and handed out when it was a leftover" "6|5|6 7 8 9|6|" "$(copy_next | jget next)|$(calls)"
new ask-shared-blocked 5 6 7 8 9 10
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"shared":[2],"5":["blocked"],"6":["blocked"],"7":["merged"],"8":["named"],"9":["resume"]}'
assert_eq "asked at once: … a pull request that blocks is not asked about again, a branch that is still there is recorded" "10|5|6 7 8 9 10|9|10|" "$(copy_next | jget next)|$(calls)"
assert_eq "asked at once: … with the reason of that second answer" "existing work: branch idd/9-x (E4)" "$(attempt 9 reason)"
new ask-events 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["merged-unread","clear"]}'
assert_eq "asked at once: a merged pull request blocks because the reopening could not be read: asked about by itself" "6|5|6 7|6|" "$(copy_next | jget next)|$(calls)"
new ask-resume 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["resume"]}'
assert_eq "asked at once: with every read made, a branch to resume is settled by the one call" "7|5|6 7|7|" "$(copy_next | jget next)|$(calls)"
new ask-killed 5 6 7 8
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["blocked"],"7":["blocked"],"8":["clear","die","clear"]}'
{ copy_next > "$S/out"; } 2> /dev/null; assert_eq "asked at once: a next that is ended at its last look has written what it knew" "137||5 stopped, 6 stopped, 7 stopped" "$?|$(cat "$S/out")|$(recorded)"
assert_eq "asked at once: … and the following next asks about the rest only" "8|5|6 7 8|8|8|" "$(copy_next | jget next)|$(calls)"
new ask-killed-early 5 6 7
run start --path PR --review no > /dev/null 2>&1; stand_in_check '{"5":["blocked"],"6":["die","blocked"],"7":["clear"]}'
{ copy_next > /dev/null; } 2> /dev/null; assert_eq "asked at once: a next that is ended in the one call keeps the first" "137|5 stopped" "$?|$(recorded)"
new ask-hundreds $(seq 5 154)
run start --path PR --review no > /dev/null 2>&1; stand_in_check "$(python3 -c 'import json; print(json.dumps({str(n): ["blocked"] for n in range(5, 155)}))')"
assert_eq "asked at once: 150 candidates: no call holds more than 100" "null|1 100 49" "$(copy_next | jget next)|$(awk '{printf "%s%d", s, NF; s=" "}' "$S/copy/calls")"
# the check itself: every list is read once for the first, once for the others and once for the last look
new ask-real 5 6 7 8 9
python3 - "$G/prs-open.json" <<'PY'
import json, sys
json.dump([{"number": 10 + n, "body": "Refs #%d" % n, "headRefName": "feature-%d" % n, "headRefOid": "1" * 40, "createdAt": "2021-01-01T00:00:00Z",
            "url": "https://example.invalid/pull/%d" % (10 + n)} for n in (5, 6, 7, 8)], open(sys.argv[1], "w"))
PY
run start --path PR --review no > /dev/null 2>&1; : > "$G/calls.log"
assert_eq "asked at once (the check itself): next hands out #9" "9" "$(run next 2> /dev/null | jget next)"
assert_eq "asked at once (the check itself): three reads of the open pull requests, for five candidates" "3" "$(grep -c 'pulls?state=open' "$G/calls.log")"
assert_grep_re "asked at once (the check itself): #8 has its own pull request as the reason" '^existing work: PR #18 ' "$(attempt 8 reason)"
# … and a page of the merged pull requests that fails in the one call: #6 has the branch a squash merge left behind
new ask-real-unread 5 6 7
python3 - "$G" "$(pr_branch idd/6-x)" <<'PY'
import json, sys
pr = lambda number, body, head, sha, **more: dict({"number": number, "body": body, "headRefName": head, "headRefOid": sha, "createdAt": "2021-01-01T00:00:00Z",
                                                  "url": "https://example.invalid/pull/%d" % number}, **more)
json.dump([pr(15, "Refs #5", "feature-5", "1" * 40)], open(sys.argv[1] + "/prs-open.json", "w"))
json.dump([pr(16, "an earlier part", "idd/6-x", sys.argv[2], mergedAt="2021-01-02T00:00:00Z")], open(sys.argv[1] + "/prs-merged.json", "w"))
PY
run start --path PR --review no > /dev/null 2>&1; : > "$G/calls.log"; echo 2 > "$G/prs-merged.fail-read"
assert_eq "asked at once (the check itself): the merged ones cannot be read in the one call: #6 is not recorded for a leftover branch, it is handed out" "6" "$(run next 2> /dev/null | jget next)"

# ── block: record-leaves-every-directory (rows) ──
# spec-example: idd-all-rest / record leaves every directory as it was
# Scenario: a merged issue keeps its directory
for name in $LEAVE_NAMES; do this_row || continue; leave_row "$name"; done; rows_end   # the rows of lib.sh's leave_rows
# ── block: the-list-of-the-directories ──
echo "── the list of the directories ──"
# spec-example: idd-all-rest / the list of the directories
new dirs-none 5
list_dirs > "$S/dirs.out" 2> "$S/err"; rc=$?
assert_exit "dirs (no directory): exits 0" 0 "$rc"
assert_output_grep "dirs (no directory): says that there is none" "below $T/.claude/worktrees: 0" "$S/dirs.out"
assert_true "dirs (no directory): GitHub was asked nothing" '[ ! -s "$G/calls.log" ]'
assert_true "dirs (no directory): and no folder was made" '[ ! -e "$T/.claude/worktrees" ] && [ ! -e "$T/.claude/.idd/state" ]'

new dirs 5 9
begin; D=$(dir_of 5); pushed
printf 'more\n' >> "$D/w.txt"; git -C "$D" commit -q -am "more (#5)"                       # one commit that was not pushed
printf 'stashed\n' >> "$D/a.txt"; git -C "$D" stash -q                                      # a stash
printf 'changed\n' >> "$D/a.txt"; printf 'n\n' > "$D/notes.txt"                             # a change and an untracked file
printf 'build/\n' >> "$D/.git/info/exclude"; mkdir -p "$D/build"; printf 'bin\n' > "$D/build/out.bin"   # an ignored file
git -C "$D" tag idd-5-verified; git -C "$D" tag on-origin main; git -C "$D" push -q origin on-origin 2> /dev/null
git -C "$D" notes add -m "a note" HEAD 2> /dev/null                                           # a ref of another kind
run record --issue 5 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1; D9=$(dir_of 9)
run record --issue 9 --reason y > /dev/null 2>&1; run report > /dev/null 2>&1               # the run has ended: no state, no token
W="$T/.claude/worktrees"
mkdir "$W/.rest-12-0123456789abcdef"; printf 'x\n' > "$W/rest-12"; ln -s "$S/elsewhere" "$W/rest-13"; mkdir "$W/agent-xyz"
git_fixture_init "$W/rest-14" -b main; git -C "$W/rest-14" remote add origin "$S/another/place.git"
echo CLOSED > "$G/state-5"; gh_tags
cat > "$G/prs-all.json" <<'PRS'
[{"number": 77, "state": "closed", "merged_at": "2026-12-01T00:00:00Z", "ref": "idd/5-x", "repo": "o/r"},
 {"number": 80, "state": "closed", "merged_at": null, "ref": "idd/5-y", "repo": "O/R"},
 {"number": 81, "state": "open", "merged_at": null, "ref": "idd/50-z", "repo": "o/r"},
 {"number": 82, "state": "open", "merged_at": null, "ref": "idd/5-f", "repo": "fork/r"},
 {"number": 83, "state": "open", "merged_at": null, "ref": "idd/5", "repo": "o/r"}]
PRS
: > "$G/calls.log"
python3 "$HERE/treecheck.py" whole "$T" > "$S/tree-before.txt"
list_dirs > "$S/dirs.out" 2> "$S/err"; rc=$?
python3 "$HERE/treecheck.py" whole "$T" > "$S/tree-after.txt"
assert_exit "dirs: exits 0 after the report ended the run, without a token" 0 "$rc"
[ "$rc" = 0 ] || cat "$S/err"
require "dirs: every file below the starting working tree, the directories and their git directories included, is as it was" cmp -s "$S/tree-before.txt" "$S/tree-after.txt"
assert_true "dirs: no run state was made" '[ ! -e "$(state_file)" ]'
assert_output_grep "dirs: counts what is named as rest mode names a directory" "below $W: 6" "$S/dirs.out"
assert_output_grep "dirs: and says that the other entry is not listed" "entries there that are not named as rest mode names a directory, and are not listed: 1" "$S/dirs.out"
refute_output_grep "dirs: which it does not name" "agent-xyz" "$S/dirs.out"
P5=$(dirs_part "$D")
assert_grep_re "dirs (#5): the state of the issue" '^  issue #5 is closed$' "$P5"
assert_grep_re "dirs (#5): its pull requests, each with its branch and what became of it, and no pull request of #50 or of a fork" \
  '^  pull requests of o/r from a branch idd/5 or idd/5-…: 3 — #77 \(idd/5-x\) merged, #80 \(idd/5-y\) closed without a merge, #83 \(idd/5\) open$' "$P5"
assert_grep_re "dirs (#5): the branch and the commit checked out" '^  checked out: branch idd/5-x, at commit [0-9a-f]{12}$' "$P5"
assert_grep_re "dirs (#5): the changed and the untracked file" '^  files changed or untracked: 2 — a\.txt, notes\.txt$' "$P5"
assert_grep_re "dirs (#5): the ignored folder" '^  files and folders git ignores: 1 — build/$' "$P5"
assert_grep_re "dirs (#5): the commit that was not pushed" '^  local branches with commits that no remote-tracking ref of the directory holds: 1 — idd/5-x \(1\)$' "$P5"
assert_grep_re "dirs (#5): the stash, by its name (PR #854 review)" '^  stash entries: 1 — stash@\{0\}$' "$P5"
assert_grep_re "dirs (#5): the tag GitHub does not have, and not the one it has" '^  tags GitHub does not have, or has at another object \(of 2 here\): 1 — idd-5-verified$' "$P5"
assert_grep_re "dirs (#5): the notes" '^  other refs \(git notes and the like\): 1 — refs/notes/commits$' "$P5"
assert_grep_re "dirs (#5): no linked working tree" '^  linked working trees elsewhere that use its git directory: 0$' "$P5"
P9=$(dirs_part "$D9")
assert_grep_re "dirs (#9): the state of the issue" '^  issue #9 is open$' "$P9"
assert_grep_re "dirs (#9): no pull request" '^  pull requests of o/r from a branch idd/9 or idd/9-…: 0$' "$P9"
assert_eq "dirs (#9): a directory that holds nothing of its own says 0 for each of the eight kinds" "8" "$(printf '%s\n' "$P9" | grep -v 'pull requests' | grep -c -E ': 0$')"
assert_grep "dirs: a temporary folder is said to be one" "a temporary folder that a next made for the clone of #12" "$(dirs_part "$W/.rest-12-0123456789abcdef")"
assert_grep "dirs: and what is in it" "not a clone: a folder without a git directory of its own that git can use (0 entries at its top)" "$(dirs_part "$W/.rest-12-0123456789abcdef")"
assert_grep "dirs: a file at the place of a directory" "not a clone: not a folder" "$(dirs_part "$W/rest-12")"
assert_grep "dirs: a symbolic link at the place of a directory is not followed" "not a clone: a symbolic link (to $S/elsewhere); it is not followed" "$(dirs_part "$W/rest-13")"
P14=$(dirs_part "$W/rest-14")
assert_grep "dirs: a clone of another repository at the place says so" "its origin is not o/r" "$P14"
refute_grep "dirs: and nothing GitHub says of #14 is shown for it" "issue #14" "$P14"
assert_true "dirs: GitHub was not asked about #14" '! grep -F "issues/14" "$G/calls.log" > /dev/null'
assert_grep "dirs: its tags are not compared" "not compared with GitHub (its origin is not this repository)" "$P14"
assert_eq "dirs: no line under a directory draws a conclusion (safe, clean, delete, remove)" "0" "$(grep -E '^  ' "$S/dirs.out" | grep -c -i -E 'safe|clean|delet|remov')"
assert_output_grep "dirs: the list says what was not looked at" "Not looked at in any directory: " "$S/dirs.out"
assert_output_grep "dirs: and that it decides nothing" "This list does not say whether a directory can be deleted: a person decides that, for each directory." "$S/dirs.out"
assert_eq "dirs: the pull requests and the tags were each read once" "1 1" "$(grep -c 'pulls?state=all' "$G/calls.log" | tr -d ' ') $(grep -c 'matching-refs/tags' "$G/calls.log" | tr -d ' ')"
# what GitHub does not answer is said to be unread; what the directory holds is still listed
: > "$G/prs-all.fail"; : > "$G/tags.fail"; : > "$G/issue-5.fail"; rm "$G/state-9"  2> /dev/null; : > "$G/issue-9.pr"
list_dirs > "$S/dirs2.out" 2> "$S/err"; rc=$?
assert_exit "dirs (GitHub does not answer): exits 0" 0 "$rc"
P5=$(dirs_part "$D" "$S/dirs2.out")
assert_grep "dirs (GitHub does not answer): the issue is said to be unread" "issue #5: could not be read (" "$P5"
assert_grep "dirs (GitHub does not answer): so are the pull requests" "pull requests from its branch: could not be read (" "$P5"
assert_grep_re "dirs (GitHub does not answer): the tags are counted and said not to be compared" 'tags: 2 here, not compared with GitHub \(' "$P5"
assert_grep_re "dirs (GitHub does not answer): the stash is still listed" '^  stash entries: 1 — stash@\{0\}$' "$P5"
assert_grep "dirs: a number that is a pull request is said to be one" "#9 is a pull request, open" "$(dirs_part "$D9" "$S/dirs2.out")"
issues 9; rm -f "$G/issue-5.fail"
list_dirs > "$S/dirs3.out" 2> "$S/err"
assert_grep "dirs: a number GitHub has no issue for" "GitHub has no issue #5 in o/r" "$(dirs_part "$D" "$S/dirs3.out")"
# the folder of the directories behind a symbolic link is not read
new dirs-link 5
mkdir -p "$T/.claude" "$S/real/rest-5"; ln -s "$S/real" "$T/.claude/worktrees"
list_dirs > "$S/dirs.out" 2> "$S/err"; rc=$?
assert_exit "dirs (a symbolic link on the way): exits 3" 3 "$rc"
assert_output_grep "dirs (a symbolic link on the way): and says so" "is a symbolic link: the directories are not read through it" "$S/err"
# the place of the folder of the directories taken by a file: it cannot be listed, which is not "none" (PR #854 review)
new dirs-file 5
mkdir -p "$T/.claude"; printf 'x\n' > "$T/.claude/worktrees"
list_dirs > "$S/dirs.out" 2> "$S/err"; rc=$?
assert_exit "dirs (a file where the folder of the directories goes): exits 3" 3 "$rc"
assert_eq "dirs (a file where the folder of the directories goes): and prints no list" "" "$(cat "$S/dirs.out")"
assert_output_grep "dirs (a file where the folder of the directories goes): the reason names the folder" "could not list .claude/worktrees/" "$S/err"
rq dirs --cwd "$T" > /dev/null 2>&1; assert_exit "dirs: without --repo is a usage error" 2 "$?"
# the report and the skill point at the list
new dirs-report 5; begin; run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "dirs: the report says that the directories can be listed with what each holds" "ask for the list of the rest directories" "$S/report.out"
refute_output_grep "dirs: and names no command for a person to type" "rest-queue.py" "$S/report.out"
ENDING=$(awk '/^### 結束$/{f=1; next} f && /^### /{exit} f' "$SKILL")
assert_grep "dirs: the skill runs the list when a person asks what the directories hold" 'rest-queue.py" dirs --cwd "$REST_ROOT" --repo "$GITHUB_REPO"' "$ENDING"
assert_grep "dirs: and passes it on as it is, deciding nothing" "不依這份清單代為判斷或刪除" "$ENDING"

# ── block: dirs-leaves-every-directory (rows) ──
# spec-example: idd-all-rest / the list leaves every directory as it was
for name in $LEAVE_NAMES; do this_row || continue; dirs_row "$name"; done; rows_end

# ── block: the-directory-of-an-issue-3 ──
new whole-listing 5 9
begin; D=$(dir_of 5)
python3 "$HERE/treecheck.py" whole "$D" > "$S/w1.txt"
mkdir -p "$D/.claude/.idd"; printf '{"n":1}\n' > "$D/$ROUTING"
python3 "$HERE/treecheck.py" whole "$D" > "$S/w2.txt"
assert_true "listing of a directory: a routing log written in it shows" '! cmp -s "$S/w1.txt" "$S/w2.txt"'
printf 'x\n' >> "$D/.git/description"
python3 "$HERE/treecheck.py" whole "$D" > "$S/w3.txt"
assert_true "listing of a directory: a changed file of its git directory shows" '! cmp -s "$S/w2.txt" "$S/w3.txt"'
new record-leaves-merged 5 9
begin; D=$(dir_of 5); pushed; python3 "$HERE/treecheck.py" whole "$D" > "$S/dir-before.txt"; echo CLOSED > "$G/state-5"
OUT=$(run record --issue 5 2> /dev/null)
assert_eq "record (a merged and closed issue): the outcome is closed and the directory is printed" "closed|$D" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget dir)"
python3 "$HERE/treecheck.py" whole "$D" > "$S/dir-after.txt"
require "record (a merged and closed issue): the directory is there, as it was" cmp -s "$S/dir-before.txt" "$S/dir-after.txt"

# ── block: the-starting-working-tree (rows) ──
# spec-example: idd-all-rest / the starting working tree is the same after every ending
# Scenario: a run changes nothing in the working tree it was started in
for name in $LEAVE_NAMES; do this_row || continue; tree_row "$name"; done; rows_end
# ── block: the-directory-of-an-issue-4 ──

# spec-example: idd-all-rest / reading the starting working tree does not write its index
new index-bytes 5 9
printf 'd\n' > "$T/d.txt"; git -C "$T" add d.txt; git -C "$T" commit -q -m d; touch -t 202001010000 "$T/d.txt"
IDX=$(git -C "$T" rev-parse --git-path index); case "$IDX" in /*) ;; *) IDX="$T/$IDX" ;; esac
BEFORE=$(shasum "$IDX" | cut -d' ' -f1)
begin; run record --issue 5 --reason x > /dev/null 2>&1
assert_eq "the index of the starting working tree: its bytes are those before start" "$BEFORE" "$(shasum "$IDX" | cut -d' ' -f1)"

# spec-example: idd-all-rest / a change of the starting working tree is reported
# a run whose starting directory is given through a symbolic link (a synced folder, /tmp on macOS): every command
# resolves --cwd, next prints the directory below the real path, and here and init agree with it
new root-link 5 9
ln -s "$T" "$S/link"
K=$(rq start --cwd "$S/link" --repo "$REPO" --path PR --review no 2> /dev/null | sed -n 's/^token: //p'); assert_true "root through a link: start exits 0 and prints a token" '[ -n "$K" ]'
OUT=$(rq next --cwd "$S/link" --repo "$REPO" --token "$K" 2> /dev/null)
assert_eq "root through a link: next prints the directory below the real path" "$T/.claude/worktrees/rest-5" "$(printf '%s' "$OUT" | jget dir)"
D=$(printf '%s' "$OUT" | jget dir)
(cd "$D" && python3 "$RQ" here --cwd "$D" --repo "$REPO" --issue 5 --token "$K") > /dev/null 2>&1; assert_exit "root through a link: here exits 0 at the directory next printed" 0 "$?"
(cd "$S/link/.claude/worktrees/rest-5" && python3 "$RQ" here --cwd "$S/link/.claude/worktrees/rest-5" --repo "$REPO" --issue 5 --token "$K") > /dev/null 2>&1; assert_exit "root through a link: here exits 1 for the directory named through the link" 1 "$?"
python3 "$PLUGIN/scripts/close-stage.py" init --cwd "$D" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch idd/5-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$S/link" --rest-token "$K" > /dev/null 2>&1; assert_exit "root through a link: init takes the rest root through the link" 0 "$?"
rq record --cwd "$S/link" --repo "$REPO" --issue 5 --token "$K" --reason x > /dev/null 2>&1; assert_exit "root through a link: record exits 0" 0 "$?"

new root-same 5 9
begin; run record --issue 5 --reason x > /dev/null 2>&1; rc=$?; run report > "$S/report.out" 2>&1
assert_exit "starting working tree (nothing happens): record exits 0" 0 "$rc"
refute_output_grep "starting working tree (nothing happens): the report says nothing about it" "this working tree changed" "$S/report.out"
new root-file 5 9
begin; printf 'edited\n' >> "$T/a.txt"; run record --issue 5 --reason x > /dev/null 2>&1; rc=$?; run report > "$S/report.out" 2>&1
assert_exit "starting working tree (a file is changed): record exits 0" 0 "$rc"
assert_output_grep "starting working tree (a file is changed): the report says the files changed while #5 ran" "while it ran, this working tree changed (the files)" "$S/report.out"
assert_output_grep "starting working tree (a file is changed): and that rest mode does not write there" "rest mode does not write there" "$S/report.out"
new root-commit 5 9
begin; printf 'c\n' > "$T/c.txt"; git -C "$T" add c.txt; git -C "$T" commit -q -m "by a person"; run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "starting working tree (a commit is made): the report says the checked-out commit changed" "this working tree changed (the checked-out commit)" "$S/report.out"
new root-again 5 9
printf 'changed\n' >> "$T/a.txt"   # already listed as changed when #5 is handed out
begin; printf 'once more\n' >> "$T/a.txt"; run record --issue 5 --reason x > /dev/null 2>&1; rc=$?; run report > "$S/report.out" 2>&1
assert_exit "starting working tree (a file already changed is changed once more): record exits 0" 0 "$rc"
refute_output_grep "starting working tree (a file already changed is changed once more): the report says nothing about it, as git lists the same" "this working tree changed" "$S/report.out"
new root-stash 5 9
begin; printf 'edited\n' >> "$T/a.txt"; git -C "$T" stash -q; run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "starting working tree (a stash is made): the report says the stash changed" "this working tree changed (the stash)" "$S/report.out"

# spec-example: idd-all-rest / the existing-work check does not fetch in the starting working tree
new no-fetch 5 9
git -C "$T" push -q origin main:gone 2> /dev/null; git -C "$T" fetch -q origin 2> /dev/null   # origin/gone in T …
git --git-dir "$T.origin.git" branch -q -D gone                                                 # … whose branch origin no longer has
git -C "$T" push -q origin main:idd/9-x 2> /dev/null                                            # a branch of #9 on origin
git -C "$T" config fetch.pruneTags true; git -C "$T" config remote.origin.pruneTags true
git -C "$T" config --add remote.origin.fetch '+refs/tags/*:refs/tags/*'
git -C "$T" tag mytag
git -C "$T" config core.fsmonitor true   # git status would start a daemon that writes into the git directory
refs_of > "$S/refs-before.txt"; python3 "$HERE/treecheck.py" list "$T" > "$S/list-before.txt"
run start --path PR --review no > /dev/null 2>&1
assert_eq "no fetch at T: next hands out #5" "5" "$(run next 2> /dev/null | jget next)"
run record --issue 5 --reason x > /dev/null 2>&1
# with bare repositories allowed only when named (safe.bareRepository=explicit): the check names its repository
assert_eq "no fetch at T: the following next hands out nothing more" "true" \
  "$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.bareRepository GIT_CONFIG_VALUE_0=explicit run next 2> /dev/null | jget done)"
assert_eq "no fetch at T: #9 is recorded as stopped" "stopped" "$(attempt 9 outcome)"
assert_grep "no fetch at T: as existing work that names its branch on origin" "idd/9-x" "$(attempt 9 reason)"
refs_of > "$S/refs-after.txt"
require "no fetch at T: every ref of T, its packed-refs and its FETCH_HEAD are as they were (mytag and origin/gone among them)" cmp -s "$S/refs-before.txt" "$S/refs-after.txt"
python3 "$HERE/treecheck.py" list "$T" > "$S/list-after.txt"
assert_true "no fetch at T: and every file of its git directory, with core.fsmonitor set" 'python3 "$HERE/treecheck.py" same "$S/list-before.txt" "$S/list-after.txt"'
git -C "$T" fsmonitor--daemon stop > /dev/null 2>&1 || true
assert_true "no fetch at T: mytag and origin/gone are there" 'grep -q "^refs/tags/mytag " "$S/refs-after.txt" && grep -q "^refs/remotes/origin/gone " "$S/refs-after.txt"'

# spec-example: idd-all-rest / the folder of the directories is ignored before a run starts
new ignore-dirs 5
assert_eq "folder of the directories: no rule covers it before the run" "1" "$(git -C "$T" check-ignore -q .claude/worktrees/rest-0/x; echo $?)"
run start --path PR --review no > /dev/null 2>&1; assert_exit "folder of the directories: start exits 0" 0 "$?"
run next > /dev/null 2>&1
assert_eq "folder of the directories: git status lists nothing below it after next" "0" "$(git -C "$T" status --porcelain --untracked-files=all | grep -c 'claude/worktrees')"
assert_true "folder of the directories: the rule is in the local exclude file" 'grep -q "^\.claude/worktrees/$" "$T/.git/info/exclude"'
assert_eq "folder of the directories: and no tracked file was changed" "" "$(git -C "$T" status --porcelain --untracked-files=no)"

# spec-example: idd-all-rest / the report names the directory of every issue
new report-dirs 5 9
begin; D=$(dir_of 5); printf 'changed\n' >> "$D/a.txt"; run record --issue 5 --reason "verify gate: not_clean" > /dev/null 2>&1
run next > /dev/null 2>&1; echo CLOSED > "$G/state-9"; D9=$(dir_of 9); run record --issue 9 > /dev/null 2>&1
issues 5; run report > "$S/report.out" 2>&1
assert_grep "report (every directory): the entry of #5 names its directory" "its directory: $D" "$(awk '/^  #5 /{f=1; next} f&&/^    /{print; next} f{exit}' "$S/report.out")"
assert_grep "report (every directory): the entry of #9 names its directory" "its directory: $D9" "$(awk '/^  #9($| )/{f=1; next} f&&/^    /{print; next} f{exit}' "$S/report.out")"
assert_output_grep "report (every directory): one line says rest mode removes no directory" "rest mode removes no directory" "$S/report.out"
assert_output_grep "report (every directory): and that a person looks at it and deletes it" "Look at a directory and delete it" "$S/report.out"
assert_eq "report (every directory): the directory of #5 still holds the changed a.txt" "changed" "$(tail -1 "$D/a.txt")"
assert_eq "report (every directory): no line under a stopped issue names /idd-all" "0" "$(stopped_block "$S/report.out" | grep -c '/idd-all')"
rm -rf "$D"   # the step the report names
run start --path PR --review no > /dev/null 2>&1
assert_eq "report (every directory): once it is deleted, a new run hands #5 out again" "5" "$(run next 2> /dev/null | jget next)"

# spec-example: idd-all-rest / the report names the directory of an issue in flight
new report-flight-dir 5
begin; run report > "$S/report.out" 2>&1
assert_output_grep "report (in flight): #5 is named as handed out without a recorded outcome" "handed out, no outcome recorded (1):" "$S/report.out"
assert_true "report (in flight): #5 is on a line of its own under it" 'grep -A1 -F "handed out, no outcome recorded (1):" "$S/report.out" | grep -qx "  #5"'
assert_true "report (in flight): the line below #5 is its directory" 'grep -A1 -x "  #5" "$S/report.out" | tail -1 | grep -qF "$(dir_of 5)"'
new report-flight-moved 5
begin; mv "$(dir_of 5)" "$S/away"; run report > "$S/report.out" 2>&1
assert_true "report (in flight, moved away): the line below #5 names where it was made, not there any more" 'grep -A1 -x "  #5" "$S/report.out" | tail -1 | grep -F "$(dir_of 5)" | grep -qF "not there any more"'

# spec-example: idd-all-rest / the report names an issue once
new once-closed 5; begin; echo CLOSED > "$G/state-5"; run record --issue 5 > /dev/null 2>&1; run report > "$S/report.out" 2>&1; report_once "closed, its directory kept"
new once-closed-reason 5; begin; echo CLOSED > "$G/state-5"; run record --issue 5 --reason 'Stopped: /idd-close did not finish' > /dev/null 2>&1
run report > "$S/report.out" 2>&1; report_once "closed with a reason"
new once-flight 5; begin; run report > "$S/report.out" 2>&1; report_once "in flight"
new once-stopped 5; begin; run record --issue 5 --reason 'verify gate: not_clean' > /dev/null 2>&1; run report > "$S/report.out" 2>&1; report_once "stopped"

# spec-example: idd-all-rest / a report that cannot be written keeps the run
new report-unwritten 5; begin; run record --issue 5 --reason x > /dev/null 2>&1; BEFORE=$(cat "$(state_file)")
run report >&- 2> "$S/err"; rc=$?
assert_exit "report (standard output closed): exits 3" 3 "$rc"
assert_eq "report (standard output closed): the run state is there, as it was" "$BEFORE" "$(cat "$(state_file)" 2> /dev/null)"
if [ -w /dev/full ]; then
  run report > /dev/full 2> "$S/err"; rc=$?
  assert_exit "report (standard output on a full disk): exits 3" 3 "$rc"
  assert_eq "report (standard output on a full disk): the run state is there, as it was" "$BEFORE" "$(cat "$(state_file)" 2> /dev/null)"
fi
run report > "$S/report.out" 2> "$S/err"; rc=$?
assert_exit "report (standard output a file): exits 0" 0 "$rc"
assert_true "report (standard output a file): the run state is gone" '[ ! -e "$(state_file)" ]'
assert_true "report (in flight): a line under it names its directory" 'grep -Fx "    its directory: $(dir_of 5)" "$S/report.out" > /dev/null'

# spec-example: idd-all-rest / the report prints a path as it is
LONG="report  path/$(printf 'y%.0s' $(seq 1 150))/$(printf 'z%.0s' $(seq 1 160))"
new "$LONG" 5 9
assert_true "report (a path as it is): the path of T holds two spaces in a row and is longer than 300 characters" 'case "$T" in *"  "*) [ "${#T}" -gt 300 ] ;; *) false ;; esac'
begin; run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_true "report (a path as it is): a line is four spaces, a label and the path of the directory exactly" 'grep -Fx "    its directory: $(dir_of 5)" "$S/report.out" > /dev/null'

# spec-example: idd-all-rest / the report names a temporary folder that is left
new report-tmp 5 9
begin; D=$(dir_of 5); unmade; rm -rf "$D"
LEFT="$T/.claude/worktrees/.rest-5-left"; mkdir -p "$LEFT"; printf 'half\n' > "$LEFT/partial.txt"   # what a next that was ended during the clone left
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["attempts"][0]["tmps"]=[sys.argv[2]]; json.dump(s, open(p,"w"))' "$(state_file)" "$LEFT"
OUT=$(run next 2> /dev/null)
assert_eq "report (a temporary folder): the next after it hands out #5 again, made in a new folder" "5|true" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)"
run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
UNDER5=$(awk '/^  #5 /{f=1; next} f&&/^    /{print; next} f{exit}' "$S/report.out")
assert_grep "report (a temporary folder): under #5 it names the directory" "its directory: $D" "$UNDER5"
assert_grep "report (a temporary folder): and the folder that was left" "$LEFT" "$UNDER5"
assert_eq "report (a temporary folder): which is still there" "half" "$(cat "$LEFT/partial.txt" 2>/dev/null)"

# ── block: start-next-and-the-branch-step ──
echo "── start, next and the branch step ──"
# spec-example: idd-all-rest / fewer comments than the issue has
new comments-short 5:diag=Simple,comments=130
printf '[{"assoc": "MEMBER", "body": "one", "login": "me", "type": "User"}]' > "$G/comments-5.json"
rq list --repo "$REPO" --json > "$S/out" 2> "$S/err"; rc=$?
assert_true "fewer comments than the issue has: list does not exit 0" "[ $rc != 0 ]"
assert_eq "fewer comments than the issue has: and prints no list" "" "$(cat "$S/out")"
assert_output_grep "fewer comments than the issue has: the reason says the comments were not read completely" "comments of #5" "$S/err"

# spec-example: idd-all-rest / the step that creates the branch does not overwrite a file git ignores
new step05 5
printf '.vscode/\n' >> "$T/.git/info/exclude"; mkdir -p "$T/.vscode"; printf 'MINE\n' > "$T/.vscode/settings.json"
git clone -q "$T.origin.git" "$S/other" 2>/dev/null; mkdir -p "$S/other/.vscode"; printf 'TEAM\n' > "$S/other/.vscode/settings.json"
git -C "$S/other" add .vscode; git -C "$S/other" commit -q -m "team settings"; git -C "$S/other" push -q origin main 2>/dev/null
CREATE=$(grep -F -- '--no-track -b "$BRANCH" "origin/$DEFAULT"' "$SKILL" | grep -F 'git -C')
assert_eq "skill: one line of Step 0.5 creates the branch from the remote default branch" "1" "$(printf '%s\n' "$CREATE" | grep -c .)"
assert_grep "skill: it checks out in the way that does not overwrite a file git ignores" "--no-overwrite-ignore" "$CREATE"
assert_grep "skill: and so does the line that takes up a branch on the remote" "--no-overwrite-ignore" "$(grep -F 'git -C' "$SKILL" | grep -F -- '-b "$BRANCH" "origin/$BRANCH"')"
git -C "$T" fetch -q origin main
(CWD="$T"; BRANCH=idd/5-x; DEFAULT=main; eval "$(printf '%s\n' "$CREATE" | sed 's/ *|| abort.*$//; s/ *#.*$//')") > /dev/null 2> "$S/git.err"; rc=$?
assert_true "step 0.5: that line, run as it is written, fails while the file is in the way" "[ $rc != 0 ]"
assert_eq "step 0.5: and the file still holds what it held" "MINE" "$(cat "$T/.vscode/settings.json")"
assert_output_grep "step 0.5: git names the file" ".vscode/settings.json" "$S/git.err"

# spec-example: idd-all-rest / an issue with a local branch is recorded, not handed out
new local-branch 5 9
git -C "$T" branch idd/5-old
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "start: says a candidate with a pull request or branch is recorded as existing work" "recorded as existing work when its turn comes" "$S/start.out"
refute_output_grep "start: says nothing about attachment files" "attachment files" "$S/start.out"

# spec-example: idd-all-rest / candidates with a local branch are listed apart
assert_output_grep "start: the run order names #9 and not #5" "to run (1): #9" "$S/start.out"
assert_output_grep "start: and #5 is on a line of its own, as a candidate with a local branch" "candidates with a local branch or a directory an earlier run kept, recorded as existing work when their turn comes (1): #5" "$S/start.out"
assert_eq "local branch: next hands out #9" "9" "$(run next | jget next)"
assert_eq "local branch: #5 is recorded as stopped with the branch" "stopped|existing work: local branch idd/5-old" \
  "$(python3 -c 'import json,sys; a=json.load(open(sys.argv[1]))["attempts"][0]; print(a["outcome"] + "|" + a["reason"]) if a["issue"] == 5 else print("not #5")' "$(state_file)")"
new local-branch-other 5 9
git -C "$T" branch idd/50-x; git -C "$T" branch idd/5x
assert_eq "local branch: a branch of another issue does not count" "5" "$(run start --path PR --review no > /dev/null 2>&1; run next | jget next)"
new local-branch-all 5
git -C "$T" branch idd/5
assert_eq "local branch: when every candidate has one, the run is done" "true" "$(run start --path PR --review no > /dev/null 2>&1; run next | jget done)"

# spec-example: idd-all-rest / a run state that git would track
new tracked 5
printf '.claude/.idd/local.json\n' > "$T/.git/info/exclude"
run start --path PR --review no > "$S/out" 2> "$S/err"; rc=$?
assert_exit "tracked state: start exits 3" 3 "$rc"
assert_output_grep "tracked state: its reason line names the folder" ".claude/.idd/state/" "$S/err"
assert_output_grep "tracked state: and says how to ignore it" "info/exclude" "$S/err"
assert_file_absent "tracked state: no run state file exists" "$(state_file)"
assert_true "tracked state: nothing was written in the tree" '[ -z "$(git -C "$T" status --porcelain)" ]'
new nogit 5
rm -rf "$T/.git"
run start --path PR --review no > /dev/null 2>&1; assert_exit "start: a folder that is not a git working tree exits 3" 3 "$?"
new one-file 5
printf '.claude/.idd/state/idd-all-rest.json\n' > "$T/.git/info/exclude"
run start --path PR --review no > /dev/null 2> "$S/err"; assert_exit "start: ignoring only the run state file is not enough (the folder holds other state)" 3 "$?"
assert_output_grep "start: and the reason names the folder" ".claude/.idd/state/" "$S/err"

# spec-example: idd-all-rest / a run that was downgraded to direct-commit is refused
new downgraded 5
rq start --cwd "$T" --repo "$REPO" --path direct-commit --requested-path PR --review no > "$S/out" 2> "$S/err"; rc=$?
assert_exit "downgraded: start exits 3" 3 "$rc"
assert_output_grep "downgraded: its reason line names the plugin that is missing" "ralph-loop" "$S/err"
assert_output_grep "downgraded: and the path nobody chose" "downgraded to direct-commit" "$S/err"
assert_output_grep "downgraded: it says that --no-pr takes the place of --pr" "in place of --pr" "$S/err"
assert_file_absent "downgraded: no run state file exists" "$(state_file)"
assert_file_absent "downgraded: gh was not called" "$G/calls.log"
refute_grep_re "downgraded: the reason holds no /idd-all command line to copy" '/idd-all +--' "$(cat "$S/err")"
rq start --cwd "$T" --repo "$REPO" --path direct-commit --review no > /dev/null 2>&1; assert_exit "start: direct-commit without the path that was asked for is a wrong call (usage)" 2 "$?"
rq start --cwd "$T" --repo "$REPO" --path sideways --review no > /dev/null 2>&1; assert_exit "start: a path that is neither: exit 3" 3 "$?"
assert_file_absent "start: and none of them left a run state" "$(state_file)"
rq start --cwd "$T" --repo "$REPO" --review no > /dev/null 2>&1; assert_exit "start: the path is required (usage)" 2 "$?"
rq start --cwd "$T" --repo "$REPO" --path PR > /dev/null 2>&1; assert_exit "start: the review flag is required (usage)" 2 "$?"
rq start --cwd "$T" --repo "$REPO" --path PR --review maybe > /dev/null 2>&1; assert_exit "start: the review flag is yes or no (usage)" 2 "$?"

# spec-example: idd-all-rest / start stores the default branch
new default-branch 5
echo trunk > "$G/default-branch"; git -C "$T" branch -q -m trunk
run start --path PR --review no > /dev/null 2>&1; rc=$?
assert_exit "default branch: start exits 0" 0 "$rc"
assert_eq "default branch: the run state holds the path and the default branch" "PR|trunk" \
  "$(python3 -c 'import json,sys; s=json.load(open(sys.argv[1])); print(s["path"] + "|" + s["default"])' "$(state_file)")"
echo other > "$G/default-branch"; run start --path PR --review no --take-over > /dev/null 2>&1
assert_exit "default branch: the run is resumed (start --take-over exits 0)" 0 "$?"
assert_eq "default branch: a resumed run keeps the one it stored" "trunk" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["default"])' "$(state_file)")"
assert_eq "default branch: the run state holds the URL of origin at T" "$(origin_of "$T")" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["origin"])' "$(state_file)")"

# spec-example: idd-all-rest / a state copied into another working tree is not used
new copied 5
write_state 1 "[{\"issue\": 5, \"outcome\": null, \"dir\": \"$(dir_of 5)\", \"made\": false, \"mark\": \"$(printf 'm%.0s' $(seq 1 32))\", \"origin\": \"\", \"tmps\": []}]"
cp -R "$T" "$S/U"   # the working tree and its state folder, copied
rq start --cwd "$S/U" --repo "$REPO" --path PR --review no --take-over > /dev/null 2> "$S/err"; rc=$?
assert_exit "copied state: start --take-over at the copy exits 3" 3 "$rc"
assert_output_grep "copied state: and names the state file" "idd-all-rest.json" "$S/err"
rq next --cwd "$S/U" --repo "$REPO" --token "$TEST_TOKEN" > /dev/null 2>&1; rc=$?
assert_exit "copied state: next at the copy with the token of the run exits 1" 1 "$rc"
assert_eq "copied state: nothing was made below either folder of the directories" "0|0" \
  "$(ls -A "$T/.claude/worktrees" 2> /dev/null | grep -c .)|$(ls -A "$S/U/.claude/worktrees" 2> /dev/null | grep -c .)"

new two-urls 5
git -C "$T" remote set-url --add origin "$S/elsewhere.git"
run start --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "origin with two URLs: start exits 3" 3 "$rc"
assert_output_grep "origin with two URLs: and says rest mode makes every directory from one" "for origin in this repository" "$S/err"
assert_true "origin with two URLs: and begins no run" '[ ! -e "$(state_file)" ]'

# spec-example: idd-all-rest / origin is read once, when the run starts
new origin-once 5
git_fixture_init "$S/B.git" --bare -b main; git -C "$T" push -q "$S/B.git" main 2> /dev/null
git clone -q "$S/B.git" "$S/bwork" 2> /dev/null; printf 'b\n' > "$S/bwork/b.txt"
git -C "$S/bwork" add b.txt && git -C "$S/bwork" commit -q -m b && git -C "$S/bwork" push -q origin main 2> /dev/null
run start --path PR --review no > /dev/null 2>&1
git -C "$T" remote set-url origin "$S/B.git"
run next > /dev/null 2>&1
assert_eq "origin once: the directory of #5 is a clone of the origin the run started with" "$(origin_of "$T")" "$(git -C "$(dir_of 5)" remote get-url origin 2> /dev/null)"
assert_eq "origin once: on the commit that origin has" "$(git --git-dir "$T.origin.git" rev-parse main)" "$(git -C "$(dir_of 5)" rev-parse HEAD 2> /dev/null)"
git -C "$T" remote set-url origin "$(origin_of "$T")"
# spec-example: idd-all-rest / the git location variables
# Scenario: a git location variable stops the start
for var in none GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG GIT_CONFIG_COUNT; do
  new "git-env-$var" 5
  case "$var" in
    none) want=0; ( run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
    GIT_CONFIG_COUNT) want=0; ( export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=x.y GIT_CONFIG_VALUE_0=z; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
    GIT_WORK_TREE) want=3; ( export GIT_WORK_TREE="$T"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
    GIT_CONFIG) want=3; printf '[x]\n\ty = z\n' > "$S/some.cfg"; ( export GIT_CONFIG="$S/some.cfg"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;   # #674
    GIT_INDEX_FILE) want=3; ( export GIT_INDEX_FILE="$T/.git/index"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
    GIT_OBJECT_DIRECTORY|GIT_ALTERNATE_OBJECT_DIRECTORIES) want=3; ( export "$var=$T/.git/objects"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
    *) want=3; ( export "$var=$T/.git"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$? ;;
  esac
  assert_exit "git location variables ($var): start exits $want" "$want" "$rc"
  if [ "$want" = 3 ]; then
    assert_output_grep "git location variables ($var): its reason line names the variable" "$var is set in the environment" "$S/err"
    assert_true "git location variables ($var): no run state is written" '[ ! -e "$(state_file)" ]'
  fi
done
new git-location-both 5 9   # #674 verify r1: one answer names both kinds of variable
( export GIT_DIR="$T/.git" GIT_CONFIG="$S/some.cfg"; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$?
assert_eq "git location variables (GIT_DIR and GIT_CONFIG): start exits 3 and one line names both" "3|1" "$rc|$(grep -c 'GIT_DIR is set in the environment.*GIT_CONFIG is set in the environment' "$S/err")"
assert_true "git location variables (GIT_DIR and GIT_CONFIG): no run state is written" '[ ! -e "$(state_file)" ]'
( export GIT_CONFIG=; run start --path PR --review no ) > /dev/null 2> "$S/err"; rc=$?
assert_eq "git location variables (GIT_CONFIG, the empty string): start exits 3 and names it, and no run state is written" "3|1|no" "$rc|$(grep -c 'GIT_CONFIG is set in the environment' "$S/err")|$([ -e "$(state_file)" ] && echo yes || echo no)"
( export GIT_DIR="$T/.git" GIT_WORK_TREE="$T" GIT_INDEX_FILE="$T/.git/index" GIT_COMMON_DIR="$T/.git" GIT_OBJECT_DIRECTORY="$T/.git/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$T/.git/objects" GIT_CONFIG="$S/some.cfg"; run start --path PR --review no ) > /dev/null 2> "$S/err"
assert_grep "git location variables (all seven): the line is not cut before it says what to do" "then start again" "$(cat "$S/err")"

# spec-example: idd-all-rest / origin names the repository of the run
for row in "https://github.com/o/r.git 0" "git@github.com:O/R 0" "https://github.com/o/other.git 3" "push 3"; do
  set -- $row
  new "origin-names-$2-$(printf '%s' "$1" | tr -c 'a-zA-Z0-9' '-')" 5
  if [ "$1" = push ]; then
    git -C "$T" remote set-url origin https://github.com/o/r.git; git -C "$T" remote set-url --push origin https://github.com/o/other.git
  else
    git -C "$T" remote set-url origin "$1"
  fi
  run start --path PR --review no > /dev/null 2> "$S/err"; rc=$?
  assert_exit "origin names the repository ($1): start exits $2" "$2" "$rc"
  if [ "$2" = 3 ]; then
    assert_output_grep "origin names the repository ($1): its reason line names the URL" "https://github.com/o/other.git is not github.com/o/r" "$S/err"
    assert_true "origin names the repository ($1): no run state is written" '[ ! -e "$(state_file)" ]'
  fi
done

# spec-example: idd-all-rest / a start whose output cannot be written keeps the run as it was
new start-out-closed 5 9
begin; K=$(run_token); cp "$(state_file)" "$S/before.json"
rq start --cwd "$T" --repo "$REPO" --path PR --review no --take-over >&- 2> "$S/err"; rc=$?
assert_exit "start output closed: start --take-over exits 3" 3 "$rc"
assert_output_grep "start output closed: its reason says the output of start could not be written" "the output of start could not be written" "$S/err"
require "start output closed: the run state is as it was" cmp -s "$S/before.json" "$(state_file)"
run where --token "$K" > /dev/null 2>&1; rc=$?
assert_true "start output closed: where with the token of the start before is not refused for it" '[ "$rc" != 4 ]'

# spec-example: idd-all-rest / the stop-mode record is not written into the working tree
new stop-log-inside 5
IDD_STOP_LOG="$T/log.jsonl" rq start --cwd "$T" --repo "$REPO" --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "stop-mode record: IDD_STOP_LOG below the working tree: start exits 3" 3 "$rc"
assert_output_grep "stop-mode record: and its reason line names IDD_STOP_LOG" "IDD_STOP_LOG names a file below this working tree" "$S/err"
assert_true "stop-mode record: and no run state is written" '[ ! -e "$(state_file)" ]'
new stop-log-relative 5
IDD_STOP_LOG="log.jsonl" rq start --cwd "$T" --repo "$REPO" --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "stop-mode record: a relative IDD_STOP_LOG: start exits 3" 3 "$rc"
assert_output_grep "stop-mode record: and its reason line names IDD_STOP_LOG" "IDD_STOP_LOG" "$S/err"
assert_true "stop-mode record: and no run state is written" '[ ! -e "$(state_file)" ]'
new stop-log-case 5
TCASE=$(python3 -c 'import os,sys; t=sys.argv[1]; print(os.path.join(os.path.dirname(t), os.path.basename(t).swapcase()))' "$T")
if [ "$TCASE" != "$T" ] && [ -d "$TCASE" ]; then
  IDD_STOP_LOG="$TCASE/log.jsonl" rq start --cwd "$T" --repo "$REPO" --path PR --review no > /dev/null 2> "$S/err"; rc=$?
  assert_exit "stop-mode record: IDD_STOP_LOG below the working tree in other letter case: start exits 3" 3 "$rc"
  assert_output_grep "stop-mode record: and its reason line names IDD_STOP_LOG" "IDD_STOP_LOG" "$S/err"
  assert_true "stop-mode record: and no run state is written" '[ ! -e "$(state_file)" ]'
else
  echo "  - SKIP stop-mode record in other letter case: this file system tells letter case apart"
fi
new stop-log-default 5
env -u IDD_STOP_LOG HOME="$T" python3 "$RQ" start --cwd "$T" --repo "$REPO" --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "stop-mode record: the default file below the working tree (HOME is it): start exits 3" 3 "$rc"
assert_output_grep "stop-mode record: and its reason line names the default file" "stop-mode-runs.jsonl" "$S/err"
assert_true "stop-mode record: and no run state is written" '[ ! -e "$(state_file)" ]'
new stop-log-outside 5
IDD_STOP_LOG="$S/log.jsonl" rq start --cwd "$T" --repo "$REPO" --path PR --review no > /dev/null 2>&1; rc=$?
assert_exit "stop-mode record: IDD_STOP_LOG outside the working tree: start exits 0" 0 "$rc"

new default-bad 5
printf -- '--evil\n' > "$G/default-branch"
run start --path PR --review no > /dev/null 2> "$S/err"; assert_exit "default branch: a name that is not a branch name exits 3" 3 "$?"
assert_file_absent "default branch: and no run state file exists" "$(state_file)"

# spec-example: idd-all-rest / an account without write access cannot start a run
new no-write 5:author=alice
: > "$G/perm-alice.403"
run start --path PR --review no > /dev/null 2> "$S/err"; rc=$?
assert_exit "no write access: start exits 3" 3 "$rc"
assert_output_grep "no write access: its reason says rest mode needs an account with write access" "needs an account with write access" "$S/err"
assert_file_absent "no write access: no run state file exists" "$(state_file)"
new branches-unreadable 5 9
run start --path PR --review no > /dev/null 2>&1; rm -rf "$T/.git"
run next > /dev/null 2> "$S/err"; assert_exit "next: git that cannot list the local branches exits 3" 3 "$?"
assert_eq "next: with one reason line" "1" "$(wc -l < "$S/err" | tr -d ' ')"

# ── block: the-lock-of-a-run (serial) ──
# a command holds the lock for 2 to 4 s, and the test must act within them
echo "── the lock of a run ──"
# spec-example: idd-all-rest / two sessions at the same run
# Scenario: a second command waits for the first
new lock-next 5 9
run start --path PR --review no > /dev/null 2>&1
IDD_REST_SLEEP_AFTER_MAKE=4 run next > "$S/first.out" 2>&1 &
FIRST=$!
for i in $(seq 1 100); do [ -d "$(dir_of 5)/.git" ] && break; sleep 0.1; done   # the first next made the directory and still holds the lock
( IDD_REST_LOCK_WAIT=20 run next > "$S/second.out" 2> /dev/null ) & SECOND=$!
sleep 0.5; printf 'mine\n' > "$(dir_of 5)/notes.txt"   # before the second next can go past the lock
wait "$FIRST"; wait "$SECOND"; OUT=$(cat "$S/second.out")
assert_eq "lock (next and next): the second prints #5 in flight" "5|true" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget in_flight)"
assert_eq "lock (next and next): notes.txt in the directory of #5 is still there" "mine" "$(cat "$(dir_of 5)/notes.txt" 2>/dev/null)"
new lock-record 5 9
begin
IDD_REST_SLEEP_AFTER_READ=2 run record --issue 5 --reason x > /dev/null 2>&1 &
FIRST=$!; sleep 0.5
IDD_REST_LOCK_WAIT=20 run start --path PR --review yes --take-over > /dev/null 2>&1
wait "$FIRST"
assert_eq "lock (record and start --review yes): the run state has review on" "true" "$(python3 -c 'import json,sys; print(str(json.load(open(sys.argv[1]))["review"]).lower())' "$(state_file)")"
new lock-held 5 9
run start --path PR --review no > /dev/null 2>&1; cp "$(state_file)" "$S/before.json"
python3 -c 'import fcntl,sys,time; f=open(sys.argv[1],"a"); fcntl.flock(f, fcntl.LOCK_EX); time.sleep(4)' "$T/.claude/.idd/state/idd-all-rest.lock" &
HOLD=$!; sleep 0.5
IDD_REST_LOCK_WAIT=1 run next > /dev/null 2> "$S/err"; rc=$?
wait "$HOLD"
assert_exit "lock (held longer than the wait): next exits 4" 4 "$rc"
assert_output_grep "lock (held longer than the wait): its reason says another rest command is going on" "another rest command for this run is going on" "$S/err"
require "lock (held longer than the wait): the run state is unchanged" cmp -s "$S/before.json" "$(state_file)"

# ── block: record-and-the-token ──
echo "── record and the token ──"
new record-done 5 9
begin; D=$(dir_of 5); pushed
FIRST=$(run record --issue 5 --reason x 2> /dev/null)
OUT=$(run record --issue 5 --reason y 2> /dev/null); assert_exit "record: called again for the issue recorded last, with its token, it exits 0" 0 "$?"
assert_eq "record: and prints what it recorded" "$FIRST" "$OUT"
rq record --cwd "$T" --repo "$REPO" --issue 5 --token "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "record: called again with another token, it exits 4" 4 "$?"
rq record --cwd "$T" --repo "$REPO" --issue 5 --token wrong > /dev/null 2>&1; assert_exit "record: a token that is not of the form start prints is a usage error (exit 2)" 2 "$?"
run next > /dev/null 2>&1
run record --issue 5 > /dev/null 2>&1; assert_exit "record: once the next issue is handed out, #5 is refused (exit 1)" 1 "$?"
new record-no-token 5 9
begin
rq record --cwd "$T" --repo "$REPO" --issue 5 > /dev/null 2>&1; assert_exit "record: without a token it is a usage error (exit 2)" 2 "$?"

# ── block: the-run-state ──
echo "── the run state ──"
new state-no-reason 5
mkdir -p "$T/.claude/.idd/state"
python3 - "$(state_file)" <<'PY'
import json, sys, time
s = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
json.dump({"version": 7, "repo": "o/r", "path": "PR", "default": "main", "origin": sys.argv[1][:-len("/.claude/.idd/state/idd-all-rest.json")] + ".origin/o/r.git", "review": False, "started_at": s, "updated_at": s, "stop": None,
           "token_digest": __import__("hashlib").sha256(b"00112233445566778899aabb").hexdigest(),
           "attempts": [{"issue": 5, "outcome": "stopped", "handed_at": s, "recorded_at": s}]}, open(sys.argv[1], "w"))
PY
run start --path PR --review no > "$S/start.out" 2>&1; rc=$?
assert_exit "state: an attempt without a reason is not used: start stops (exit 3)" 3 "$rc"
assert_output_grep "state: and start says so" "cannot be used" "$S/start.out"
new state-bad-time 5
write_state 1 '[]'
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["started_at"]="yesterday\nFORGED"; json.dump(s, open(p,"w"))' "$(state_file)"
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "state: a start time that is not a time is not used" "cannot be used" "$S/start.out"
refute_output_grep "state: and is not printed" "FORGED" "$S/start.out"
new state-bad-kept 5
write_state 1 '[{"issue": 5, "outcome": "stopped", "reason": "x", "left": "kept", "dir": "/x/rest-5", "why": [5]}]'
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "state: a reason for keeping a directory that is not text is not used" "cannot be used" "$S/start.out"
new state-bad-path 5
write_state 1 '[{"issue": 5, "outcome": "stopped", "reason": "x", "dir": "/x/rest\u0007-5", "made": true}]'
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "state: a directory whose path cannot be printed as it is is not used" "cannot be used" "$S/start.out"
new state-bad-dir 5
write_state 1 '[{"issue": 5, "outcome": null, "reason": "", "dir": "rest-5"}]'
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "state: a directory that is not an absolute path is not used" "cannot be used" "$S/start.out"

for field in path default review token_digest; do
  new "state-no-$field" 5
  write_state 1 '[{"issue": 5, "outcome": "stopped", "reason": "x"}]'
  python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); del s[sys.argv[2]]; json.dump(s, open(p,"w"))' "$(state_file)" "$field"
  run start --path PR --review no > "$S/start.out" 2>&1
  assert_output_grep "state: a state without a stored $field is not used" "cannot be used" "$S/start.out"
done
new state-other-path 5
write_state 1 '[{"issue": 5, "outcome": "stopped", "reason": "x"}]'
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["path"]="sideways"; json.dump(s, open(p,"w"))' "$(state_file)"
run start --path PR --review no > "$S/start.out" 2>&1
assert_output_grep "state: a state of a run on a path that is neither is not used" "cannot be used" "$S/start.out"
# spec-example: idd-all-rest / a state that cannot be used
new unusable-now 5
mkdir -p "$T/.claude/.idd/state"; printf '{"review": tr' > "$(state_file)"
run start --path PR --review no > /dev/null 2> "$S/err"; assert_exit "unusable state: text that is not JSON, written now, stops start (exit 3)" 3 "$?"
assert_output_grep "unusable state: the reason names the file" "idd-all-rest.json" "$S/err"
assert_eq "unusable state: and the file is unchanged" '{"review": tr' "$(cat "$(state_file)")"
new unusable-v5 5
write_state 1 '[{"issue": 5, "outcome": null, "reason": "", "token": "t"}]'
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["version"]=6; s["review"]=True; s.pop("origin"); json.dump(s, open(p,"w"))' "$(state_file)"
BEFORE=$(cat "$(state_file)")
run start --path PR --review no > /dev/null 2> "$S/err"; assert_exit "unusable state: a state of the previous version, an hour old, stops start (exit 3)" 3 "$?"
assert_eq "unusable state: and the file is unchanged" "$BEFORE" "$(cat "$(state_file)")"
new unusable-old 5
mkdir -p "$T/.claude/.idd/state"; printf '{"review": tr' > "$(state_file)"; age "$(state_file)" 25
run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "unusable state: the same text written 25 hours ago is replaced by a new run (exit 0)" 0 "$?"
assert_output_grep "unusable state: and start says that it replaced a file it could not use" "cannot be used" "$S/start.out"
for hours in 1 25; do
  new "state-link-$hours" 5
  write_state "$hours" '[]'; mv "$(state_file)" "$S/real.json"; ln -s "$S/real.json" "$(state_file)"
  python3 -c 'import os,sys,time; t=time.time()-float(sys.argv[2])*3600; os.utime(sys.argv[1], (t, t), follow_symlinks=False)' "$(state_file)" "$hours"
  REAL=$(cat "$S/real.json")
  run start --path PR --review no > "$S/start.out" 2>&1; rc=$?
  if [ "$hours" = 1 ]; then
    assert_exit "a state file that is a link, 1 hour old: start exits 3" 3 "$rc"
    assert_output_grep "a state file that is a link, 1 hour old: and names the file" "idd-all-rest.json" "$S/start.out"
    assert_true "a state file that is a link, 1 hour old: the link is unchanged" '[ -L "$(state_file)" ]'
  else
    assert_exit "a state file that is a link, 25 hours old: start exits 0" 0 "$rc"
    assert_true "a state file that is a link, 25 hours old: the link is replaced by a file" '[ -f "$(state_file)" ] && [ ! -L "$(state_file)" ]'
  fi
  assert_eq "a state file that is a link ($hours h): the file it pointed at is unchanged" "$REAL" "$(cat "$S/real.json")"
done

# spec-example: idd-all-rest / a run that was never reported is not forgotten
forgotten_row made 'mkdir -p "$T/.claude/worktrees/rest-5"; printf "x\n" > "$T/.claude/worktrees/rest-5/a.txt"' \
  '[{"issue": 5, "outcome": "stopped", "reason": "x", "dir": "@T@/.claude/worktrees/rest-5", "made": true, "left": "left"}]'
assert_grep "forgotten (stopped, made): before the list it names the directory, as it is" "    its directory: $T/.claude/worktrees/rest-5" "$OLD"
assert_grep "forgotten (stopped, made): and the outcome of that issue" "stopped" "$OLD"
forgotten_row half 'mkdir -p "$T/.claude/worktrees/rest-5"; printf "half\n" > "$T/.claude/worktrees/rest-5/partial.txt"' \
  '[{"issue": 5, "outcome": null, "reason": "", "dir": "@T@/.claude/worktrees/rest-5", "made": false}]'
assert_grep "forgotten (in flight, not made): it names the folder at the place" "$T/.claude/worktrees/rest-5" "$OLD"
forgotten_row tmp 'mkdir -p "$T/.claude/worktrees/.rest-5-abc"' \
  '[{"issue": 5, "outcome": null, "reason": "", "dir": "@T@/.claude/worktrees/rest-5", "made": false, "tmps": ["@T@/.claude/worktrees/.rest-5-abc"]}]'
assert_grep "forgotten (a temporary folder recorded): it names the temporary folder" "$T/.claude/worktrees/.rest-5-abc" "$OLD"
refute_grep "forgotten (a temporary folder recorded): and not the directory, at whose place nothing is" "rest-5$" "$OLD"
# ── block: the-review-flag ──
echo "── the review flag ──"
# spec-example: idd-all-rest / the review flag across a resumed run
for row in "yes yes yes no" "yes no yes yes" "no yes yes yes" "no no no no"; do
  set -- $row
  new "review-$1-$2" 5
  run start --path PR --review "$1" > /dev/null 2>&1
  run start --path PR --review "$2" --take-over > "$S/start.out" 2>&1; assert_exit "review $1 then $2: start --take-over exits 0" 0 "$?"
  assert_eq "review $1 then $2: next prints review $3" "$3" "$(run next | jget review)"
  assert_eq "review $1 then $2: start says the flag differs: $4" "$4" "$(grep -q 'review flag differs' "$S/start.out" && echo yes || echo no)"
done
# Scenario: the flag is printed for an issue in flight
new review-inflight 5
run start --path PR --review yes > /dev/null 2>&1; run next > /dev/null
assert_eq "review: an issue in flight carries the flag" "true|yes" "$(run next | jget in_flight)|$(run next | jget review)"
# spec-example: idd-all-rest / the close stage cannot be told that review is off
# the rest run (its review, the issue in flight) | where init runs | --rest-root | --review | exit | a run state for #5 exists there
for row in "yes 5 dir T no 64 no" "yes 5 dir T yes 0 yes" "no 5 dir T no 0 yes" "no 5 dir none no 4 no" "no 5 root none no 64 no" "yes 5 root none yes 64 no" "yes 9 root none no 0 yes" "none - root none no 0 yes" "none - root T no 64 no"; do
  set -- $row
  new "init-$1-$2-$3-$4-$5" 5 9
  if [ "$1" != none ]; then
    run start --path PR --review "$1" > /dev/null 2>&1
    [ "$2" = 9 ] && { issues 9; }   # only #9 is a candidate, so it is the one in flight
    run next > /dev/null 2>&1
  fi
  if [ "$3" = dir ]; then AT=$(dir_of 5); else AT="$T"; fi
  if [ "$4" = T ]; then RR="$T"; else RR=none; fi
  init "$5" "$AT" "$RR" > /dev/null 2> "$S/err"; rc=$?
  assert_exit "init: rest review $1, #$2 in flight, run in the $3, --rest-root $4, --review $5 exits $6" "$6" "$rc"
  assert_eq "init: and a run state for #5 exists there: $7" "$7" "$(runstate "$AT")"
  if [ "$4" = none ] && [ "$2" = 5 ] && [ "$3" = root ]; then
    assert_output_grep "init: with none and #5 in flight, the message names the directory of #5" "$(dir_of 5)" "$S/err"
  fi
done
new init-ways-out 5 9
run start --path PR --review yes > /dev/null 2>&1; run next > /dev/null 2>&1
init no > /dev/null 2> "$S/err"
assert_output_grep "init: its message names the other way out, ending the rest run" "end the rest run" "$S/err"
new init-stale 5
write_state 25 '[{"issue": 5, "outcome": null}]'
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); s["review"]=True; json.dump(s, open(p,"w"))' "$(state_file)"
init no "$T" none > /dev/null 2>&1; assert_exit "init: a rest state older than 24 hours changes nothing" 0 "$?"
new init-unreadable 5
mkdir -p "$T/.claude/.idd/state"; printf '{"review": tr' > "$(state_file)"
init no "$T" none > /dev/null 2>&1; assert_exit "init: a rest state that cannot be read changes nothing" 0 "$?"

# spec-example: idd-all-rest / init binds the issue to its directory
bind_row token ':' '' 0 T
bind_row other-token ':' '"" "$T" "$NO_TOKEN_YET"' 4 none
bind_row swapped 'mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null' '' 4 none   # the same URL as recorded: only the mark tells them apart
bind_row origin 'git -C "$D" remote set-url origin "$S/elsewhere.git"' '' 4 none
bind_row other-root 'git_tree "$S/U"; mkdir -p "$S/U/.claude/.idd/state"; cp "$(state_file)" "$S/U/.claude/.idd/state/"' '"" "$S/U"' 64 none   # U holds a copy of the run of T
bind_row none-after 'init no > /dev/null 2>&1' '"" none' 4 T

# spec-example: idd-all-rest / review added while an issue is in flight
for added in yes no; do
  new "review-added-$added" 5 9
  run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
  init no > /dev/null 2>&1; assert_exit "review added ($added): init records review off while the run has none" 0 "$?"
  run start --path PR --review "$added" --take-over > "$S/start.out" 2>&1
  [ "$added" = yes ] && assert_output_grep "review added (yes): start says a close stage that is already running is not stopped by it" "already running" "$S/start.out"
  OUT=$(crun); rc=$?
  [ "$added" = yes ] && assert_exit "review added (yes): the close stage stops (exit 3)" 3 "$rc"
  assert_eq "review added ($added): the reason is the review flag of the rest run: $added" "$added" \
    "$(printf '%s' "$OUT" | jget reason | grep -q 'the rest run has --review' && echo yes || echo no)"
done
# Scenario: a rest run state that cannot be read stops the close stage
new review-state-unreadable 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; init no > /dev/null 2>&1
printf '{"review": tr' > "$(state_file)"
OUT=$(crun); assert_exit "review: a rest state that cannot be read stops the close stage given the token (exit 3)" 3 "$?"
assert_grep "review: and the reason says the state of the rest run cannot be used (r17 #3)" "is there but cannot be used" "$(printf '%s' "$OUT" | jget reason)"
OUT=$(python3 "$CS" run --cwd "$(dir_of 5)" --repo "$REPO" --issue 5 2> /dev/null); assert_exit "review: without a token it stops too (exit 3)" 3 "$?"
assert_grep "review: and the reason says the same (r17 #3)" "is there but cannot be used" "$(printf '%s' "$OUT" | jget reason)"
assert_true "review: and the run of #5 is still there (nothing was removed)" '[ -f "$(dir_of 5)/.claude/.idd/state/idd-all-run-5.json" ]'
# spec-example: idd-all-rest / a run that is gone stops the close stage of a rest issue
for gone in no resumed replaced; do
  new "run-gone-$gone" 5 9
  run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; init no > /dev/null 2>&1
  case "$gone" in
    resumed) run start --path PR --review yes --take-over > /dev/null 2>&1; run report > /dev/null 2>&1 ;;
    replaced) run report > /dev/null 2>&1; issues 9; run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1 ;;
  esac
  OUT=$(crun); rc=$?
  if [ "$gone" = no ]; then
    refute_grep "run gone (no): the close stage does not give that reason" "cannot be found" "$(printf '%s' "$OUT" | jget reason)"
  else
    assert_exit "run gone ($gone): the close stage stops (exit 3)" 3 "$rc"
    assert_grep "run gone ($gone): and its reason says the rest run of the issue cannot be found" "cannot be found" "$(printf '%s' "$OUT" | jget reason)"
  fi
done
# spec-example: idd-all-rest / the close stage of a session that was taken over (the rows that stop before the merge
# are here; the two that need a pull request ready to merge are in the close-stage suite)
new taken-over-cs 5 9
begin; init no > /dev/null 2>&1; K=$(run_token)
OUT=$(crun); refute_grep "close stage (with the token of the run): gives no reason of the other rows" "token" "$(printf '%s' "$OUT" | jget reason)"
OUT=$(python3 "$CS" run --cwd "$(dir_of 5)" --repo "$REPO" --issue 5 2> /dev/null); rc=$?
assert_exit "close stage (without --rest-token): exits 3" 3 "$rc"
assert_grep "close stage (without --rest-token): its reason says no token of the rest run was given" "no token of the rest run was given" "$(printf '%s' "$OUT" | jget reason)"
run start --path PR --review no --take-over > /dev/null 2>&1
OUT=$(crun "$K"); rc=$?
assert_exit "close stage (with the token of a start that was taken over): exits 3" 3 "$rc"
assert_grep "close stage (with the token of a start that was taken over): another session has taken the rest run over" "another session has taken the rest run over" "$(printf '%s' "$OUT" | jget reason)"
# spec-example: idd-all-rest / every command of a run takes its token
new token-table 5 9
begin; D=$(dir_of 5); cp "$(state_file)" "$S/before.json"
CMDS=$(python3 - "$RQ" <<'TABLE_PY'
import runpy, sys
g = runpy.run_path(sys.argv[1], run_name="probe")
print(" ".join(sorted(g["COMMANDS"])) + "|" + " ".join(g["NO_TOKEN"]))
TABLE_PY
)
EXEMPT=${CMDS#*|}
assert_eq "token table: the commands of rest-queue.py that take no token are args, list, start and dirs" "args list start dirs" "$EXEMPT"
for sub in ${CMDS%%|*}; do
  case " $EXEMPT " in *" $sub "*) continue ;; esac
  case "$sub" in
    next|where|report|here) args=() ;;
    record) args=(--issue 5 --reason x) ;;
    recheck) args=(--issue 5) ;;
    stop) args=(--reason x) ;;
    *) assert_true "token table: the command $sub has a row in this table" false; continue ;;
  esac
  if [ "$sub" = here ]; then
    here_in "$D" 5 "$NO_TOKEN_YET" > /dev/null 2>&1; rc=$?
    (cd "$D" && python3 "$RQ" here --cwd "$D" --repo "$REPO" --issue 5) > /dev/null 2>&1; rc2=$?
  else
    rq "$sub" --cwd "$T" --repo "$REPO" ${args[@]+"${args[@]}"} --token "$NO_TOKEN_YET" > /dev/null 2>&1; rc=$?
    rq "$sub" --cwd "$T" --repo "$REPO" ${args[@]+"${args[@]}"} > /dev/null 2>&1; rc2=$?
  fi
  assert_exit "token table: $sub with a token that is not the run's exits 4" 4 "$rc"
  assert_exit "token table: $sub without a token is a usage error" 2 "$rc2"
  require "token table: the run state is as it was after $sub" cmp -s "$S/before.json" "$(state_file)"
done
init no "" "$T" "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "token table: close-stage.py init with a rest root and a token that is not the run's exits 4" 4 "$?"
assert_eq "token table: and writes no run state" "no" "$(runstate)"
python3 "$CS" init --cwd "$D" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch b --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$T" > /dev/null 2>&1
assert_exit "token table: close-stage.py init with a rest root and no --rest-token, at the place of #5, exits 4 (the place comes first)" 4 "$?"
require "token table: the run state is as it was after close-stage.py init" cmp -s "$S/before.json" "$(state_file)"
CSCMDS=$(python3 - "$CS" <<'TABLE_PY'
import runpy, sys
g = runpy.run_path(sys.argv[1], run_name="probe")
print(" ".join(sorted(g["HANDLERS"])) + "|" + " ".join(g["REST_TOKEN"]))
TABLE_PY
)
assert_eq "token table: the commands of close-stage.py that take the token of a rest run are init, run, reset, gate, next and settle-merge" "init run reset gate next settle-merge" "${CSCMDS#*|}"
python3 "$CS" settle-merge --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "token table: close-stage.py settle-merge in the directory of #5 with a token that is not the run's exits 4" 4 "$?"
python3 "$CS" reset --cwd "$D" --issue 5 --rest-token "$NO_TOKEN_YET" > /dev/null 2>&1; assert_exit "token table: close-stage.py reset in the directory of #5 with a token that is not the run's exits 4" 4 "$?"
python3 "$CS" reset --cwd "$D" --issue 5 > /dev/null 2>&1; assert_exit "token table: and without one" 4 "$?"
for sub in ${CSCMDS%%|*}; do   # every other one is known not to read a rest run's state as its own (rest-review reads it and takes no token; handover refuses an issue of a rest run, idd-clone suite; approval-line reads a report on GitHub and prints one line)
  case "$sub" in init|run|rest-review|reset|gate|next|settle-merge|push|pr-check|place|confirm-close|delete-branch|handover|approval-line) ;; *) assert_true "token table: close-stage.py $sub is in neither list" false ;; esac
done
# spec-example: idd-all-rest / a session that was taken over writes nothing for its issue
new displaced-writes 5 9
begin; init no > /dev/null 2>&1; K=$(run_token); D=$(dir_of 5); SD="$D/.claude/.idd/state"
printf '{"status": "stopped", "reason": "earlier"}\n' > "$SD/idd-all-result-5.json"
cp "$SD/idd-all-run-5.json" "$S/run-before.json"; cp "$SD/idd-all-result-5.json" "$S/result-before.json"
run start --path PR --review no --take-over > /dev/null 2>&1
python3 "$CS" reset --cwd "$D" --issue 5 --rest-token "$K" > /dev/null 2> "$S/err"; assert_exit "taken over: reset with the earlier token exits 4" 4 "$?"
python3 "$CS" reset --cwd "$D" --issue 5 > /dev/null 2>&1; assert_exit "taken over: reset without a token exits 4" 4 "$?"
OUT=$(crun "$K"); rc=$?
assert_exit "taken over: run with the earlier token exits 3" 3 "$rc"
assert_grep "taken over: and says another session has taken the rest run over" "another session has taken the rest run over" "$(printf '%s' "$OUT" | jget reason)"
require "taken over: the run state of #5 is as it was" cmp -s "$S/run-before.json" "$SD/idd-all-run-5.json"
require "taken over: the result file of #5 is as it was" cmp -s "$S/result-before.json" "$SD/idd-all-result-5.json"
python3 "$CS" reset --cwd "$D" --issue 5 --rest-token "$(run_token)" > /dev/null 2>&1; assert_exit "taken over: reset with the token of the run exits 0" 0 "$?"

# ── block: a-session-that-was-taken-over (rows) ──
# spec-example: idd-all-rest / a session that was taken over writes nothing, whatever became of the run
for row in "holds goes" "taken refused" "recorded refused" "stopped refused" "reported refused" "replaced refused" "notjson refused" "idle goes"; do
  this_row || continue
  set -- $row; what=$1; want=$2
  row_setup "taken-table-$what" "$what"
  for c in next where record stop report here init reset gate run place; do
    restore "taken-table-$what"; [ "$c" != run ] || unconfirmed_merge; before=$(fp)
    with_k "$c" > "$S/out" 2> "$S/err"; rc=$?
    if [ "$want" = refused ]; then
      assert_true "taken over ($what): $c with the earlier token exits with a code other than 0" '[ "$rc" != 0 ]'
      assert_eq "taken over ($what): and $c changes nothing" "$before" "$(fp)"
    else
      refute_grep_re "taken over ($what): $c with the token of the run is not refused for it" "$REFUSED_RE" "$(cat "$S/out" "$S/err")"
      case "$c" in   # the commands whose outcome needs nothing from GitHub: they are done, not only not refused (r17 #11)
        here|place|reset|next|where|stop|init) assert_exit "taken over ($what): $c with the token of the run exits 0" 0 "$rc" ;;
      esac
      [ "$c" != reset ] || assert_true "taken over ($what): reset with the token of the run removes the result of #5" '[ ! -e "$SD/idd-all-result-5.json" ]'
      case "$c" in   # #670: the commands that need GitHub are done too, with the answers of the fake gh
        record) assert_eq "taken over ($what): record with the token of the run exits 0 and records #5 as stopped (#670)" "0|stopped|x" "$rc|$(attempt 5 outcome)|$(attempt 5 reason)" ;;
        report) assert_eq "taken over ($what): report with the token of the run exits 0 and removes the run state (#670)" "0|gone" "$rc|$([ -e "$(state_file)" ] && echo there || echo gone)" ;;
        gate) assert_eq "taken over ($what): gate with the token of the run exits 0, judges the report clean and records that round: one round, of the commit and the report it was given (#670)" "0|clean|101|1:$SHA40:101:clean" \
                "$rc|$(jfield "$SD/idd-all-gate-5.json" status)|$(jfield "$SD/idd-all-gate-5.json" comment_id)|$(rounds_of_5)" ;;
        run) assert_eq "taken over ($what): run with the token of the run exits 0 and records the merge it settled: pull request 9, at the verified commit, with the merge commit GitHub reports (#670)" "0|merged|9|$SHA40|$MERGE40" \
               "$rc|$(jfield "$SD/idd-all-result-5.json" status)|$(jfield "$SD/idd-all-result-5.json" pr)|$(jfield "$SD/idd-all-result-5.json" verified_sha)|$(jfield "$SD/idd-all-result-5.json" merge_sha)"
             assert_true "taken over ($what): and run asked GitHub for pull request 9 (#670)" '[ "$(asked_pr 9)" -ge 1 ]' ;;
      esac
    fi
  done
done
rows_end
# ── block: a-run-that-names-the-issue (rows) ──
# spec-example: idd-all-rest / a run that names the issue goes on in a directory a run left
for row in "holds refused" "heldrecorded refused" "heldsub refused" "ended goes" "replaced goes" "idle refused" "notjson refused"; do
  this_row || continue
  set -- $row; what=$1; want=$2
  row_setup "named-table-$what" "$what"
  WD="$D"; [ "$what" = heldsub ] && WD="$D/src"
  for c in init reset gate run place; do
    restore "named-table-$what"; before=$(fp)
    without "$c" > "$S/out" 2> "$S/err"; rc=$?
    if [ "$want" = refused ]; then
      assert_true "named run ($what): $c without a token exits with a code other than 0" '[ "$rc" != 0 ]'
      assert_eq "named run ($what): and $c changes nothing" "$before" "$(fp)"
    else
      refute_grep_re "named run ($what): $c without a token is not refused for a token" "$REFUSED_RE" "$(cat "$S/out" "$S/err")"
      case "$c" in init|place|reset|gate) assert_exit "named run ($what): $c exits 0" 0 "$rc" ;; esac   # done, not only not refused (r17 #11, #681)
    fi
  done
  if [ "$want" = goes ]; then   # run after init, as /idd-all #5 runs them: past the place and the review, at its own first guardrail (#681)
    restore "named-table-$what"; without init > /dev/null 2>&1
    assert_grep "named run ($what): run after init stops at a guardrail of its own, not for the rest run" "the close stage runs only where it can write" "$(without run 2> /dev/null | jget reason)"
  fi
done
rows_end
# ── block: a-run-that-names-the-issue-2 ──
# spec-example: idd-all-rest / the lock of the run that made the directory cannot be opened
row_setup "init-no-lock" holds
rm -f "$T/.claude/.idd/state/idd-all-rest.lock"; mkdir "$T/.claude/.idd/state/idd-all-rest.lock"; before=$(fp)
init no "$D" none > /dev/null 2> "$S/err"; rc=$?
assert_eq "init without a token, the lock cannot be opened: exits 4, says to end the invocation, and changes nothing (#681)" "4|1|same" "$rc|$(grep -c 'end this invocation' "$S/err")|$([ "$(fp)" = "$before" ] && echo same)"
init no "$D" "$T" "$(run_token)" > /dev/null 2> "$S/err"; rc=$?
assert_eq "init with the token of the run, the lock cannot be opened: exits 3, and changes nothing (#681)" "3|same" "$rc|$([ "$(fp)" = "$before" ] && echo same)"

row_setup "init-no-lock-replaced" replaced   # the run there now never handed #5 out: the directory is not that run's
rm -f "$T/.claude/.idd/state/idd-all-rest.lock"; mkdir "$T/.claude/.idd/state/idd-all-rest.lock"; before=$(fp)
init no "$D" none > /dev/null 2> "$S/err"; rc=$?
assert_eq "init without a token, the lock cannot be opened and the run there did not hand #5 out: exits 3, and changes nothing (#681)" "3|same" "$rc|$([ "$(fp)" = "$before" ] && echo same)"

# settle-merge where the lock cannot be opened: it decides as init does (#668, verify round 3)
for who in none old own; do
  row_setup "settle-no-lock-$who" "$([ "$who" = old ] && echo taken || echo holds)"
  case "$who" in none) A=() ;; old) A=(--rest-token "$K") ;; own) A=(--rest-token "$(run_token)") ;; esac
  rm -f "$T/.claude/.idd/state/idd-all-rest.lock"; mkdir "$T/.claude/.idd/state/idd-all-rest.lock"; before=$(fp)
  python3 "$CS" settle-merge --cwd "$D" --repo "$REPO" --issue 5 ${A[@]+"${A[@]}"} > /dev/null 2>&1; rc=$?
  assert_eq "settle-merge ($who token), the lock cannot be opened: refused with 4, or 3 for the session that holds the run; nothing changes" "$([ "$who" = own ] && echo 3 || echo 4)|same" "$rc|$([ "$(fp)" = "$before" ] && echo same)"
done
# a file where the state folder should be: the run is not known to have ended (#669, verify round 3)
for c in init reset gate run place; do
  row_setup "state-is-a-file-$c" holds; WD="$D"; mv "$T/.claude/.idd/state" "$T/.claude/.idd/state-was"; printf 'x' > "$T/.claude/.idd/state"
  find "$D" -path '*/.claude/.idd/state/*' -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; shasum < "$f"; done > "$S/d-before"
  without "$c" > /dev/null 2>&1; rc=$?
  find "$D" -path '*/.claude/.idd/state/*' -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; shasum < "$f"; done > "$S/d-after"
  assert_true "a file is where the state folder of the run should be: $c without a token is refused and changes nothing (#669)" '[ "$rc" != 0 ] && cmp -s "$S/d-before" "$S/d-after"'
done
# ── block: the-review-flag-2 ──

# spec-example: idd-all-rest / another spelling of the directory of an issue is the same directory
for how in claude tree data; do
  row_setup "spelt-taken-$how" taken
  DV=$(spelt "$how")
  if [ -z "$DV" ]; then echo "  - SKIP another spelling ($how): this system cannot spell the directory of #5 so"; continue; fi
  for c in init reset gate run; do
    restore "spelt-taken-$how"; before=$(fp)
    case "$c" in
      init) init no "$DV" "$T" "$K" ;;
      reset) python3 "$CS" reset --cwd "$DV" --issue 5 --finish yes --rest-token "$K" ;;
      gate) python3 "$CS" gate --cwd "$DV" --repo "$REPO" --issue 5 --sha "$SHA40" --write-answer yes --rest-token "$K" ;;
      run) python3 "$CS" run --cwd "$DV" --repo "$REPO" --issue 5 --rest-token "$K" ;;
    esac > "$S/out" 2> "$S/err"; rc=$?
    assert_true "another spelling ($how), taken over: $c with the earlier token exits with a code other than 0" '[ "$rc" != 0 ]'
    assert_eq "another spelling ($how), taken over: and $c changes nothing" "$before" "$(fp)"
  done
  row_setup "spelt-held-$how" holds
  for c in init reset; do
    restore "spelt-held-$how"; before=$(fp)
    case "$c" in
      init) init no "$DV" none ;;
      reset) python3 "$CS" reset --cwd "$DV" --issue 5 --finish yes ;;
    esac > "$S/out" 2> "$S/err"; rc=$?
    assert_true "another spelling ($how), a named run while the run holds #5: $c without a token exits with a code other than 0" '[ "$rc" != 0 ]'
    assert_eq "another spelling ($how), a named run while the run holds #5: and $c changes nothing" "$before" "$(fp)"
  done
done
# the place alone in another spelling: a clone without the mark put at the place of #5, asked without a token
new spelt-place 5 9; begin; D=$(dir_of 5)
mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null
DV=$(printf '%s' "$D" | sed 's#/\.claude/worktrees/#/.CLAUDE/worktrees/#')
if [ -d "$DV" ] && [ "$DV" != "$D" ]; then
  python3 "$CS" place --cwd "$DV" --issue 5 > /dev/null 2>&1
  assert_exit "the place in another spelling, a clone without the mark, no token: place exits 4" 4 "$?"
else
  echo "  - SKIP the place in another spelling: this file system tells letter case apart"
fi
# init looks at the place first: in the directory of #5, a call that is wrong in another way gets 4, not a usage error
row_setup "init-place-first" taken
restore "init-place-first"; before=$(fp)
python3 "$CS" init --cwd "$D" --repo "" --issue 5 --path PR --requested-path PR --interaction unattended --branch idd/5-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token none > /dev/null 2>&1
assert_exit "init at the place of #5, taken over, with an empty --repo and no token: exits 4" 4 "$?"
assert_eq "init at the place of #5: and changes nothing" "$before" "$(fp)"
python3 "$CS" init --cwd "$D" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch idd/5-x --default main --review no --in-chain no --stop none --merged-branch delete --rest-root none --rest-token "$K" > /dev/null 2>&1
assert_exit "init at the place of #5, taken over, with the earlier token and the rest root lost: exits 4" 4 "$?"
assert_eq "init at the place of #5: and changes nothing" "$before" "$(fp)"

# ── block: init-and-a-take-over (serial) ──
# init waits 3 s after its place check, and the take-over must happen within them
# init checks the token again under the lock it writes under: a take-over between its place check and its write
new init-race 5 9
begin; K=$(run_token)
IDD_REST_SLEEP_AFTER_PLACE=3 init no "$(dir_of 5)" "$T" "$K" > /dev/null 2> "$S/err" & P=$!
sleep 1; run start --path PR --review no --take-over > /dev/null 2>&1
wait "$P"; assert_exit "init: a take-over between its place check and its write: init exits 4" 4 "$?"
assert_eq "init: and writes no run state" "no" "$(runstate)"
# ── block: the-review-flag-3 ──
# init with none does not read the run of the issue that an earlier init recorded at --cwd: a record at T that names T
# (written by hand) does not make T the place of #5
new init-none-record 5 9
begin; mkdir -p "$T/.claude/.idd/state"
printf '{"repo": "o/r", "issue": 5, "path": "PR", "requested_path": "PR", "interaction": "unattended", "branch": "b", "default": "main", "review": false, "in_chain": false, "rest_root": "%s", "verify_stop": null, "rounds": [], "attempts": [], "last_gate": null, "merged_branch": "delete", "created_at": "%s", "run_id": "0123456789abcdef"}\n' "$T" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$T/.claude/.idd/state/idd-all-run-5.json"
cp "$T/.claude/.idd/state/idd-all-run-5.json" "$S/rec-before.json"
init no "$T" none > /dev/null 2>&1; assert_exit "init none at T, a record there naming T, #5 in flight in its directory: exits 4 (the record names a rest root, T is no directory of an issue)" 4 "$?"
require "init none at T: the record there is as it was" cmp -s "$S/rec-before.json" "$T/.claude/.idd/state/idd-all-run-5.json"

# spec-example: idd-all-rest / the decision table, every combination
python3 - "$PLUGIN/scripts/lib" > "$S/decide.out" 2>&1 <<'DECIDE_PY'
import itertools, sys
sys.path.insert(0, sys.argv[1])
import reststate
def table(rest, record, token, run, attempt, held, here, issue):   # the table of the spec, row by row
    if not rest:
        return "refused" if (token or record) else "goes on"          # rows 1 and 2
    if not run or not attempt:
        return "refused" if token else "goes on"                       # row 3
    if not held or not here or issue != "same":
        return "refused"                                               # rows 4, 5 and 6
    return "goes on"                                                   # row 7
bad = n = 0
for rest, record, token, run, attempt, held, here in itertools.product([False, True], repeat=7):
    for issue in ("same", "another", "not known"):
        n += 1
        got = reststate.decide(rest, record, token, run, {"issue": 5} if attempt else None, held, here,
                               5 if attempt else None, {"same": 5, "another": 9, "not known": None}[issue])
        want = table(rest, record, token, run, attempt, held, here, issue)
        if ("goes on" if got == "" else "refused") != want:
            bad += 1
            print("MISMATCH", rest, record, token, run, attempt, held, here, issue, repr(got))
print(n, bad)
DECIDE_PY
assert_eq "decision table: each of the 384 combinations is decided as the first row that holds says" "384 0" "$(tail -1 "$S/decide.out")"

# spec-example: idd-all-rest / a directory that is no longer where and what the run made
new nolonger-moved 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
run start --path PR --review no --take-over > /dev/null 2>&1
mv "$D" "$S/moved"; ls -A "$S/moved/.claude/.idd/state" > "$S/before.txt"
python3 "$CS" reset --cwd "$S/moved" --issue 5 --finish yes --rest-token "$K" > /dev/null 2>&1
assert_exit "no longer the hand-out (moved, taken over): reset with the earlier token exits 4" 4 "$?"
assert_eq "no longer the hand-out (moved, taken over): and removes nothing" "$(cat "$S/before.txt")" "$(ls -A "$S/moved/.claude/.idd/state")"
new nolonger-swapped 5 9; begin; D=$(dir_of 5)
mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null; mkdir -p "$D/.claude/.idd/state"; printf '{}\n' > "$D/.claude/.idd/state/idd-all-run-5.json"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$(run_token)" > /dev/null 2>&1
assert_exit "no longer the hand-out (another clone at the place): reset with the token of the run exits 4" 4 "$?"
assert_eq "no longer the hand-out (another clone at the place): and removes nothing" "{}" "$(cat "$D/.claude/.idd/state/idd-all-run-5.json" 2> /dev/null)"
new nolonger-place 5 9; begin; D=$(dir_of 5)
python3 "$CS" place --cwd "$D" --issue 9 > /dev/null 2>&1; assert_exit "place --issue 9 in the directory of #5 exits 4" 4 "$?"
python3 "$CS" place --cwd "$D" > /dev/null 2>&1; assert_exit "place without --issue in the directory of #5 exits 4" 4 "$?"
python3 "$CS" place --cwd "$T" > /dev/null 2>&1; assert_exit "place without --issue in T exits 0" 0 "$?"
# spec: one decision — a clone moved after it was handed out is still its run's (the session that holds the run)
new moved-holder 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
mv "$D" "$S/moved"; ls -A "$S/moved/.claude/.idd/state" > "$S/before.txt"
python3 "$CS" reset --cwd "$S/moved" --issue 5 --finish yes --rest-token "$K" > /dev/null 2>&1
assert_exit "a moved clone, the token of the run: reset exits 4" 4 "$?"
assert_eq "a moved clone, the token of the run: and removes nothing" "$(cat "$S/before.txt")" "$(ls -A "$S/moved/.claude/.idd/state")"
# the mark alone (no place, no record, no token): a clone of a live run moved elsewhere is still that run's
new moved-mark-only 5 9; begin; D=$(dir_of 5)
mv "$D" "$S/moved"
python3 "$CS" place --cwd "$S/moved" --issue 5 > /dev/null 2>&1
assert_exit "a moved clone, no record, no token: place exits 4 (its mark names the run)" 4 "$?"
python3 "$CS" place --cwd "$S/moved/.git" --issue 5 > /dev/null 2>&1
assert_exit "and so from a folder inside it" 4 "$?"
# the writers of the close stage decide by the one function, and judge ownership in no other way
CSRC="$PLUGIN/scripts/close-stage.py"
assert_eq "one decision: the close stage calls no other judgment of ownership" "" \
  "$(grep -nE 'reststate\.(owns|held|run_of|bound)\(|def (place_of|made_at|run_there)\(' "$CSRC")"
assert_grep "one decision: displaced_in is reststate.may_write" "return reststate.may_write(" "$(cat "$CSRC")"
assert_eq "one decision: here and where judge the hand-out by reststate.is_handout" "2" "$(grep -c 'if not reststate.is_handout(flight, d):' "$PLUGIN/scripts/rest-queue.py")"

# spec-example: idd-all-rest / a clone that would push elsewhere is not handed out
new push-elsewhere 5
printf '[includeIf "gitdir:%s/.claude/worktrees/"]\n\tpath = %s\n' "$T" "$S/clone.cfg" > "$S/gitconfig"
printf '[remote "origin"]\n\tpushurl = /elsewhere/x/y.git\n' > "$S/clone.cfg"
run start --path PR --review no > /dev/null 2>&1
GIT_CONFIG_GLOBAL="$S/gitconfig" run next > "$S/out" 2> "$S/err"; rc=$?
assert_exit "a clone that would push elsewhere: next exits 3" 3 "$rc"
assert_output_grep "a clone that would push elsewhere: its reason names the push URL" "/elsewhere/x/y.git" "$S/err"
assert_eq "a clone that would push elsewhere: nothing is handed out" "" "$(jget next < "$S/out" 2> /dev/null | grep -v '<missing>')"

# spec-example: idd-all-rest / the session a merge was answered to closes it
new answered 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
python3 - "$D/.claude/.idd/state" "$K" "$PLUGIN/scripts/lib" <<'ANSWER_PY'
import json, os, sys
sys.path.insert(0, sys.argv[3]); import reststate
sd, k = sys.argv[1], sys.argv[2]
rid = json.load(open(os.path.join(sd, "idd-all-run-5.json")))["run_id"]
json.dump({"status": "merged", "pr": 9, "merge_sha": "b" * 40, "verified_sha": "a" * 40, "run_id": rid,
           "answered_to": reststate.digest(k), "interaction": "unattended"}, open(os.path.join(sd, "idd-all-result-5.json"), "w"))
ANSWER_PY
OUT=$(python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$K" 2> /dev/null)
assert_eq "a merge answered to K: run with K answers merged, closes true" "merged|true" "$(printf '%s' "$OUT" | jget status)|$(printf '%s' "$OUT" | jget closes)"
run start --path PR --review no --take-over > /dev/null 2>&1
OUT=$(python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$(run_token)" 2> /dev/null)
assert_eq "a merge answered to K: run with the new token answers merged, closes false" "merged|false" "$(printf '%s' "$OUT" | jget status)|$(printf '%s' "$OUT" | jget closes)"

# spec-example: idd-all-rest / the session that took the run over takes the close of one that stopped
SRES="$D/.claude/.idd/state/idd-all-result-5.json"; L=$(run_token)
printf 'CLOSED\n' > "$G/state-5"; cp "$SRES" "$S/res-before"; OUT=$(settle_at --rest-token "$L"); rc=$?
assert_eq "settle-merge with the new token, #5 closed: merged, closes false, claim other, and the result is as it was" "0|merged|false|other|same" "$rc|$(printf '%s' "$OUT" | jget status)|$(printf '%s' "$OUT" | jget closes)|$(printf '%s' "$OUT" | jget claim)|$(sres_same)"
rm "$G/state-5"   # #5 is open from here on: the state in which the close can be handed over
OUT=$(settle_at --rest-token "$K"); rc=$?
assert_eq "settle-merge with the earlier token: exits 4, and the result is as it was" "4|same" "$rc|$(sres_same)"
OUT=$(settle_at); rc=$?
assert_eq "settle-merge without a token while the run goes on: exits 4, and the result is as it was" "4|same" "$rc|$(sres_same)"
RST="$(state_file)"; cp "$RST" "$S/run-before"
for how in "stop|the rest run was stopped" "record|recorded the issue"; do   # #761: as push, which refuses both
  python3 - "$RST" "${how%%|*}" <<'OVER_PY'
import json, sys
p, how = sys.argv[1:]; r = json.load(open(p))
if how == "stop": r["stop"] = {"reason": "a person stopped it", "at": "2026-11-25T00:00:00Z"}
else: next(a for a in r["attempts"] if a["issue"] == 5)["outcome"] = "stopped"
json.dump(r, open(p, "w"))
OVER_PY
  OUT=$(settle_at --rest-token "$L"); rc=$?
  assert_eq "settle-merge, the run over for #5 (${how%%|*}): unsettled, and the result is as it was" "3|unsettled|same" "$rc|$(printf '%s' "$OUT" | jget status)|$(sres_same)"
  assert_grep_re "… and the reason says why, and how the issue is closed" "${how##*|}.*/idd-close #5" "$(printf '%s' "$OUT" | jget reason)"
  cp "$S/run-before" "$RST"
done
OUT=$(settle_at --rest-token "$L"); rc=$?
assert_eq "settle-merge with the new token, #5 open: merged, closes true, claim mine" "0|merged|true|mine" "$rc|$(printf '%s' "$OUT" | jget status)|$(printf '%s' "$OUT" | jget closes)|$(printf '%s' "$OUT" | jget claim)"
assert_eq "and the result says whose the close is now, and whose it was" "$(python3 -c 'import sys; sys.path.insert(0,sys.argv[1]); import reststate; print(reststate.digest(sys.argv[2])+"|"+reststate.digest(sys.argv[3]))' "$PLUGIN/scripts/lib" "$L" "$K")" "$(jfield "$SRES" answered_to)|$(jfield "$SRES" taken_from)"
OUT=$(python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$L" 2> /dev/null)
assert_eq "and run with the new token then answers merged, closes true" "merged|true" "$(printf '%s' "$OUT" | jget status)|$(printf '%s' "$OUT" | jget closes)"
# spec-example: idd-all-rest / the session that took the run over closes the merge from the start of the pipeline
# the whole way back: claim written, close not begun, the first session gone; the new one runs the block of Step 0.7 (#668)
new take-over-close 5 9; begin; init no > /dev/null 2>&1; K=$(run_token); D=$(dir_of 5); SRES="$D/.claude/.idd/state/idd-all-result-5.json"
python3 -c 'import json,sys; sys.path.insert(0,sys.argv[3]); import reststate; json.dump({"status":"merged","pr":9,"merge_sha":"b"*40,"repo":sys.argv[4],"issue":5,"answered_to":reststate.digest(sys.argv[2])},open(sys.argv[1],"w"))' "$SRES" "$K" "$PLUGIN/scripts/lib" "$REPO"
run start --path PR --review no --take-over > /dev/null 2>&1
BLOCK07=$(awk '/^#### Step 0.7:/{f=1} f&&/^```bash/{g=1; next} g&&/^```/{exit} g' "$SKILL")
OUT=$(cd "$D" && env FAKE_GH_DIR="$G" CLAUDE_PLUGIN_ROOT="$PLUGIN" N=5 CWD="$D" GITHUB_REPO="$REPO" \
  PATH_AXIS=PR REQUESTED_PATH=PR INTERACTION=unattended BRANCH=idd/5-x REVIEW_YN=no IN_CHAIN_YN=no STOP_MODE=none MERGED_BRANCH=delete REST_ROOT="$T" TOKEN="$(run_token)" \
  bash -c "$BLOCK07" 2>&1); rc=$?
assert_eq "after a take-over the block of Step 0.7 settles the merge and hands its close to this session: exits 10, closes true" "10|true" "$rc|$(printf '%s\n' "$OUT" | sed -n 's/^Step 0.7 settle-merge (exit 0): //p' | jget closes)"
echo CLOSED > "$G/state-5"   # /idd-close has run: the session that took over confirms the close with the result it was given
python3 -c 'import json,sys; json.dump([{"html_url":"u","login":"tester","created_at":"2099-01-01T00:00:00Z","body":"## Closing Summary\n\ndone"}],open(sys.argv[1],"w"))' "$G/comments-5.json"
python3 -c 'import json,sys; p=sys.argv[1]; r=json.load(open(p)); r["done_at"]="2026-12-16T00:00:00Z"; json.dump(r,open(p,"w"))' "$SRES"
OUT=$(python3 "$CS" confirm-close --cwd "$D" --repo "$REPO" --issue 5 2> /dev/null); rc=$?
assert_eq "and after /idd-close the close is confirmed from the result it took over" "0|closed" "$rc|$(printf '%s' "$OUT" | jget status)"
assert_true "and the fake GitHub was asked for no merge by settle-merge or by run" '! grep -q "\"merge\"" "$G/calls.log"'
assert_grep "skill: step 4 goes by the exit code of the whole block of Step 0.7, and sends 10 to the close" '區塊以 10 結束是先前的 session 已經合併，直接到 5c.1 結案' "$(cat "$SKILL")"
assert_grep "skill: 5c.1 does not hand a take-over that failed back to the session that stopped" 'merged, but its close could not be taken over' "$(cat "$SKILL")"
assert_grep "skill: 5c.1 says that closes true from settle-merge goes on to the close, as closes true from run does" '就照 `true` 做 5c.2 到 5c.4' "$(cat "$SKILL")"
assert_grep "skill: 5c.1 settles a claim of another session in rest mode, with the branch setting of this call (#668)" 'settle-merge --cwd "$CWD" --repo "$GITHUB_REPO" --issue "$N" --merged-branch "$MERGED_BRANCH" --rest-token "$TOKEN"' "$(cat "$SKILL")"

# spec-example: idd-all-rest / a clean-up that cannot hold the lock of the issue removes nothing
new lockfolder 5 9; begin; D=$(dir_of 5); init no > /dev/null 2>&1
rm -f "$D/.claude/.idd/state/idd-all-run-5.lock"; mkdir "$D/.claude/.idd/state/idd-all-run-5.lock"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$(run_token)" > /dev/null 2>&1
assert_exit "a clean-up that cannot hold the lock of the issue: reset exits 3" 3 "$?"
assert_true "a clean-up that cannot hold the lock of the issue: the run state of #5 is still there" '[ -f "$D/.claude/.idd/state/idd-all-run-5.json" ]'

# spec-example: idd-all-rest / a folder at the place that is not the clone the run made
new place-other-run 5 9; begin; D=$(dir_of 5)
mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null
printf '{"mark": "%s", "root": "%s", "issue": 5}\n' "$(printf 'f%.0s' $(seq 1 32))" "$S/an-ended-tree" > "$D/.git/idd-rest-mark"
python3 "$CS" place --cwd "$D" --issue 5 > /dev/null 2>&1
assert_exit "a clone of a run of another tree at the place of #5: place without a token exits 4" 4 "$?"
new place-copy 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
cp -R "$D" "$S/copy"; mv "$D" "$S/orig"; mv "$S/copy" "$D"; ls -A "$D/.claude/.idd/state" > "$S/before.txt"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$K" > /dev/null 2>&1
assert_exit "a full copy of the directory of #5 put back at its place: reset with the token of the run exits 4" 4 "$?"
assert_eq "a full copy put back: and removes nothing" "$(cat "$S/before.txt")" "$(ls -A "$D/.claude/.idd/state")"

# spec-example: idd-all-rest / the volume has another device number
# spectra-scenario: idd-all-rest / The computer is restarted while an issue is in flight / the volume has another device number
# A restart cannot be tested here: the number in the state is changed instead, which is the same difference.
new device-changed 5 9; begin; K=$(run_token); D=$(dir_of 5)
assert_eq "what next records of the folder is its device and inode, two numbers, as earlier versions wrote it" \
  "$(python3 -c 'import os,sys; s=os.stat(sys.argv[1]); print(f"[{s.st_dev},{s.st_ino}]")' "$D")" "$(attempt 5 ident)"
other_device
OUT=$(run where 2> "$S/err"); assert_eq "another device number: where prints the directory (#933)" "0|$D" "$?|$OUT"
here "$D" 5 > /dev/null; assert_exit "another device number: here exits 0" 0 "$?"
init no > /dev/null 2>&1; assert_exit "another device number: init with the token of the run exits 0" 0 "$?"
python3 "$CS" place --cwd "$D" --issue 5 > /dev/null 2>&1; assert_exit "another device number: a command without a token is still refused" 4 "$?"
run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
refute_grep "another device number: the report does not call the clone something else" "not the clone the run made" "$(cat "$S/report.out")"
new device-changed-copy 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1; other_device
cp -R "$D" "$S/copy"; mv "$D" "$S/orig"; mv "$S/copy" "$D"; ls -A "$D/.claude/.idd/state" > "$S/before.txt"
run where > /dev/null 2> "$S/err"; assert_exit "another device number and a full copy at the place: where exits 1" 1 "$?"
assert_output_grep "another device number and a full copy at the place: and says why" "it is not the folder the run recorded" "$S/err"
here "$D" 5 > /dev/null; assert_exit "another device number and a full copy at the place: here exits 1" 1 "$?"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$K" > /dev/null 2>&1
assert_exit "another device number and a full copy at the place: reset exits 4" 4 "$?"
assert_eq "another device number and a full copy at the place: and removes nothing" "$(cat "$S/before.txt")" "$(ls -A "$D/.claude/.idd/state")"
new device-changed-replaced 5 9; begin; D=$(dir_of 5); other_device
mv "$D" "$S/orig"; git clone -q "$(origin_of "$T")" "$D" 2> /dev/null
run where > /dev/null 2>&1; assert_exit "another device number and another clone at the place: where exits 1" 1 "$?"
new device-changed-unfinished 5 9; begin; D=$(dir_of 5); unmade; printf 'keep\n' > "$D/keep.txt"; other_device
assert_eq "another device number, a next ended after the move: next takes the folder up" "5|keep" "$(run next 2> /dev/null | jget next)|$(cat "$D/keep.txt" 2> /dev/null)"
new device-changed-unfinished-copy 5 9; begin; D=$(dir_of 5); unmade; other_device; cp -R "$D" "$S/copy"; mv "$D" "$S/orig"; mv "$S/copy" "$D"
assert_eq "another device number, a next ended after the move, and a full copy at the place: next does not take it up" "9" "$(run next 2> /dev/null | jget next)"
# a folder of another volume put at the place (a mount) can have the recorded inode number: os.stat is replaced to say so
new device-of-its-own 5 9; begin; D=$(dir_of 5)
assert_eq "the recorded inode on another volume than the working tree of the run: not the folder; on the same volume: it is" "False True" \
  "$(python3 - "$PLUGIN/scripts/lib" "$(state_file)" "$D" <<'MOUNT_PY'
import json, os, sys
sys.path.insert(0, sys.argv[1])
import reststate
attempt, d, real = json.load(open(sys.argv[2]))["attempts"][0], sys.argv[3], os.stat
def with_devices(at_place, elsewhere):   # what os.stat says of the folder at the place, and of every other path
    def stat(path, *args, **kwargs):
        s = tuple(real(path, *args, **kwargs))
        return os.stat_result(s[:2] + ((at_place if path == d else elsewhere),) + s[3:])
    os.stat = stat
    try:
        return reststate.is_handout(attempt, d)
    finally:
        os.stat = real
old = attempt["ident"][0]
print(with_devices(old + 7, old + 1), with_devices(old + 1, old + 1))
MOUNT_PY
)"

# spec-example: idd-all-rest / a clone that would push elsewhere only at its place is not handed out
new push-at-place 5
printf '[includeIf "gitdir:%s/.claude/worktrees/rest-5/"]\n\tpath = %s\n' "$T" "$S/clone.cfg" > "$S/gitconfig"
printf '[remote "origin"]\n\tpushurl = /elsewhere/x/y.git\n' > "$S/clone.cfg"
run start --path PR --review no > /dev/null 2>&1
GIT_CONFIG_GLOBAL="$S/gitconfig" run next > "$S/out" 2> "$S/err"; rc=$?
assert_exit "a push URL only at the place: next exits 3" 3 "$rc"
assert_output_grep "a push URL only at the place: its reason names the push URL" "/elsewhere/x/y.git" "$S/err"
assert_true "a push URL only at the place: the issue is not marked as made" 'case "$(attempt 5 made)" in true|True) false ;; *) true ;; esac'

# spec-example: idd-all-rest / the report names a folder at the place that is not the clone
new report-replaced 5
begin; D=$(dir_of 5); mv "$D" "$S/away"; mkdir -p "$D"; printf 'x\n' > "$D/other.txt"; run report > "$S/report.out" 2>&1
assert_true "report (a folder at the place that is not the clone): the line below #5 says so" 'grep -A1 -x "  #5" "$S/report.out" | tail -1 | grep -F "$D" | grep -qF "not the clone the run made"'

# spec-example: idd-all-rest / the close of a merge is claimed once
new claim-once 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
python3 - "$PLUGIN/scripts" "$D" "$K" "$REPO" > "$S/claim.out" 2>&1 <<'CLAIM_PY'
import importlib.util, json, os, sys
scripts, d, k, repo = sys.argv[1:5]
sys.path.insert(0, os.path.join(scripts, "lib"))
spec = importlib.util.spec_from_file_location("cs", os.path.join(scripts, "close-stage.py")); cs = importlib.util.module_from_spec(spec); spec.loader.exec_module(cs)
import reststate
rp = cs.result_path(d, 5)
other = "1" * 24
def run(prior):
    if prior is None:
        os.unlink(rp) if os.path.exists(rp) else None
    else:
        json.dump(prior, open(rp, "w"))
    before = open(rp).read() if os.path.exists(rp) else None
    res = {"status": "merged", "pr": 9, "answered_to": reststate.digest(k), "closes": True, "claim": "mine"}   # as cmd_run gives it
    cs.write_final(d, 5, res, cs.lock_root_of(d, 5), k)
    after = json.load(open(rp))
    return res, before, after
res, before, after = run({"status": "merged", "pr": 9, "answered_to": reststate.digest(other)})
print("taken", res["closes"], after.get("answered_to") == reststate.digest(other), res.get("claim"))
res, before, after = run({"status": "merge-unconfirmed", "merge_attempted": True, "pr": 9})
print("pending", res["closes"], after.get("answered_to") == reststate.digest(k), after.get("status"), res.get("claim"))
real = cs.write_result
def failing(*a, **k2):
    raise OSError("disk full")
cs.write_result = failing
json.dump({"status": "merge-unconfirmed", "merge_attempted": True, "pr": 9}, open(rp, "w"))
res = {"status": "merged", "pr": 9, "answered_to": reststate.digest(k), "closes": True}
cs.write_final(d, 5, res, cs.lock_root_of(d, 5), k)
print("unwritten", res["closes"], res.get("result_file", "").startswith("not written"), json.load(open(rp)).get("status"), res.get("claim"))
import contextlib, io
real_em = cs.earlier_merge
cs.earlier_merge = lambda *a, **k2: ("merged", {"status": "merged", "pr": 9})   # a merge run finds on GitHub
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    rc = cs.cmd_run(["--cwd", d, "--repo", repo, "--issue", "5", "--rest-token", k])
out = json.loads(buf.getvalue().strip().splitlines()[-1])
print("found-unwritten", rc, out.get("status"), out.get("closes"), json.load(open(rp)).get("status"), out.get("claim"))
cs.earlier_merge = real_em
cs.write_result = real
CLAIM_PY
assert_eq "the close of a merge is claimed once: a merged result answered to another session stays, closes false" "taken False True other" "$(grep '^taken' "$S/claim.out")"
assert_eq "the close of a merge is claimed once: over a pending result the merge is written, closes true" "pending True True merged mine" "$(grep '^pending' "$S/claim.out")"
# spec-example: idd-all-rest / the close of a merge that could not be written
assert_eq "a merge run finds whose claim could not be written: merged, closes false, and the result is as it was" "found-unwritten 0 merged False merge-unconfirmed unwritten" "$(grep '^found-unwritten' "$S/claim.out")"
assert_eq "the close of a merge that could not be written: closes false, and the pending result is as it was" "unwritten False True merge-unconfirmed unwritten" "$(grep '^unwritten' "$S/claim.out")"

# spec-example: idd-all-rest / the clean-up keeps the merge another session closes
new keep-for-closer 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
python3 -c 'import json,sys; sys.path.insert(0,sys.argv[3]); import reststate; json.dump({"status":"merged","pr":9,"answered_to":reststate.digest(sys.argv[2])},open(sys.argv[1],"w"))' "$D/.claude/.idd/state/idd-all-result-5.json" "$K" "$PLUGIN/scripts/lib"
run start --path PR --review no --take-over > /dev/null 2>&1
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$(run_token)" > /dev/null 2>&1
assert_true "the clean-up of the session a merge was not answered to: the result is still there" '[ -f "$D/.claude/.idd/state/idd-all-result-5.json" ]'
assert_true "the clean-up of the session a merge was not answered to: and so is the run of #5" '[ -f "$D/.claude/.idd/state/idd-all-run-5.json" ]'

# spec-example: idd-all-rest / the push of a rest issue checks and pushes in one command
push_setup push-ok
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push: nothing changed: exits 0 and origin has the branch" "0|yes" "$?|$(on_origin)"
push_setup push-url; git -C "$D" config remote.origin.pushurl "$S/elsewhere/o/x.git"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push: the pushurl changed after here: exits 4 (no longer bound) and origin does not have the branch" "4|no" "$?|$(on_origin)"
push_setup push-stored-elsewhere; git_fixture_init "$S/elsewhere/o/x.git" --bare; git -C "$D" config remote.origin.pushurl "$S/elsewhere/o/x.git"   # a repository a push would reach
python3 -c 'import json,sys; p=sys.argv[1]; s=json.load(open(p)); [a.update(push=sys.argv[2]) for a in s["attempts"] if a["issue"]==5]; json.dump(s,open(p,"w"))' "$(state_file)" "$S/elsewhere/o/x.git"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push: a push URL that matches what is recorded but does not name the repository: exits 3, origin does not have the branch" "3|no" "$?|$(on_origin)"
push_setup push-taken; run start --path PR --review no --take-over > /dev/null 2>&1
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push: the run taken over, the earlier token: exits 4 and origin does not have the branch" "4|no" "$?|$(on_origin)"
assert_grep "skill: Phase 5 pushes a rest issue with close-stage.py push" 'close-stage.py" push --cwd "$CWD" --repo "$GITHUB_REPO" --issue "$N" --branch "$BRANCH"' "$(cat "$SKILL")"
# spec-example: idd-all-rest / the push of a rest issue pushes only its branch and writes its pull request under the lock
push_setup push-other-branch; git -C "$D" branch other
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch other --rest-token "$K" > /dev/null 2>&1
assert_eq "push: a branch that is not the branch of #5: exits 64, and origin does not have it" "64|no" "$?|$(on_origin_ref refs/heads/other)"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/50-x --rest-token "$K" > /dev/null 2>&1
assert_exit "push: the branch of another issue whose number begins with 5: exits 64" 64 "$?"
# spectra-scenario: idd-all-rest / the branch of an issue whose title has no slug / the names push and init take
for b in idd/5 idd/5-; do   # idd/5: a title in Chinese (#935). idd/5-: the same title in a run that began before that
  new "push-bare$b" 5 9; begin; K=$(run_token); D=$(dir_of 5); git -C "$D" checkout -q -b "$b"; printf 'w\n' > "$D/w.txt"; git -C "$D" add w.txt; git -C "$D" -c user.email=t@example.test -c user.name=t commit -q -m "w (#5)"
  python3 "$CS" init --cwd "$D" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch "$b" --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$T" --rest-token "$K" > /dev/null 2> "$S/err"
  assert_eq "init: $b is a branch of #5: exits 0 and records it" "0|$b" "$?|$(jq -r .branch "$D/.claude/.idd/state/idd-all-run-5.json" 2> /dev/null)"
  printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"; : > "$G/calls.log"
  python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch "$b" --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > "$S/out" 2> "$S/err"
  assert_eq "push: $b: exits 0 and origin has it" "0|yes" "$?|$(on_origin_ref "refs/heads/$b")"
  assert_true "push: $b: the pull request is opened from that name" 'grep "\"pr\", \"create\"" "$G/calls.log" | grep -qF "\"--head\", \"$b\""'
done
push_setup init-name; rm -f "$D/.claude/.idd/state/idd-all-run-5.json"
for b in 'idd/5-修正' idd/50 other 'idd/5-x.lock'; do
  python3 "$CS" init --cwd "$D" --repo "$REPO" --issue 5 --path PR --requested-path PR --interaction unattended --branch "$b" --default main --review no --in-chain no --stop none --merged-branch delete --rest-root "$T" --rest-token "$K" > /dev/null 2> "$S/err"; RC=$?
  assert_eq "init: $b, which push would refuse at the end, is refused before the work: exits 64 and records nothing" "64|no" "$RC|$(runstate)"
  assert_output_grep "init: … and it says which names are taken" "is not the branch of issue #5 (idd/5 or idd/5-<words>)" "$S/err"
  python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch "$b" --rest-token "$K" > /dev/null 2>&1; assert_exit "push: $b: exits 64, the same rule" 64 "$?"
done
push_setup push-tags; git -C "$D" config push.followTags true; git -C "$D" -c user.email=t@example.test -c user.name=t tag -a -m t v-x
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push: push.followTags and an annotated tag on the branch: exits 0, origin has the branch and not the tag" "0|yes|no" "$?|$(on_origin)|$(on_origin_ref refs/tags/v-x)"
push_setup push-pr; printf 'the title (#5)\n' > "$S/title"; printf 'the body\n' > "$S/body"; : > "$G/calls.log"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > "$S/out" 2> "$S/err"
assert_eq "push with the pull request, none open: exits 0, origin has the branch, and it prints the URL" "0|yes|pr: https://github.com/o/r/pull/77" "$?|$(on_origin)|$(grep '^pr:' "$S/out")"
assert_true "push with the pull request, none open: gh pr create was asked for the head idd/5-x on main" 'grep "\"pr\", \"create\"" "$G/calls.log" | grep -F "\"--head\", \"idd/5-x\"" | grep -qF "\"--base\", \"main\""'
push_setup push-pr-open; printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"
printf '[{"url":"https://github.com/o/r/pull/12","isCrossRepository":false,"author":{"login":"tester"}}]\n' > "$G/prs-open.json"; : > "$G/calls.log"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > "$S/out" 2> "$S/err"
assert_eq "push with the pull request, one open of this account: exits 0 and prints its URL" "0|pr: https://github.com/o/r/pull/12" "$?|$(grep '^pr:' "$S/out")"
assert_true "push with the pull request, one open: its body is refreshed and none is opened" 'grep -q "\"pr\", \"edit\", \"https://github.com/o/r/pull/12\"" "$G/calls.log" && ! grep -q "\"pr\", \"create\"" "$G/calls.log"'
push_setup push-pr-taken; printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"; run start --path PR --review no --take-over > /dev/null 2>&1; : > "$G/calls.log"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > /dev/null 2>&1
assert_eq "push with the pull request, the run taken over, the earlier token: exits 4 and origin does not have the branch" "4|no" "$?|$(on_origin)"
assert_true "push with the pull request, taken over: no pull request is opened or changed" '! grep -qE "\"pr\", \"(create|edit)\"" "$G/calls.log"'
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$(run_token)" --base main --pr-title-file "$S/title" > /dev/null 2>&1
assert_exit "push: the title file without the body file: exits 64" 64 "$?"
# spec-example: idd-all-rest / the push of a rest issue takes the token and pushes no submodule
push_setup push-none
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token none > /dev/null 2>&1
assert_eq "push without a token (none): exits 4, and origin does not have the branch (r17 #4)" "4|no" "$?|$(on_origin)"
push_setup push-none-ended; run report > /dev/null 2>&1   # the run ended: no hand-out holds the directory any more
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token none > /dev/null 2>&1
assert_eq "push without a token after the run ended: exits 4, and origin does not have the branch (r17 #4)" "4|no" "$?|$(on_origin)"
push_setup push-omitted   # #669: the option left out is the same refusal as none, not a usage error
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x > /dev/null 2> "$S/err"
assert_eq "push with --rest-token left out: exits 4, and origin does not have the branch (#669)" "4|no" "$?|$(on_origin)"
assert_output_grep "push with --rest-token left out: says that no token was given" "none was given" "$S/err"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 > /dev/null 2>&1
assert_exit "push with --rest-token and --branch left out: still a usage error (64)" 64 "$?"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --rest-token none > /dev/null 2>&1
assert_exit "push without --branch is still a usage error: exits 64" 64 "$?"
# spec-example: idd-all-rest / the push of a rest issue needs the issue in flight in a run that goes on
push_setup push-recorded; run record --issue 5 --reason x > /dev/null 2>&1; cp "$(state_file)" "$S/state-before"; : > "$G/calls.log"
printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > /dev/null 2> "$S/err"
assert_eq "push of an issue the run recorded, with the token of the run: exits 3, and origin does not have the branch (#669)" "3|no" "$?|$(on_origin)"
assert_output_grep "push of an issue the run recorded: says the run does not have #5 in flight" "does not have #5 in flight" "$S/err"
assert_true "push of an issue the run recorded: no pull request is opened or changed, and the run state is as it was" '! grep -qE "\"pr\", \"(create|edit)\"" "$G/calls.log" && cmp -s "$S/state-before" "$(state_file)"'
push_setup push-stopped; run stop --reason x > /dev/null 2>&1; : > "$G/calls.log"; printf 'a title\n' > "$S/title"; printf 'a body\n' > "$S/body"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > /dev/null 2> "$S/err"
assert_eq "push of the issue in flight of a run that was stopped: exits 3, and origin does not have the branch (#669)" "3|no" "$?|$(on_origin)"
assert_output_grep "push in a run that was stopped: says the run was stopped" "the rest run was stopped" "$S/err"
assert_true "push in a run that was stopped: no pull request is opened or changed" '! grep -qE "\"pr\", \"(create|edit)\"" "$G/calls.log"'
push_setup push-recorded-stopped; run record --issue 5 --reason x > /dev/null 2>&1; run stop --reason x > /dev/null 2>&1; : > "$G/calls.log"
printf 'a title\n' > "$S/title"; printf 'a body\n' > "$S/body"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > /dev/null 2>&1
assert_eq "push of an issue the run recorded, in a run that was then stopped: exits 3, and origin does not have the branch (#669)" "3|no" "$?|$(on_origin)"
assert_true "push of an issue the run recorded, in a run that was then stopped: no pull request is opened or changed" '! grep -qE "\"pr\", \"(create|edit)\"" "$G/calls.log"'
# spec-example: idd-all-rest / a state folder that cannot be looked at is not a run that ended
if [ "$(id -u)" = 0 ]; then
  echo "  (skipped as root: a folder without search permission can still be searched — a state folder that cannot be looked at)"
else
  for NOPERM in .claude/.idd .claude/.idd/state; do   # the folder above the state folder, and that folder alone (#761)
    SAYS="cannot be looked at"; [ "$NOPERM" = .claude/.idd ] || SAYS="$SAYS|the lock of the rest run cannot be taken"   # the lock is a file in it
    for c in init reset gate run place "settle-merge" "init-K" "reset-K" "gate-K" "run-K" "settle-merge-K" "push-K"; do
      row_setup "noperm-${NOPERM##*/}-$c" holds; restore "noperm-${NOPERM##*/}-$c"; WD="$D"; case "$c" in run*|settle*) unconfirmed_merge ;; esac
      find "$D" -path '*/.claude/.idd/state/*' -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; shasum < "$f"; done > "$S/d-before"
      chmod 000 "$T/$NOPERM"
      case "$c" in
        init|reset|gate|run|place) without "$c" ;;
        init-K) init no "$D" "$T" "$K" ;;
        push*) TOK=(); [ "$c" = push ] || TOK=(--rest-token "$K"); python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x ${TOK[@]+"${TOK[@]}"} ;;
        *) sub=${c%-K}; TOK=(); [ "$c" = "$sub" ] || TOK=(--rest-token "$K"); REPO_ARG=(--repo "$REPO"); [ "$sub" != reset ] || REPO_ARG=()
           [ "$sub" != gate ] || REPO_ARG+=(--sha "$SHA40"); python3 "$CS" "$sub" --cwd "$D" --issue 5 ${REPO_ARG[@]+"${REPO_ARG[@]}"} ${TOK[@]+"${TOK[@]}"} ;;
      esac > "$S/out" 2> "$S/err"; rc=$?
      chmod 755 "$T/$NOPERM"
      find "$D" -path '*/.claude/.idd/state/*' -type f | LC_ALL=C sort | while IFS= read -r f; do printf '%s ' "$f"; shasum < "$f"; done > "$S/d-after"
      assert_true "$NOPERM of the run cannot be looked at: $c (-K: with the token) exits with a code other than 0 (#669)" '[ "$rc" != 0 ]'
      case "$c" in push-K|init-K) ;; *) assert_grep_re "$NOPERM of the run cannot be looked at: $c says so" "$SAYS" "$(cat "$S/out" "$S/err")" ;; esac
      assert_true "$NOPERM of the run cannot be looked at: $c changes nothing in the state folder of the directory of #5" 'cmp -s "$S/d-before" "$S/d-after"'
    done
  done
fi
assert_grep "skill: a merge whose claim could not be written is not handed to another session" '`claim` 是 `unwritten` 時傳 Phase 6 的那一行 `Stopped:`' "$(cat "$SKILL")"
assert_grep "skill: Phase 5c says what to do when the claim could not be written" 'merged, but the claim of its close could not be written: run close-stage.py run here again' "$(cat "$SKILL")"
# spec-example: idd-all-rest / a state that cannot be read, or a repository inside the directory
# (the state rows are the notjson row of the named run above)
push_setup push-nested; git clone -q "$(origin_of "$T")" "$D/fixture" 2> /dev/null
git -C "$D/fixture" checkout -q -b idd/5-x; printf 'n\n' > "$D/fixture/n.txt"; git -C "$D/fixture" add n.txt; git -C "$D/fixture" -c user.email=t@example.test -c user.name=t commit -q -m "nested (#5)"
python3 "$CS" push --cwd "$D/fixture" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push from a repository inside the directory of #5: exits 4, and origin does not have the branch (r17 #6)" "4|no" "$?|$(on_origin)"
push_setup push-submodule
git_fixture_init "$S/sub.git" --bare; git clone -q "$S/sub.git" "$S/subw" 2> /dev/null; printf 's\n' > "$S/subw/s.txt"; git -C "$S/subw" add s.txt
git -C "$S/subw" -c user.email=t@example.test -c user.name=t commit -q -m s; git -C "$S/subw" push -q origin HEAD 2> /dev/null
git -C "$D" config protocol.file.allow always
git -C "$D" -c protocol.file.allow=always submodule add -q "$S/sub.git" sub > /dev/null 2>&1
printf 'more\n' > "$D/sub/m.txt"; git -C "$D/sub" add m.txt; git -C "$D/sub" -c user.email=t@example.test -c user.name=t commit -q -m more
git -C "$D" add sub .gitmodules; git -C "$D" -c user.email=t@example.test -c user.name=t commit -q -m "sub (#5)"
git -C "$D" config push.recurseSubmodules on-demand; SUBHEAD=$(git -C "$D/sub" rev-parse HEAD)
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$K" > /dev/null 2>&1
assert_eq "push with push.recurseSubmodules on-demand: exits 0, origin has the branch, and the submodule's remote does not have its new commit (r17 #5)" "0|yes|no" \
  "$?|$(on_origin)|$(git --git-dir "$S/sub.git" cat-file -e "$SUBHEAD" 2> /dev/null && echo yes || echo no)"
assert_grep "skill: rest mode is taken from the token of a rest run, not from the path of the folder" 'if [ -n "${TOKEN:-}${REST_ROOT:-}" ]; then P5_REST=yes; else P5_REST=no; fi' "$(cat "$SKILL")"
refute_grep_re "skill: the path of a folder no longer sends a run that names the issue to the push of a rest issue" 'worktrees/rest-\[0-9\]\*\) P5_REST=yes' "$(cat "$SKILL")"
assert_grep "skill: a plain push in a folder a rest run made asks the place first" 'close-stage.py" place --cwd "$CWD" --issue "$N" > /dev/null' "$(cat "$SKILL")"
assert_grep "skill: the push of a rest issue writes its pull request under the lock" '--branch "$BRANCH" --rest-token "${TOKEN:-none}" "${PR_ARGS[@]}"' "$(cat "$SKILL")"
assert_grep "skill: record is given what settle-merge answered, not that the session that stopped closes the issue (#668)" '不寫成由停掉的 session 結案' "$(cat "$SKILL")"
assert_grep "skill: a merge left unconfirmed is settled by run without a token, also after the run ended" 'rest run 已經 report 結束也行' "$(cat "$SKILL")"

# spec-example: idd-all-rest / a clone that would read elsewhere only at its place is not handed out
new fetch-at-place 5
printf '[includeIf "gitdir:%s/.claude/worktrees/rest-5/"]\n\tpath = %s\n' "$T" "$S/clone.cfg" > "$S/gitconfig"
printf '[remote "origin"]\n\turl = https://u:sekret@github.com/%s.git\n\tpushurl = %s\n' "$REPO" "$(origin_of "$T")" > "$S/clone.cfg"
run start --path PR --review no > /dev/null 2>&1
GIT_CONFIG_GLOBAL="$S/gitconfig" run next > "$S/out" 2> "$S/err"; rc=$?
assert_exit "a fetch URL only at the place: next exits 3" 3 "$rc"
assert_output_grep "a fetch URL only at the place: its reason says the fetch URL is not the one the run cloned from" "fetch URL that is not the one the run cloned from" "$S/err"
assert_true "a fetch URL only at the place: the issue is not marked as made" 'case "$(attempt 5 made)" in true|True) false ;; *) true ;; esac'
refute_grep "a fetch URL only at the place: its reason shows the URL without its user part (r17 #10)" "sekret" "$(cat "$S/err" "$(state_file)")"

# spec-example: idd-all-rest / a next ended after the move takes up the folder it moved
new resume-at-place 5
printf '[includeIf "gitdir:%s/.claude/worktrees/rest-5/"]\n\tpath = %s\n' "$T" "$S/clone.cfg" > "$S/gitconfig"
printf '[remote "origin"]\n\tpushurl = /elsewhere/%s.git\n' "$REPO" > "$S/clone.cfg"   # names the repository: a push URL of its own at the place
run start --path PR --review no > /dev/null 2>&1; snap resume-at-place
GIT_CONFIG_GLOBAL="$S/gitconfig" IDD_REST_COUNT_STEPS="$S/steps" run next > /dev/null 2>&1; STEPS=$(cat "$S/steps"); FOUND=no
for k in $(seq 1 "$STEPS"); do
  restore resume-at-place
  GIT_CONFIG_GLOBAL="$S/gitconfig" IDD_REST_STOP_AFTER_STEP=$k run next > /dev/null 2>&1
  if [ -d "$(dir_of 5)/.git" ] && ! case "$(attempt 5 made)" in true|True) true ;; *) false ;; esac; then
    FOUND=yes; GIT_CONFIG_GLOBAL="$S/gitconfig" run next > "$S/out" 2> "$S/err"; rc=$?
    assert_eq "a next ended after the move (point $k), run again: exits 0, the issue is made, and its push URL is the one at the place (r17 #7)" "0|true|/elsewhere/$REPO.git" \
      "$rc|$(attempt 5 made | tr 'T' 't')|$(attempt 5 push)"
    break
  fi
done
assert_eq "a next ended after the move: such a point was found" "yes" "$FOUND"

# spec-example: idd-all-rest / GIT_CONFIG does not move the writes of the helpers
new git-config-env 5 9
git -C "$T" config user.name "Tester At T"; git -C "$T" config remote.origin.fetch "+refs/heads/main:refs/remotes/origin/main"
run start --path PR --review no > /dev/null 2>&1   # without GIT_CONFIG: start refuses it (#674); it is set afterwards
# verify r2 #2: after start, origin of T names another repository, so the URL next uses is the one the run stored
STORED=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["origin"])' "$(state_file)")
git -C "$T" remote set-url origin "$S/moved.git"; cp "$T/.git/config" "$S/t-config-before"
assert_true "GIT_CONFIG at the config of T: setup — origin of T is no longer the URL the run stored" '[ -n "$STORED" ] && [ "$(git -C "$T" remote get-url origin)" != "$STORED" ]'
OUT=$(GIT_CONFIG="$T/.git/config" run next 2> /dev/null); rc=$?
assert_eq "GIT_CONFIG at the config of T: next exits 0 and hands out #5 (verify r1 #1)" "0|5" "$rc|$(printf '%s' "$OUT" | jget next)"
assert_true "GIT_CONFIG at the config of T: the clone of #5 is there" '[ -d "$(dir_of 5)/.git" ]'
assert_true "GIT_CONFIG at the config of T: next leaves that file as it was (#667)" 'cmp -s "$S/t-config-before" "$T/.git/config"'
assert_eq "GIT_CONFIG at the config of T: the repository of the existing-work check has the URL of origin the run stored" "$STORED" "$(git --git-dir "$T/.claude/.idd/state/rest-check.git" config --get remote.origin.url 2>/dev/null)"
assert_eq "GIT_CONFIG at the config of T: the clone of #5 has user.name of T" "Tester At T" "$(git -C "$(dir_of 5)" config --get user.name 2>/dev/null)"
printf '[branch "x"]\n\tremote = origin\n' > "$S/elsewhere.cfg"; cp "$S/elsewhere.cfg" "$S/elsewhere-before"
git_fixture_init "$S/clone2"; CLONE2_CFG=$(git -C "$S/clone2" rev-parse --path-format=absolute --git-path config)
cp "$CLONE2_CFG" "$S/clone2-config-expected"   # #756: the config without the section is the config before it was added
git -C "$S/clone2" config branch.x.remote origin
GIT_CONFIG="$S/elsewhere.cfg" python3 - "$PLUGIN/scripts" "$S/clone2" <<'GHREAD_PY'
import os, sys
scripts, d = sys.argv[1:3]
sys.path.insert(0, os.path.join(scripts, "lib"))
import ghread   # the run_cmd of close-stage.py
rc, out, err = ghread.run_cmd([ghread.GIT, "-C", d, "config", "--remove-section", "branch.x"])
sys.exit(rc)
GHREAD_PY
assert_exit "GIT_CONFIG at another file: the git config write of the close stage succeeds" 0 "$?"
assert_true "GIT_CONFIG at another file: a git config write of the close stage leaves that file as it was" 'cmp -s "$S/elsewhere-before" "$S/elsewhere.cfg"'
# verify r4, #756: the config of the clone is again the file it was before the section was added, header included,
# however the header is spelt (a pattern for it missed one spelt with escapes)
assert_true "GIT_CONFIG at another file: and removes the section from the clone, header included" \
  'cmp -s "$S/clone2-config-expected" "$CLONE2_CFG"'
new git-config-read 5 9   # the read side (verify r1 #4): GIT_CONFIG names a file that has another user.name
git -C "$T" config user.name "Tester At T"
printf '[user]\n\tname = Someone Else\n' > "$S/other.cfg"; cp "$S/other.cfg" "$S/other-before"
run start --path PR --review no > /dev/null 2>&1   # without GIT_CONFIG (#674)
OUT=$(GIT_CONFIG="$S/other.cfg" run next 2> /dev/null); rc=$?
assert_eq "GIT_CONFIG at a file outside any repository: next exits 0 and hands out #5" "0|5" "$rc|$(printf '%s' "$OUT" | jget next)"
assert_eq "GIT_CONFIG at a file outside any repository: the clone of #5 has the user.name of T, not the one of that file" "Tester At T" "$(git -C "$(dir_of 5)" config --get user.name 2>/dev/null)"
assert_true "GIT_CONFIG at a file outside any repository: that file is as it was" 'cmp -s "$S/other-before" "$S/other.cfg"'

# spec-example: idd-all-rest / every process the helpers start goes without GIT_CONFIG
# Row 1 is checked at the end of this suite and of the close-stage suite (every start of the whole run); here: the
# watcher itself. A script named as a helper that starts processes in the ways the row forbids gets a BAD line for each.
new spawn-audit 5
mkdir -p "$S/fake"; cat > "$S/fake/rest-queue.py" <<'FAKE_PY'
import os, subprocess, sys
kind = sys.argv[1]
if kind == "none":
    subprocess.run(["true"], check=True)
elif kind == "inherited":
    subprocess.run(["true"], env=dict(os.environ), check=True)
elif kind == "system":
    sys.exit(os.system("true"))
elif kind == "spawn":
    pid = os.posix_spawnp("true", ["true"], dict(os.environ))
    sys.exit(os.waitpid(pid, 0)[1])
elif kind == "filtered":
    subprocess.run(["true"], env={k: v for k, v in os.environ.items() if k != "GIT_CONFIG"}, check=True)
elif kind == "half":   # #756: the disk takes half of the watcher's line
    real = os.write
    os.write = lambda fd, data: real(fd, data[: len(data) // 2])
    subprocess.run(["true"], env={k: v for k, v in os.environ.items() if k != "GIT_CONFIG"}, check=True)
elif kind == "show":   # the GIT_CONFIG the watcher gave this helper
    print(os.environ.get("GIT_CONFIG", ""))
elif kind == "start":   # the real one refuses a GIT_CONFIG it finds (#674)
    if "GIT_CONFIG" in os.environ:
        sys.exit("GIT_CONFIG was there before the first process")
    for _ in range(2):
        subprocess.run(["true"], env=dict(os.environ), check=True)
FAKE_PY
cp "$S/fake/rest-queue.py" "$S/fake/other.py"
assert_grep "the watcher: a start with no environment given is reported" "BAD rest-queue.py subprocess.Popen no environment given" "$(audit_case none rest-queue.py)"
assert_grep "the watcher: a start whose environment has GIT_CONFIG is reported" "BAD rest-queue.py subprocess.Popen the environment has GIT_CONFIG" "$(audit_case inherited rest-queue.py)"
assert_grep "the watcher: os.system is reported" "BAD rest-queue.py os.system" "$(audit_case system rest-queue.py)"
assert_grep "the watcher: os.posix_spawn with GIT_CONFIG is reported" "BAD rest-queue.py os.posix_spawn the environment has GIT_CONFIG" "$(audit_case spawn rest-queue.py)"
OUT=$(audit_case filtered rest-queue.py)
assert_eq "the watcher: a start with an environment without GIT_CONFIG is allowed, and counted" "0|1" "$(printf '%s\n' "$OUT" | grep -c '^BAD ')|$(printf '%s\n' "$OUT" | grep -c '^OK rest-queue.py subprocess.Popen')"
: > "$S/audit.log"; env -u GIT_CONFIG IDD_SPAWN_AUDIT="$S/audit.log" python3 "$S/fake/rest-queue.py" inherited > /dev/null 2> "$S/audit.err"; rc=$?
assert_exit "the watcher: with no GIT_CONFIG in the caller the script started its process and it succeeded (#756)" 0 "$rc"
assert_grep "the watcher: the caller's environment passed on is reported also when the caller has no GIT_CONFIG (verify r5)" "BAD rest-queue.py subprocess.Popen the environment has GIT_CONFIG" "$(cat "$S/audit.log")"
# #756: the GIT_CONFIG the watcher sets is a file in a folder that is not there, next to the log (the suite's own folder)
SHOWN=$(env -u GIT_CONFIG IDD_SPAWN_AUDIT="$S/audit.log" python3 "$S/fake/rest-queue.py" show 2> /dev/null)
assert_eq "the watcher: the GIT_CONFIG it sets is in a folder next to its log" "$S/idd-spawn-audit-canary-folder-never-made/config" "$SHOWN"
assert_true "the watcher: and that folder is not there" '[ ! -e "$S/idd-spawn-audit-canary-folder-never-made" ]'
# #756: half a line written (a full disk) fails the start, as a line that cannot be written at all does
: > "$S/audit.log"; GIT_CONFIG="$S/x.cfg" IDD_SPAWN_AUDIT="$S/audit.log" python3 "$S/fake/rest-queue.py" half > /dev/null 2> "$S/audit.err"; rc=$?
assert_true "the watcher: when only part of its line is written the start fails" '[ "$rc" != 0 ] && grep -q "the watcher wrote" "$S/audit.err"'
# #756: a log that is not a readable file is reported by the check at the end, not read as one without BAD lines
assert_eq "the check of the watcher: a log that is a folder is reported" "1 BAD the log of the watcher cannot be read" \
  "$(IDD_SPAWN_AUDIT="$S" SPAWN_LOGS=; spawn_bad | sed 's/^ *//')"
mkdir -p "$S/grep2"; printf '#!/bin/sh\nexit 2\n' > "$S/grep2/grep"; /bin/chmod u+x "$S/grep2/grep"
assert_eq "the check of the watcher: a grep that fails on the log (exit 2) is reported, not read as clean" \
  "BAD the log of the watcher could not be searched (grep exit 2)" "$(PATH="$S/grep2:$PATH" spawn_bad)"
# #674 verify r1: for start the watcher sets its GIT_CONFIG late; a watcher that never set it would report nothing
: > "$S/audit.log"; env -u GIT_CONFIG IDD_SPAWN_AUDIT="$S/audit.log" python3 "$S/fake/rest-queue.py" start > /dev/null 2>&1; rc=$?
assert_eq "the watcher: start finds no GIT_CONFIG before its first process, and the caller's environment passed on after it is reported" \
  "0|OK rest-queue.py subprocess.Popen|BAD rest-queue.py subprocess.Popen the environment has GIT_CONFIG" "$rc|$(paste -s -d '|' "$S/audit.log")"
refute_grep_re "the watcher: every case above started its process and the process succeeded" "the script failed" "$(for k in none inherited system spawn filtered; do audit_case "$k" rest-queue.py; done)"
GIT_CONFIG="$S/x.cfg" IDD_SPAWN_AUDIT="$S/no-folder/audit.log" python3 "$S/fake/rest-queue.py" filtered > /dev/null 2>&1; rc=$?
assert_true "the watcher: when its line cannot be written the start fails, so a missing line is not read as a clean run" '[ "$rc" != 0 ]'
assert_eq "the watcher: a script that is not one of the two helpers is not watched" "" "$(audit_case none other.py)"
git_fixture_init "$S/r3"; git -C "$S/r3" config x.y repo; printf '[x]\n\ty = elsewhere\n' > "$S/x.cfg"
assert_eq "every process the helpers start: reststate._out with GIT_CONFIG at another file reads the repository's own value (verify r1 #6)" "repo" \
  "$(GIT_CONFIG="$S/x.cfg" python3 -c 'import sys; sys.path.insert(0, sys.argv[1]); import reststate; print(reststate._out(["git", "-C", sys.argv[2], "config", "--get", "x.y"]))' "$PLUGIN/scripts/lib" "$S/r3")"

# spec-example: idd-all-rest / init keeps the merge another session closes
new init-keeps 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
python3 -c 'import json,sys; sys.path.insert(0,sys.argv[3]); import reststate; json.dump({"status":"merged","pr":9,"answered_to":reststate.digest(sys.argv[2])},open(sys.argv[1],"w"))' "$D/.claude/.idd/state/idd-all-result-5.json" "$K" "$PLUGIN/scripts/lib"
before=$(cat "$D/.claude/.idd/state/idd-all-run-5.json" "$D/.claude/.idd/state/idd-all-result-5.json" | shasum)
run start --path PR --review no --take-over > /dev/null 2>&1
init no "$D" "$T" "$(run_token)" > /dev/null 2>&1
assert_exit "init by the session that took over, over a merge answered to the earlier one: exits 3" 3 "$?"
assert_eq "init over a merge another session closes: the run of #5 and the result are as they were" "$before" "$(cat "$D/.claude/.idd/state/idd-all-run-5.json" "$D/.claude/.idd/state/idd-all-result-5.json" | shasum)"

# spec-example: idd-all-rest / a merge left unconfirmed is settled after the run ended
new settle-after-report 5 9; begin; K=$(run_token); D=$(dir_of 5); init no > /dev/null 2>&1
python3 -c 'import json,sys; json.dump({"status":"merge-unconfirmed","merge_attempted":True,"pr":9,"verified_sha":sys.argv[2],"repo":sys.argv[3],"issue":5},open(sys.argv[1],"w"))' "$D/.claude/.idd/state/idd-all-result-5.json" "$SHA40" "$REPO"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$K" > /dev/null 2>&1
run record --issue 5 --reason "merge-unconfirmed" > /dev/null 2>&1; run report > /dev/null 2>&1
assert_true "a merge left unconfirmed, the run reported: the result and the run of #5 are still there" '[ -f "$D/.claude/.idd/state/idd-all-result-5.json" ] && [ -f "$D/.claude/.idd/state/idd-all-run-5.json" ]'
printf '{"state":"MERGED","mergeCommit":{"oid":"%s"},"mergedAt":"2026-12-07T00:00:00Z","headRefOid":"%s"}\n' "$(printf 'b%.0s' $(seq 1 40))" "$SHA40" > "$G/earlier-pr.json"
python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 > "$S/out" 2> "$S/err"; rc=$?
assert_eq "after the run ended, run without a token settles it: exits 0, merged, and closes" "0|merged|True" \
  "$rc|$(python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r.get("status")+"|"+str(r.get("closes")))' "$S/out" 2>/dev/null)"
python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 --rest-token "$K" > /dev/null 2>&1
assert_exit "after the run ended, run with the token of the ended run: exits 3" 3 "$?"

# spec-example: idd-all-rest / init refuses an earlier token before it looks at the review flag
new init-token-first 5 9
begin; K=$(run_token)
run start --path PR --review yes --take-over > /dev/null 2>&1
init no "$(dir_of 5)" "$T" "$K" > /dev/null 2> "$S/err"; assert_exit "init token first: init with the earlier token and --review no exits 4" 4 "$?"
assert_eq "init token first: and writes no run state" "no" "$(runstate)"

# the whole clean-up of an issue in one command (reset --finish yes)
new finish 5 9
begin; init no > /dev/null 2>&1; D=$(dir_of 5); SD="$D/.claude/.idd/state"
printf '{"status": "stopped"}\n' > "$SD/idd-all-result-5.json"; printf '{"status": "clean"}\n' > "$SD/idd-all-gate-5.json"
printf '{"active":true,"by":"idd-all","started_at":"%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$SD/unattended.json"
python3 "$CS" reset --cwd "$D" --issue 5 --finish yes --rest-token "$(run_token)" > /dev/null 2>&1; assert_exit "reset --finish yes with the token of the run exits 0" 0 "$?"
assert_eq "reset --finish yes: the run, the result, the gate answer and the marker of #5 are gone" "0" "$(ls "$SD" | grep -c -e 'idd-all-run-5.json' -e 'idd-all-result-5.json' -e 'idd-all-gate-5.json' -e 'unattended.json')"
python3 "$CS" reset --cwd "$D" --issue 5 --finish no > /dev/null 2>&1; assert_exit "reset --finish with another value is a usage error" 64 "$?"

# spec-example: idd-all-rest / here refuses an earlier token first
new here-first 5 9
begin; K=$(run_token); run start --path PR --review no --take-over > /dev/null 2>&1
run record --issue 5 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1
assert_eq "here first: the run has handed out #9" "9" "$(run next 2> /dev/null | jget next)"
here_in "$(dir_of 5)" 5 "$K" > /dev/null 2> "$S/err"; assert_exit "here first: here for #5 with the earlier token exits 4" 4 "$?"
assert_output_grep "here first: and says the token is not the one of this rest run" "the token is not the one of this rest run" "$S/err"

# spec-example: idd-all-rest / an issue of a rest run runs on the path of its run
new rest-path-pr 5 9; begin
path_row PR direct-commit direct-commit attended 64
path_row PR PR direct-commit unattended 64
path_row PR PR PR unattended 0
new rest-path-direct 5 9; begin_direct
path_row direct-commit PR PR unattended 64
path_row direct-commit direct-commit PR attended 64
path_row direct-commit direct-commit direct-commit unattended 64
path_row direct-commit direct-commit direct-commit attended 0
new review-elsewhere 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; init no > /dev/null 2>&1
python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); r["rest_root"]="none"; json.dump(r, open(sys.argv[2],"w"))' "$(dir_of 5)/.claude/.idd/state/idd-all-run-5.json" "$T/.claude/.idd/state/idd-all-run-5.json"   # as if the issue had been recorded where the run was started
OUT=$(python3 "$CS" run --cwd "$T" --repo "$REPO" --issue 5 2>/dev/null); assert_exit "review: the close stage of an issue that runs elsewhere stops (exit 3)" 3 "$?"
assert_grep "review: and the reason says the issue runs in a directory of its own" "in a directory of its own" "$(printf '%s' "$OUT" | jget reason)"

# ── block: reasons ──
echo "── reasons ──"
# spec-example: idd-all-rest / outcomes by issue state
new closed-reason 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null; echo CLOSED > "$G/state-5"
OUT=$(run record --issue 5 --reason 'Stopped: /idd-close did not finish')
assert_eq "record: a closed issue keeps the reason its run reported" "closed|Stopped: /idd-close did not finish" "$(printf '%s' "$OUT" | jget outcome)|$(printf '%s' "$OUT" | jget reason)"
# spec-example: idd-all-rest / a closed issue whose run reported a stop
run report > "$S/report.out" 2>&1
assert_true "report: the closed issue is listed under closed" 'grep -A1 -E "^closed \(1\):$" "$S/report.out" | grep -q "^  #5 — "'
assert_output_grep "report: followed by what its run reported" "#5 — its run reported: Stopped: /idd-close did not finish" "$S/report.out"
# spec-example: idd-all-rest / a reason on standard input is taken as it is
new stdin-reason 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
OUT=$(cd "$S" && printf '%s' 'it'"'"'s `whoami` and $(touch made-by-the-reason)' | rq record --cwd "$T" --repo "$REPO" --issue 5 --token "$(token_of 5)" --reason-stdin)
assert_eq "stdin reason: the recorded reason is that text" 'it'"'"'s `whoami` and $(touch made-by-the-reason)' "$(printf '%s' "$OUT" | jget reason)"
assert_file_absent "stdin reason: nothing in it was run" "$S/made-by-the-reason"
printf 'x' | run record --issue 5 --reason y --reason-stdin > /dev/null 2>&1; assert_exit "record: both forms of the reason are a usage error" 2 "$?"
run stop > /dev/null 2>&1; assert_exit "stop: a reason is required (usage)" 2 "$?"
# spec-example: idd-all-rest / a reason copied from the helper keeps its end
new stop-prefix 5
run start --path PR --review no > /dev/null 2>&1
LINE=$(python3 -c 'print("x" * 289 + "and 2 more)")')
printf 'rest-queue: %s' "$LINE" | run stop --reason-stdin > /dev/null 2>&1; assert_exit "stop: a reason on standard input exits 0" 0 "$?"
assert_grep_re "stop: next prints a stop reason that ends with the number of the other paths" 'and 2 more\)$' "$(run next | jget stopped)"
run report > "$S/report.out" 2>&1
assert_grep_re "stop: and so does the report" '^run stopped: x+and 2 more\)$' "$(cat "$S/report.out")"

# ── block: the-inventory-of-writers ──
echo "── the inventory of writers ──"
echo "── the inventory of writers ──"
INVENTORY="$PLUGIN/references/working-tree-writers.md"
assert_true "inventory: the file is there" '[ -f "$INVENTORY" ]'
python3 - "$PLUGIN" "$INVENTORY" > "$WORK/inventory.out" 2>&1 <<'PY'
import os, re, sys
plugin, inventory = sys.argv[1], sys.argv[2]
named = open(inventory, encoding="utf-8").read() if os.path.isfile(inventory) else ""
found = {}
for sub in ("skills", "scripts"):
    for base, dirs, files in os.walk(os.path.join(plugin, sub)):
        dirs[:] = [d for d in dirs if d != "tests"]
        for name in files:
            path = os.path.join(base, name)
            try:
                text = open(path, encoding="utf-8").read()
            except (OSError, UnicodeDecodeError):
                continue
            for m in re.finditer(r"\.claude/(\.idd/)?([A-Za-z0-9_][A-Za-z0-9_.-]*)", text):
                if m.group(2) == ".idd":
                    continue
                found.setdefault(".claude/" + (m.group(1) or "") + m.group(2).rstrip("."), os.path.relpath(path, plugin))
missing = sorted(loc for loc in found if loc not in named)
for loc in missing:
    print(f"not in the inventory: {loc} (named in {found[loc]})")
print(f"inventory: {len(found)} locations, {len(missing)} missing")
PY
assert_output_grep "inventory: every location the skills and scripts name is in it" " 0 missing" "$WORK/inventory.out"
grep -q ' 0 missing' "$WORK/inventory.out" || sed -n '1,30p' "$WORK/inventory.out"

new render-crash 5 9
mkdir -p "$S/copy"; cp "$RQ" "$S/copy/rest-queue.py"; cp -R "$PLUGIN/scripts/lib" "$S/copy/lib"
printf '\n\ndef open_clarity_rows(issue):\n    raise RuntimeError("a failure nobody planned for")\n' >> "$S/copy/lib/intent.py"
OUT=$(python3 "$S/copy/rest-queue.py" list --repo "$REPO" --json 2> "$S/err"); rc=$?
assert_exit "rendering: an unplanned failure reading one rendering does not fail the list" 0 "$rc"
assert_eq "rendering: the issues it hit are unreadable" "[5,9]" "$(printf '%s' "$OUT" | jget classes.unreadable)"

# ── block: the-open-pull-requests ──
echo "── the open pull requests, before the issues (#940) ──"
# spectra-scenario: idd-all-rest / the pull requests come before the issues / two pull requests and one issue
pr_case prs-first; open_pr 77 idd/5-x 5; pr_branch idd/7-y > /dev/null; open_pr 80 idd/7-y 7 isDraft=true
issues 5:diag=premise1 7:diag=premise1 9; echo https://example.invalid/a-second-one > "$G/pr-url"
run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "pull requests: start exits 0" 0 "$?"
assert_output_grep "pull requests: start says which one it takes over before any issue" "to take over, each unless a check at its turn finds a reason not to (1): PR #77 (#5)" "$S/start.out"
assert_output_grep "pull requests: and which one it leaves, with the reason" "left for a person: PR #80 — it is a draft" "$S/start.out"
OUT=$(run next 2> "$S/err")
assert_eq "pull requests: next hands out #5 with its pull request and branch, before any other issue" "5|77|idd/5-x|false" \
  "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget pr)|$(printf '%s' "$OUT" | jget resume_branch)|$(printf '%s' "$OUT" | jget in_flight)"
D=$(dir_of 5)
assert_eq "pull requests: its directory is a clone that has the branch of the pull request" "$(git -C "$S/other" rev-parse idd/5-x)" "$(git -C "$D" rev-parse origin/idd/5-x)"
OUT=$(run next 2> /dev/null)
assert_eq "pull requests: in flight, next prints it again with the pull request" "5|77|idd/5-x|true|null" \
  "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget pr)|$(printf '%s' "$OUT" | jget resume_branch)|$(printf '%s' "$OUT" | jget in_flight)|$(printf '%s' "$OUT" | jget branch)"
assert_eq "pull requests: and that part of the run is not over" '{"done":false,"left":[]}' "$(prs_state)"
# what the skill does there next, up to the push: the one close stage takes the branch like that of any other issue
git -C "$D" checkout -q --no-track -b idd/5-x origin/idd/5-x
init no > /dev/null 2> "$S/err"; assert_exit "pull requests: close-stage.py init records the issue on that branch" 0 "$?"
printf 'fixed\n' > "$D/fix.txt"; git -C "$D" add fix.txt; git -C "$D" commit -q -m "fix: address verify finding (#5)"
printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"; : > "$G/calls.log"
python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch idd/5-x --rest-token "$(run_token)" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > "$S/out" 2> "$S/err"
assert_eq "pull requests: a fix is pushed to the branch of the pull request, and no second one is opened" "0|pr: https://github.com/o/r/pull/77|$(git -C "$D" rev-parse HEAD)" \
  "$?|$(grep '^pr:' "$S/out")|$(git --git-dir "$(origin_of "$T")" rev-parse idd/5-x)"
refute_grep_re "pull requests: rest-queue.py and the push ask for no merge" '"pr", "(merge|create)"' "$(cat "$G/calls.log")"
# the pull request is merged: the default branch of origin has the work, and the issue is closed
git -C "$S/other" checkout -q main; git -C "$S/other" fetch -q origin; git -C "$S/other" merge -q --squash origin/idd/5-x > /dev/null; git -C "$S/other" commit -q -m "work (#77)"
git -C "$S/other" push -q origin main 2> /dev/null; printf 'CLOSED' > "$G/state-5"
python3 - "$G/prs-open.json" <<'PY'
import json, sys
p = sys.argv[1]; json.dump([x for x in json.load(open(p)) if x["number"] != 77], open(p, "w"))
PY
issues 7:diag=premise1 9
run record --issue 5 > /dev/null 2>&1
OUT=$(run next 2> "$S/err")
assert_eq "pull requests: only then an issue without one is handed out, with no pull request beside it" "9|<missing>" "$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget pr)"
assert_true "pull requests: and its directory begins at a default branch that has the merged pull request" '[ -e "$(dir_of 9)/fix.txt" ]'
assert_grep "pull requests: next says why the other one is left" "PR #80 is left for a person: it is a draft" "$(cat "$S/err")"
assert_grep_re "pull requests: the issue of the one that is left is existing work, as before" '^existing work: .*#80' "$(attempt 7 reason)"
assert_eq "pull requests: that part of the run is over" '{"done":true,"left":[{"number":80,"reason":"it is a draft"}]}' "$(prs_state)"
open_pr 90 idd/9-late 9; printf 'OPEN' > "$G/state-9"
run record --issue 9 --reason "Stopped: x" > /dev/null 2>&1
assert_eq "pull requests: one opened later is not taken over: that part does not begin again" "null" "$(run next 2> /dev/null | jget next)"
# spectra-scenario: idd-all-rest / the report names pull requests and issues apart / a merged pull request, one left and one issue
run report > "$S/report.out" 2>&1
assert_output_grep "report: it counts pull requests and issues apart" "1 open pull request(s) taken over, 2 issue(s) attempted" "$S/report.out"
assert_grep "report: the pull request, with its issue and what became of it" "  PR #77, for #5 — the issue is closed" "$(grep -A1 -F 'pull requests taken over (1):' "$S/report.out")"
assert_grep "report: its directory is named under it" "its directory: $D" "$(grep -A1 -F '  PR #77, for #5' "$S/report.out")"
assert_grep "report: the one that is left, with the reason" "  PR #80 — it is a draft" "$(grep -A1 -F 'pull requests left for a person (1):' "$S/report.out")"
assert_output_grep "report: the closed issues are those handed out without a pull request" "closed (0): -" "$S/report.out"
assert_output_grep "report: and so are the stopped ones" "stopped (2):" "$S/report.out"

pr_case prs-stopped; open_pr 77 idd/5-x 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
K=$(run_token); run start --path PR --review no --take-over > "$S/start.out" 2>&1
assert_output_grep "pull requests, taken over while one is in flight: start goes on with that part, without the one in flight" "open pull requests not handled yet (0), handled before any other issue is handed out" "$S/start.out"
assert_output_grep "pull requests, taken over while one is in flight: and names the issue in flight" "in flight, no result recorded yet: #5" "$S/start.out"
run record --issue 5 --reason "Stopped: verify gate: not_clean" > /dev/null 2>&1
assert_eq "pull requests: one that stopped is not taken over again, and the run goes on" "9" "$(run next 2> /dev/null | jget next)"
assert_eq "pull requests: nor is it listed as left" '{"done":true,"left":[]}' "$(prs_state)"
run start --path PR --review no --take-over > "$S/start.out" 2>&1
assert_output_grep "pull requests, resumed after that part: start says that it is over" "this run has looked at them already" "$S/start.out"
run stop --reason "x" > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "report: a pull request that stopped has its reason" "  PR #77, for #5 — stopped: Stopped: verify gate: not_clean" "$S/report.out"

pr_case prs-ended; open_pr 77 idd/5-x 5
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; run stop --reason "x" > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "report: a run that ended in that part says so" "the run ended before it had looked at every open pull request" "$S/report.out"
assert_output_grep "report: and names the one in flight" "  PR #77, for #5 — handed out, no outcome recorded" "$S/report.out"

# spectra-scenario: idd-all-rest / a pull request that was left is not judged again / three calls of next
pr_case prs-kept; pr_branch idd/7-y > /dev/null; issues 5:diag=premise1 7:diag=premise1 9; echo https://example.invalid/a-second-one > "$G/pr-url"
open_pr 71 idd/7-y 7; open_pr 77 idd/5-x 5; printf '{"labels":[{"name":"hold"}]}' > "$G/pr-view-71.json"
run start --path PR --review no > /dev/null 2>&1; : > "$G/pr-people-77.fail"; run next > /dev/null 2> "$S/err"; assert_exit "kept: a later pull request cannot be read" 3 "$?"
assert_eq "kept: the one that was judged before it is in the state" '{"done":false,"left":[{"number":71,"reason":"PR #71 has a label (hold): a rest run merges none that has one"}]}' "$(prs_state)"
assert_grep "kept: and was said when it was judged" "PR #71 is left for a person" "$(cat "$S/err")"
rm "$G/pr-people-77.fail" "$G/pr-view-71.json"; : > "$G/calls.log"
assert_eq "kept: the next call goes on with the one after it" "77" "$(run next 2> /dev/null | jget pr)"
assert_eq "kept: and does not read the one that was left" "0" "$(looked_at 71)"
run start --path PR --review no --take-over > "$S/start.out" 2>&1
assert_output_grep "kept: start names it as left, not as one to take over" "left for a person: PR #71 — PR #71 has a label (hold)" "$S/start.out"
run record --issue 5 --reason x > /dev/null 2>&1; cp "$(state_file)" "$S/state.json"
kept_again "without a change it stays left, and the issues follow" "" "<missing>"
kept_again "one that was updated since is judged again" 'updatedAt="2026-12-24T00:00:00Z"' 71
more_work "more (#7)" m.txt m idd/7-y
kept_again "and so is one with another head commit" "headRefOid=\"$(git -C "$S/other" rev-parse idd/7-y)\"" 71
cp "$S/state.json" "$(state_file)"; run stop --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_grep "kept: the report of a run that ends here names it too" "  PR #71 — PR #71 has a label (hold)" "$(grep -A1 -F 'pull requests left for a person (1):' "$S/report.out")"
assert_output_grep "kept: and says that not every one was looked at" "the run ended before it had looked at every open pull request" "$S/report.out"

# spectra-scenario: idd-all-rest / a list that cannot be read is not an empty one / the read that fails
pr_case prs-unread; open_pr 77 idd/5-x 5; : > "$G/prs-graphql.fail"
run start --path PR --review no > "$S/out" 2> "$S/err"; assert_exit "unread (the list, at start): start exits 3" 3 "$?"
assert_grep "unread (the list, at start): and says what it could not read" "could not read the open pull requests" "$(cat "$S/err")"
assert_true "unread (the list, at start): no run begins" '[ ! -e "$(state_file)" ]'
rm "$G/prs-graphql.fail"; run start --path PR --review no > /dev/null 2>&1
: > "$G/prs-graphql.fail"; unread "the list, at next"; rm "$G/prs-graphql.fail"
printf '{"data":{"repository":{"pullRequests":null}}}' > "$G/prs-graphql.json"; unread "an answer without the list"
printf '{"data":{"repository":{"pullRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"number":77}]}}}}' > "$G/prs-graphql.json"; unread "a pull request that lacks a field"
printf '{"data":{"repository":{"pullRequests":{"pageInfo":{"hasNextPage":true,"endCursor":null},"nodes":[]}}}}' > "$G/prs-graphql.json"; unread "a further page without a cursor"
rm "$G/prs-graphql.json"
: > "$G/pr-people-77.fail"; unread "who touched the pull request"; rm "$G/pr-people-77.fail"
: > "$G/issue-5.fail"; unread "its issue"; rm "$G/issue-5.fail"
: > "$G/pr-view-77.fail"; unread "the one pull request"; rm "$G/pr-view-77.fail"
printf '{"labels":null}' > "$G/pr-view-77.json"; unread "the one pull request, without its labels"; rm "$G/pr-view-77.json"
: > "$G/pr-commits-77.fail"; unread "its commits"; rm "$G/pr-commits-77.fail"
printf '{"timelineItems":{"totalCount":1,"nodes":[]}}' > "$G/meta-5.json"; unread "the events of its issue"; rm "$G/meta-5.json"
# a read inside check-existing-work.sh: one that failed is no reason to leave a pull request, and nothing is recorded for it
: > "$G/prs-open.fail"; unread "the open pull requests the existing-work check reads"; rm "$G/prs-open.fail"
: > "$G/prs-merged.fail"; unread "the merged ones it reads"; rm "$G/prs-merged.fail"
cp "$G/issues.json" "$S/issues-before.json"; cp "$G/prs-open.json" "$S/prs-before.json"
issues 5:diag=premise1,status=#78,assoc=OWNER 9; open_pr 78 feature-y 8; : > "$G/calls.log"; : > "$G/issue-5.author-fail"
unread "who wrote the issue, whose text names another open pull request"
assert_grep "unread (who wrote the issue): and says so" "the author of issue #5 could not be read" "$(cat "$S/err")"
rm "$G/issue-5.author-fail"; mv "$S/issues-before.json" "$G/issues.json"; mv "$S/prs-before.json" "$G/prs-open.json"
mv "$T.origin" "$S/away"; unread "the branches of origin"; mv "$S/away" "$T.origin"
assert_eq "unread: once everything can be read, it is taken over, also where git takes a bare repository only by its name" "5|77" "$(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.bareRepository GIT_CONFIG_VALUE_0=explicit run next 2> /dev/null | python3 -c 'import json,sys; o=json.load(sys.stdin); print("%s|%s" % (o["next"], o.get("pr")))')"

pr_case prs-pages 5:diag=premise1; printf '1' > "$G/pr-page-size"
open_pr 71 a 8; open_pr 72 b 8; open_pr 77 idd/5-x 5
run start --path PR --review no > /dev/null 2>&1; printf '3' > "$G/pr-fail-page"
unread "the third page"
rm "$G/pr-fail-page"
assert_eq "pages: a pull request on the third page is found" "77" "$(run next 2> /dev/null | jget pr)"

# spectra-scenario: idd-all-rest / a run that began before is finished as it began / a state without the pull requests
pr_case prs-old; open_pr 77 idd/5-x 5; write_state 1 '[]'
assert_eq "old state: it has no word on pull requests" '"<none>"' "$(prs_state)"
assert_eq "old state: next goes on with the issues, and #5 is existing work" "9|<missing>" "$(run next 2> /dev/null | python3 -c 'import json,sys; o=json.load(sys.stdin); print("%s|%s" % (o["next"], o.get("pr", "<missing>")))')"
assert_grep_re "old state: the reason names the pull request" '^existing work: .*#77' "$(attempt 5 reason)"
run start --path PR --review no --take-over > "$S/start.out" 2>&1; assert_exit "old state: it can be taken over" 0 "$?"
assert_output_grep "old state: start says that the run goes on with the issues" "this run began before rest mode looked at open pull requests" "$S/start.out"
run report > "$S/report.out" 2>&1
refute_grep "old state: its report has no part about pull requests" "pull requests" "$(cat "$S/report.out")"

# spectra-scenario: idd-all-rest / more open pull requests than the existing-work check reads / the limit and one below it
pr_case prs-too-many; printf '1000' > "$G/pr-page-size"
many_prs 1000; run start --path PR --review no > "$S/out" 2> "$S/err"; assert_exit "1000 open pull requests: start exits 3" 3 "$?"
assert_grep "1000 open pull requests: and says why nothing could be handed out" "has 1000 open pull requests, and the existing-work check reads no more than 1000" "$(cat "$S/err")"
assert_true "1000 open pull requests: no run begins" '[ ! -e "$(state_file)" ]'
many_prs 999; run start --path PR --review no > /dev/null 2>&1; assert_exit "999 open pull requests: start exits 0" 0 "$?"
many_prs 1000; run start --path PR --review no --take-over > /dev/null 2>&1; assert_exit "1000 open pull requests: a run that began before is taken over" 0 "$?"

pr_case prs-direct; open_pr 77 idd/5-x 5
run start --path direct-commit --requested-path direct-commit --review no > "$S/start.out" 2>&1
assert_output_grep "direct-commit: the pull request is listed with the reason" "left for a person: PR #77 — this run is on the direct-commit path, which takes no pull request over" "$S/start.out"
assert_eq "direct-commit: and next goes on with the issues" "9" "$(run next 2> /dev/null | jget next)"

# ── block: the-pull-requests-left-for-a-person (rows) ──
# spectra-scenario: idd-all-rest / a pull request a person has to look at / what holds a pull request back
# name | issue #5 | what the pull request #77 has besides | what is done before start | the reason
OTHER='{"login":"alice","__typename":"User"}'
DIAG1='## Diagnosis\n\n### Type\nbug\n\n### Complexity\nSimple\n\n### Premise\n- **Premise**: 1 — read'
PUBLISHES=$'on:\n  push:\n    branches: [main]\njobs:\n  r:\n    steps:\n      - run: npm publish'
while IFS='|' read -r name spec extra before want; do
  this_row || continue
  pr_case "left-$name" "$spec"
  set --; [ -z "$extra" ] || set -- "$extra"
  open_pr 77 idd/5-x 5 "$@"; eval "$before"
  run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "left ($name): start exits 0" 0 "$?"
  case "$name|$want" in title-*"|-") ;; title-*) assert_output_grep "left ($name): start says so already" "left for a person: PR #77 — $want" "$S/start.out" ;; esac
  OUT=$(run next 2> "$S/err"); rc=$?
  if [ "$want" = - ]; then
    assert_eq "left ($name): nothing holds it back, it is taken over" "0|5|77" "$rc|$(printf '%s' "$OUT" | jget next)|$(printf '%s' "$OUT" | jget pr)"
    continue
  fi
  assert_eq "left ($name): it is not taken over, and the run goes on with the issues" "0|<missing>|true" "$rc|$(printf '%s' "$OUT" | jget pr)|$(prs_state | jget done)"
  assert_grep "left ($name): the reason says why" "$want" "$(left_reason 77)"
  assert_true "left ($name): no directory was made for its issue" '[ ! -e "$(dir_of 5)" ] || [ "$name" = directory ]'
done <<EOT
clean|5:diag=premise1|||-
verified|5:diag=premise1,html=body-verified|||-
fork|5:diag=premise1|isCrossRepository=true||its branch is in a fork
stacked|5:diag=premise1|baseRefName="idd/3-y"||it is stacked: it goes into idd/3-y, not into main
stacked-on|5:diag=premise1||open_pr 78 idd/6-z 6 'baseRefName="idd/5-x"'|another open pull request is stacked on its branch idd/5-x
stacked-on-by-a-fork|5:diag=premise1||open_pr 78 idd/6-z 6 'baseRefName="idd/5-x"' isCrossRepository=true|-
draft|5:diag=premise1|isDraft=true||it is a draft
author|5:diag=premise1|author={"login":"alice"}||it was opened by alice, not by the account of this run
no-author|5:diag=premise1|author=null||it was opened by an account GitHub does not name
review|5:diag=premise1|body="Refs #5\n\nVerify gate clean (this run carries --review: no automatic merge)."||carried --review: a person looks first
decides|5:diag=premise1|body="Refs #5\n\nVerify gate: clean, with something a person has to settle (see the latest verify report on issue #5). /idd-all will not merge this PR; a person decides."||its text says that a person decides
decides-wrapped|5:diag=premise1|body="Refs #5\n\nLeft open. A person\ndecides."||its text says that a person decides
ready|5:diag=premise1|body="Refs #5\n\n- [x] **Verify-gated**: verify PASS — ready to merge → after merge, run /idd-close"||its text leaves the merge to a person
gate-unknown|5:diag=premise1|body="Refs #5\n\n- **Verify gate**: something new"||a line about the verify gate that does not say
goes-on|5:diag=premise1|body="Refs #5\n\nVerify gate: not_clean (see the latest verify report on issue #5): findings are left to fix. This run did not merge this PR; a later /idd-all rest run may fix them on this branch and merge it."||-
merges-next|5:diag=premise1|body="Refs #5\n\nVerify gate clean — see the verify report on issue #5. /idd-all merges this PR next if CI and the close-stage guardrails pass."||-
reviewer|5:diag=premise1||printf '{"requested_reviewers":[{"login":"alice"}]}' > "\$G/pr-view-77.json"|PR #77 waits for a review by alice
team|5:diag=premise1||printf '{"requested_teams":[{"slug":"core"}]}' > "\$G/pr-view-77.json"|PR #77 waits for a review by team core
label|5:diag=premise1||printf '{"labels":[{"name":"hold"}]}' > "\$G/pr-view-77.json"|PR #77 has a label (hold)
assigned|5:diag=premise1||printf '{"assignees":[{"login":"tester"},{"login":"alice"}]}' > "\$G/pr-view-77.json"|PR #77 is assigned to alice
assigned-to-me|5:diag=premise1||printf '{"assignees":[{"login":"tester"}]}' > "\$G/pr-view-77.json"|-
closed-meanwhile|5:diag=premise1||printf '{"state":"closed"}' > "\$G/pr-view-77.json"|PR #77 is not open any more
objection|5:diag=premise1||said 5 bob "Please do NOT merge PR 77" 2026-11-25T00:00:00Z|bob commented on the issue
objection-before-the-pr|5:diag=premise1||said 5 bob "another way please" 2026-11-10T00:00:00Z|bob commented on the issue (or edited a comment) after the Diagnosis PR #77 goes by
remark-before-the-diagnosis|5:diag=premise1||said 5 bob "it fails here too" 2026-10-01T00:00:00Z|-
old-remark-edited|5:diag=premise1||said 5 bob "wait" 2026-10-01T00:00:00Z 2026-11-25T00:00:00Z|bob commented on the issue
diagnosis-edited|5||said 5 bob "\$DIAG1" 2026-11-01T00:00:00Z 2026-11-25T00:00:00Z|bob commented on the issue
diagnosis-later|5:diag=premise1||said 5 tester "\$DIAG1" 2026-11-25T00:00:00Z; said 5 bob "no" 2026-11-22T00:00:00Z|bob commented on the issue (or edited a comment) after PR #77 was opened
bot-said|5:diag=premise1||said 5 bot:ci "done" 2026-11-25T00:00:00Z|-
own-remark|5:diag=premise1||said 5 tester "wait with this one" 2026-11-25T00:00:00Z|this account commented on the issue
own-remark-edited|5:diag=premise1||said 5 tester "wait with this one" 2026-10-01T00:00:00Z 2026-11-25T00:00:00Z|this account commented on the issue
own-verify-remark|5:diag=premise1||said 5 tester "## Verify this by hand first" 2026-11-25T00:00:00Z|this account commented on the issue
own-pipeline|5:diag=premise1||for b in "## Verify: #5 — round 1" "## Verify (via PR #77)" "<!-- idd:comment type=implementation-complete -->\n## Implementation Complete" "## Implementation Plan" "## Spec tasks (change idd-5-x)\n\n1. x" "<!-- idd:dashboard -->\nx" "<!-- idd:followup-ledger v1 5 -->\nx" "## Local CI: pass"; do said 5 tester "\$b" 2026-11-25T00:00:00Z; done|-
own-abort-before|5:diag=premise1||said 5 tester "## Plan Aborted\n\nno" 2026-11-10T00:00:00Z|-
own-abort-after|5:diag=premise1||said 5 tester "## Plan Aborted\n\nno" 2026-11-25T00:00:00Z|this account commented on the issue
own-open-change-before|5:diag=premise1||said 5 tester '## Open change \`idd-5-x\`\n\nx' 2026-11-10T00:00:00Z|-
own-open-change-after|5:diag=premise1||said 5 tester '## Open change \`idd-5-x\`\n\nx' 2026-11-25T00:00:00Z|this account commented on the issue
own-decision-before|5:diag=premise1||said 5 tester "<!-- idd:comment type=decision date=2026-11-10 -->\n## Decision" 2026-11-10T00:00:00Z|-
own-decision-after|5:diag=premise1||said 5 tester "<!-- idd:comment type=decision date=2026-11-25 -->\n## Decision" 2026-11-25T00:00:00Z|this account commented on the issue
issue-edited|5:diag=premise1||printf '{"userContentEdits":{"totalCount":1,"nodes":[{"editedAt":"2026-11-25T00:00:00Z","editor":{"login":"alice"}}]}}' > "\$G/meta-5.json"|alice edited the issue text after
issue-labelled|5:diag=premise1||printf '{"timelineItems":{"totalCount":1,"filteredCount":1,"nodes":[{"__typename":"LabeledEvent","createdAt":"2026-11-25T00:00:00Z","actor":%s}]}}' "\$OTHER" > "\$G/meta-5.json"|alice labelled the issue after
commit-by-another|5:diag=premise1||commit_by '"alice"' '"tester"'|is by alice, not by this account
committed-by-another|5:diag=premise1||commit_by '"tester"' '"alice"'|is by alice, not by this account
commit-by-nobody|5:diag=premise1||commit_by null null|GitHub does not say which account made commit
commit-not-listed|5:diag=premise1||more_work "more (#5)"; printf '[]' > "\$G/pr-commits-77.json"|GitHub does not say which account made commit
commit-on-the-web|5:diag=premise1||commit_by '"tester"' '"web-flow"'|-
commit-without-the-number|5:diag=premise1||more_work "wip, not finished"|do not name #5
commit-closes|5:diag=premise1||more_work "more (#5), fixes #9"|a close keyword next to an issue reference in commit(s)
branch-has-main|5:diag=premise1||more_work "on main (#9)" m.txt m main; git -C "\$S/other" checkout -q idd/5-x; git -C "\$S/other" merge -q -m "Merge main" main; more_work "more (#5)"|-
edits-ci|5:diag=premise1||more_work "ci (#5)" .github/workflows/x.yml "on: push"|it edits CI (.github/workflows/x.yml)
publishes|5:diag=premise1||more_work "rel" .github/workflows/r.yml "\$PUBLISHES" main|a workflow publishes on push to main
codeowners|5:diag=premise1||more_work "own" .github/CODEOWNERS "* @alice" main|the default branch has .github/CODEOWNERS
mentions|5:diag=premise1|body="Refs #5\n\nthanks @alice"||mentions an account
closes-inside|5:diag=premise1|body="Refs #5\n\nThis closes #9 as well"||a close keyword next to an issue reference in the title or the body
merge-queue|5:diag=premise1||: > "\$G/merge-queue"|uses a merge queue
branch-moved|5:diag=premise1||git -C "\$S/other" checkout -q idd/5-x; git -C "\$S/other" commit -q --allow-empty -m "x (#5)"; git -C "\$S/other" push -q origin idd/5-x 2> /dev/null|its branch was moved or deleted
branch-deleted|5:diag=premise1||git -C "\$S/other" push -q origin :idd/5-x 2> /dev/null|its branch was moved or deleted
cloud|5:diag=premise1|body="Refs #5\n\nThis run was made in a Claude Code cloud session: it never merges or closes"||a cloud session opened it
two-issues|5:diag=premise1|body="Refs #5, #9"||it declares 2 issues (#5 #9)
no-issue|5:diag=premise1|body="about #5"||it declares no issue
closes|5:diag=premise1|body="Closes #5"||its merge would close its issue by itself
other-branch|5:diag=premise1|headRefName="batch/x"||its branch batch/x is not one of #5
odd-branch|5:diag=premise1|headRefName="idd/5-\$(x)"||is not one of #5
branch-without-a-slug|5:diag=premise1|headRefName="idd/5-"|git -C "\$S/other" push -q origin idd/5-x:refs/heads/idd/5- :idd/5-x 2> /dev/null|-
issue-closed|6:diag=premise1|||#5, which it declares, is not an open issue
question|5:diag=premise1,html=body-two-rows|||is not to be run: waiting for a person
meeting|5:diag=meeting|||is not to be run: meeting
epic|5:diag=premise1,labels=epic|||is not to be run: tracker
outsider|5:diag=premise1,commenter=eve||printf '{"permission":"read"}' > "\$G/perm-eve.json"|is not to be run: holds text from an account without write access
conflict|5:diag=premise1|mergeable="CONFLICTING"||it conflicts with its base branch
conflict-later|5:diag=premise1|mergeable="UNKNOWN"|printf false > "\$G/mergeable-77"|it conflicts with its base branch
clean-later|5:diag=premise1|mergeable="UNKNOWN"|printf true > "\$G/mergeable-77"|-
conflict-unknown|5:diag=premise1|mergeable="UNKNOWN"||GitHub did not say whether it conflicts
reviewed|5:diag=premise1||printf '{"reviews":{"totalCount":1,"nodes":[{"author":%s,"state":"COMMENTED"}]}}' "\$OTHER" > "\$G/pr-people-77.json"|PR #77 has a review by alice
edited|5:diag=premise1||printf '{"userContentEdits":{"totalCount":1,"nodes":[{"editor":{"login":"alice"}}]}}' > "\$G/pr-people-77.json"|alice edited PR #77's description
no-diagnosis|5|||no trusted Diagnosis on the issue
no-premise|5:diag=Simple|||the Diagnosis does not say whether the premise of the issue still holds
premise-gone|5:diag=premise4|||the premise of the issue may no longer hold (4 of 6
other-pr|5:diag=premise1||open_pr 78 feature-y 5|there is other work on #5: PR #78
other-branch-too|5:diag=premise1||pr_branch idd/5-second > /dev/null|there is other work on #5: branch idd/5-second
named-pr|5:diag=premise1,status=#78,assoc=OWNER||open_pr 78 idd/5-z 8 isCrossRepository=true|there is other work on #5: PR #78
named-pr-by-a-stranger|5:diag=premise1,status=#78,assoc=NONE||open_pr 78 idd/5-z 8 isCrossRepository=true|-
named-itself|5:diag=premise1,status=#77,assoc=OWNER|||-
old-merged|5:diag=premise1||merged_before 150 2020-06-01T00:00:00Z|-
too-many-merged|5:diag=premise1||merged_before 1000 2020-06-01T00:00:00Z|other work on #5 could not be ruled out: merged PR list reached its limit (1000)
checked-out|5:diag=premise1||git -C "\$T" fetch -q origin; git -C "\$T" checkout -q -b idd/5-x origin/idd/5-x|has idd/5-x checked out: someone may be working there
local-same|5:diag=premise1||git -C "\$T" fetch -q origin; git -C "\$T" branch -q idd/5-x origin/idd/5-x|-
local-ahead|5:diag=premise1||git -C "\$T" fetch -q origin; git -C "\$T" checkout -q -b idd/5-x origin/idd/5-x; git -C "\$T" commit -q --allow-empty -m "more (#5)"; git -C "\$T" checkout -q main|the local branch idd/5-x has commits that the pull request does not have
local-commit|5:diag=premise1||git -C "\$T" checkout -q -b idd/8-many; git -C "\$T" commit -q --allow-empty -m "also (#5)"; git -C "\$T" checkout -q main|the local branch idd/8-many has a commit of #5 (
local-commit-on-main|5:diag=premise1||git -C "\$T" commit -q --allow-empty -m "also (#5)"|the local branch main has a commit of #5 (
local-commit-of-another-on-main|5:diag=premise1||git -C "\$T" commit -q --allow-empty -m "also (#8)"|-
directory|5:diag=premise1||mkdir -p "\$(dir_of 5)"|a directory an earlier rest run left is there
clone|5:diag=premise1||mkdir -p "\$T/.claude/worktrees/clone-5"|a clone another session made for it is there
clone-of-the-main-tree|5:diag=premise1||git -C "\$T" worktree add -q -b other "\$S/second" 2> /dev/null; mkdir -p "\$T/.claude/worktrees/clone-5"; T="\$S/second"|a clone another session made for it is there
clone-put-elsewhere|5:diag=premise1||clone_put 5 "\$S/far/c5"|a clone another session made for it (idd-clone.py cleanup 5 removes it once nothing in it would be lost) is there: 
clone-put-elsewhere-from-a-linked-tree|5:diag=premise1||clone_put 5 "\$S/far/c5"; git -C "\$T" worktree add -q -b other "\$S/second" 2> /dev/null; T="\$S/second"|a clone another session made for it (idd-clone.py cleanup 5 removes it once nothing in it would be lost) is there: 
clone-put-elsewhere-and-away|5:diag=premise1||clone_put 5 "\$S/far/c5"; mv "\$S/far/c5" "\$S/far/moved"|is not at its place now and may hold commits that are nowhere else; when it is gone for good, forget it with: git config --file 
clone-put-elsewhere-of-another-issue|5:diag=premise1||clone_put 6 "\$S/far/c6"|-
clone-put-elsewhere-and-removed|5:diag=premise1||clone_put 5 "\$S/far/c5"; python3 "\$PLUGIN/scripts/idd-clone.py" cleanup 5 --repo-root "\$T" > /dev/null 2>&1; if [ -e "\$S/far/c5" ]; then exit 1; fi|-
clone-record-unreadable|5:diag=premise1||printf '[clone\\n' > "\$T/.git/idd-clone-places"|the record of the clones idd-clone.py put elsewhere cannot be read
going-on|5:diag=premise1||mkdir -p "\$T/.claude/.idd/state"; echo '{}' > "\$T/.claude/.idd/state/idd-all-run-5.json"|it may be going on
run-ended|5:diag=premise1||mkdir -p "\$T/.claude/.idd/state"; echo '{}' > "\$T/.claude/.idd/state/idd-all-run-5.json"; echo '{}' > "\$T/.claude/.idd/state/idd-all-result-5.json"|-
bot-asks-for-changes|5:diag=premise1||bot_review CHANGES_REQUESTED|PR #77 has a review by rev that asks for changes
bot-reviewed|5:diag=premise1||bot_review COMMENTED|-
bot-dismissed|5:diag=premise1||bot_review DISMISSED|-
title-wip|5:diag=premise1|title="WIP: the thing"||its title says that it is not to be merged yet
title-wip-tag|5:diag=premise1|title="[WIP] the thing"||its title says that it is not to be merged yet
title-wip-wide|5:diag=premise1|title="【WIP】改檔案"||its title says that it is not to be merged yet
title-wip-after|5:diag=premise1|title="feat: the thing (wip)"||its title says that it is not to be merged yet
title-draft|5:diag=premise1|title="Draft: the thing"||its title says that it is not to be merged yet
title-do-not-merge|5:diag=premise1|title="the thing — do not  merge"||its title says that it is not to be merged yet
title-dont-merge|5:diag=premise1|title="Don’t merge: the thing"||its title says that it is not to be merged yet
title-dnm|5:diag=premise1|title="DNM the thing"||its title says that it is not to be merged yet
title-hold|5:diag=premise1|title="hold: the thing"||its title says that it is not to be merged yet
title-hold-tag|5:diag=premise1|title="feat: [hold] the thing"||its title says that it is not to be merged yet
title-other-words|5:diag=premise1|title="Hold the lock while a draft is swiped"||-
retitled|5:diag=premise1||printf '{"title":"WIP: x"}' > "\$G/pr-view-77.json"|its title says that it is not to be merged yet
ci-failed|5:diag=premise1||ci_said fail|failed CI before (fail
ci-timeout|5:diag=premise1||ci_said timeout|failed CI before (timeout
ci-error|5:diag=premise1||ci_said error|failed CI before (error
ci-passed|5:diag=premise1||ci_said pass|-
ci-failed-then-passed|5:diag=premise1||ci_said fail; ci_said pass "" 2026-11-26T00:00:00Z|-
ci-passed-then-failed|5:diag=premise1||ci_said pass; ci_said fail "" 2026-11-26T00:00:00Z|failed CI before (fail
ci-failed-another-commit|5:diag=premise1||ci_said fail 1111111111111111111111111111111111111111|-
run-ci-failed|5:diag=premise1||record_of run '{"ci_failures":[{"sha":"@SHA@","result":"fail","at":"2026-12-20T00:00:00Z"}]}'; record_of result '{}'|failed CI before (fail
run-ci-failed-another-commit|5:diag=premise1||record_of run '{"ci_failures":[{"sha":"1111","result":"fail","at":"x"}]}'; record_of result '{}'|-
run-ci-unreadable|5:diag=premise1||record_of run '{"ci_failures":7}'; record_of result '{}'|cannot be read, so it is not known whether
result-ci-failed|5:diag=premise1||record_of result '{"status":"stopped","rerun":"person"}'|failed CI before
result-ci-failed-another-commit|5:diag=premise1||record_of result '{"status":"stopped","rerun":"person","ci_failed_commit":"1111"}'|-
result-ci-failed-stopped-since|5:diag=premise1||record_of result '{"status":"stopped","ci_failed_commit":"@SHA@"}'|failed CI before
result-ci-waited|5:diag=premise1||record_of result '{"status":"stopped","rerun":"anytime"}'|-
gate-ci-failed|5:diag=premise1||record_of gate '{"commit":"@SHA@","result":"fail"}'|failed CI before (fail
gate-ci-passed|5:diag=premise1||record_of gate '{"commit":"@SHA@","result":"pass"}'|-
gate-ci-unreadable|5:diag=premise1||record_of gate 'x'|cannot be read, so it is not known whether
ci-failed-in-another-tree|5:diag=premise1||git -C "\$T" worktree add -q -b other "\$S/second" 2> /dev/null; record_of run '{"ci_failures":[{"sha":"@SHA@","result":"fail","at":"x"}]}' "\$S/second"|failed CI before (fail
EOT
rows_end

# ── block: the-clone-that-is-gone-for-good ──
pr_case clone-gone; open_pr 77 idd/5-x 5; clone_put 5 "$S/far/c5"; rm -rf "$S/far/c5"
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
FORGET=$(left_reason 77 | sed -n 's/.*forget it with: \(git config .*\) (it was put at .*/\1/p')
assert_eq "a clone that is gone: the reason has the command idd-clone.py names for it, whole" \
  "$(python3 "$PLUGIN/scripts/idd-clone.py" create 5 --repo-root "$T" 2>&1 | sed -n 's/.*forget it and run this again: \(git config .*\)$/\1/p')" "$FORGET"
assert_true "a clone that is gone: that command runs" '[ -n "$FORGET" ] && bash -c "$FORGET"'
run record --issue 9 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1; run report > /dev/null 2>&1; run start --path PR --review no > /dev/null 2>&1
assert_eq "a clone that is gone: once it is forgotten, the next run takes the pull request over" "5|77" "$(run next 2> /dev/null > "$S/out"; jget next < "$S/out")|$(jget pr < "$S/out")"
# the path of the repository is longer than a reason may be, and holds two spaces in a row: the command is not cut or changed
LONG="clone  gone/$(printf 'y%.0s' $(seq 1 150))/$(printf 'z%.0s' $(seq 1 160))"
pr_case "$LONG"; open_pr 77 idd/5-x 5; clone_put 5 "$S/far/c5"; rm -rf "$S/far/c5"
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2> "$S/err"
FORGET=$(python3 "$PLUGIN/scripts/idd-clone.py" create 5 --repo-root "$T" 2>&1 | sed -n 's/.*forget it and run this again: \(git config .*\)$/\1/p')
assert_true "a clone that is gone (a long path): the command is longer than 300 characters" '[ "${#FORGET}" -gt 300 ]'
WANT="forget it with: $FORGET (it was put at $S/far/c5; when it was moved, "
assert_grep "a clone that is gone (a long path): the run state has the command whole" "$WANT" "$(left_reason 77)"
assert_output_grep "a clone that is gone (a long path): next prints it whole" "$WANT" "$S/err"
run record --issue 9 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_output_grep "a clone that is gone (a long path): and so does the report" "$WANT" "$S/report.out"

# ── block: the-pull-requests-changed-by-a-person-meanwhile (rows) ──
echo "── a pull request that a person closed or changed while the run worked on it (#940) ──"
# spectra-scenario: idd-all-rest / a pull request is never made again / what a person did before the push
# name | what happens after the hand-out, D being the directory of #5 | the branch that is pushed | the reason, or - when the push is made
# WITH_GIT: a git that does $S/first before the push itself, as a person would between the last look and the push
WITH_GIT='printf "#!/bin/sh\\ncase \" \$* \" in *\" push \"*) sh \"$S/first\" ;; esac\\nexec git \"\$@\"\\n" > "$S/git"; chmod +x "$S/git"; export IDD_GIT="$S/git"'
while IFS='|' read -r name happens branch want; do
  this_row || continue
  pr_case "meanwhile-$name"; open_pr 77 idd/5-x 5; run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1
  D=$(dir_of 5); O=$(origin_of "$T"); git -C "$D" checkout -q --no-track -b idd/5-x origin/idd/5-x; init no > /dev/null 2>&1
  printf 'fixed\n' > "$D/fix.txt"; git -C "$D" add fix.txt; git -C "$D" commit -q -m "fix: address verify finding (#5)"
  printf 't\n' > "$S/title"; printf 'b\n' > "$S/body"; eval "$happens"
  WAS=$(git --git-dir "$O" for-each-ref); : > "$G/calls.log"
  python3 "$CS" push --cwd "$D" --repo "$REPO" --issue 5 --branch "$branch" --rest-token "$(run_token)" --base main --pr-title-file "$S/title" --pr-body-file "$S/body" > "$S/out" 2> "$S/err"; rc=$?
  unset IDD_GIT
  refute_grep_re "meanwhile ($name): no pull request is opened" '"pr", "create"' "$(cat "$G/calls.log")"
  if [ "$want" = - ]; then
    assert_eq "meanwhile ($name): the fix is pushed, and the same pull request gets the text" "0|pr: https://github.com/o/r/pull/77|$(git -C "$D" rev-parse HEAD)" "$rc|$(cat "$S/out")|$(git --git-dir "$O" rev-parse idd/5-x)"
    continue
  fi
  assert_exit "meanwhile ($name): the push is refused (exit 3)" 3 "$rc"
  assert_grep "meanwhile ($name): and says why" "$want" "$(cat "$S/err")"
  [ "$name" = deleted-at-the-push ] || assert_eq "meanwhile ($name): nothing on origin changed" "$WAS" "$(git --git-dir "$O" for-each-ref)"
  refute_grep_re "meanwhile ($name): nor does the text of a pull request" '"pr", "edit"' "$(cat "$G/calls.log")"
  case "$name" in deleted*) assert_eq "meanwhile ($name): the branch is not made again" "" "$(git --git-dir "$O" rev-parse -q --verify refs/heads/idd/5-x)" ;; esac
done <<'EOT'
nothing||idd/5-x|-
closed|echo '[]' > "$G/prs-open.json"|idd/5-x|PR #77 is not open any more
another-one|python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); p[0]["number"]=99; json.dump(p, open(sys.argv[1], "w"))' "$G/prs-open.json"|idd/5-x|PR #77 is not open any more
deleted|git --git-dir "$O" update-ref -d refs/heads/idd/5-x|idd/5-x|idd/5-x is not on origin any more
deleted-at-the-push|printf 'git --git-dir "%s" update-ref -d refs/heads/idd/5-x\n' "$O" > "$S/first"; eval "$WITH_GIT"|idd/5-x|git push failed
pushed-to|more_work "mine (#5)"|idd/5-x|someone else pushed to PR #77
labelled|printf '{"labels":[{"name":"hold"}]}' > "$G/pr-view-77.json"|idd/5-x|PR #77 has a label (hold)
draft|printf '{"draft":true}' > "$G/pr-view-77.json"|idd/5-x|PR #77 is a draft
base|printf '{"base":{"ref":"dev","sha":"0","repo":{"full_name":"o/r"}}}' > "$G/pr-view-77.json"|idd/5-x|PR #77 goes into dev, not into main
unread|: > "$G/pr-view-77.fail"|idd/5-x|could not read PR #77
changes-requested|printf '{"reviews":{"totalCount":1,"nodes":[{"author":{"login":"alice","__typename":"User"},"state":"CHANGES_REQUESTED"}]}}' > "$G/pr-people-77.json"|idd/5-x|PR #77 has a review by alice
bot-asks-for-changes|bot_review CHANGES_REQUESTED|idd/5-x|PR #77 has a review by rev that asks for changes
bot-reviewed|bot_review COMMENTED|idd/5-x|-
said-on-the-pr|printf '{"comments":{"totalCount":1,"nodes":[{"author":{"login":"alice","__typename":"User"}}]}}' > "$G/pr-people-77.json"|idd/5-x|PR #77 has a comment by alice
said-on-the-issue|said 5 bob "please stop" 2026-11-25T00:00:00Z|idd/5-x|bob commented on the issue
own-remark|said 5 tester "wait with this one" 2026-11-25T00:00:00Z|idd/5-x|this account commented on the issue
own-report|said 5 tester "## Verify: #5 — round 1" 2026-11-25T00:00:00Z|idd/5-x|-
people-unread|: > "$G/pr-people-77.fail"|idd/5-x|could not read the reviews and comments of PR #77
titled|set_pr 77 'title="[WIP] work"'|idd/5-x|its title says that it is not to be merged yet
other-branch|git -C "$D" branch idd/5-other|idd/5-other|#5 was handed out for PR #77 from idd/5-x, not from idd/5-other
EOT
rows_end

# ── block: the-skill-and-the-pull-requests ──
echo "── the skill, for an issue handed out for its open pull request (#940) ──"
# spectra-scenario: idd-all-rest / the text of a pull request says when it waits for a person / every text Phase 5 can write
LINE_SH=$(skill_part verify-line); MARK_SH=$(skill_part waits-mark)
assert_true "verify line: the skill has the two parts" '[ "$(printf "%s\n" "$LINE_SH" | grep -c VERIFY_LINE=)" = 7 ] && [ "$(printf "%s\n" "$MARK_SH" | grep -c .)" -ge 6 ]'
LINE_OF='cloud=$1; RUN_REVIEW=$2; VERIFY_STATE=$3; STOP_MODE_RUN=$4; STOP_MERGE=$5; GATE_OUT=$6; NEXT_OUT="{\"reason\":\"w\"}"; N=5; idd_is_cloud_session() { [ "$cloud" = yes ]; }; eval "$7"; eval "$8"; printf "%s" "$VERIFY_LINE"'
TO_FIX='"needs_decision":0,"rejected":0,"high_follow_up":0,"process_gaps":false'
ASKS1='"needs_decision":1,"rejected":0,"high_follow_up":0,"process_gaps":false'; ASKS2='"needs_decision":0,"rejected":1,"high_follow_up":0,"process_gaps":false'
ASKS3='"needs_decision":0,"rejected":0,"high_follow_up":1,"process_gaps":false'; ASKS4='"needs_decision":0,"rejected":0,"high_follow_up":0,"process_gaps":true'
while IFS='|' read -r cloud review state mode merge gate want; do
  TEXT=$(bash -c "$LINE_OF" _ "$cloud" "$review" "$state" "$mode" "$merge" "{$gate}" "$LINE_SH" "$MARK_SH")
  assert_eq "verify line (cloud $cloud, review $review, $state, stop mode $mode, merge $merge, $gate): a later rest run reads" "$want" "$(text_reads "$TEXT")"
done <<EOT
no|no|clean|none|yes||free
no|no|not_clean|early|yes|$TO_FIX|free
no|no|not_clean|none|no|$TO_FIX|free
no|no|not_clean|none|no|$ASKS1|waits
no|no|not_clean|none|no|$ASKS2|waits
no|no|not_clean|none|no|$ASKS3|waits
no|no|not_clean|none|no|$ASKS4|waits
no|no|not_clean|none|no||waits
no|no|not_clean|early|no|$TO_FIX|waits
no|no|clean|early|no||waits
no|no|clean, with Rejected findings|none|no||waits
no|no|clean, with something a person has to settle|none|no||waits
no|no|unparseable|none|no||waits
no|no|changed after Phase 4 (the newest report is not the round Phase 4 judged)|none|no|$TO_FIX|waits
no|yes|clean|none|yes||waits
no|yes|not_clean|none|no|$TO_FIX|waits
no|unknown|clean|none|yes||waits
no|unknown|not_clean|none|no|$TO_FIX|waits
no|yes|not_clean|early|yes|$TO_FIX|waits
yes|yes|clean|none|yes||waits
yes|no|clean|none|yes||waits
yes|yes|not_clean|none|no|$TO_FIX|waits
yes|no|not_clean|none|no|$TO_FIX|waits
yes|no|not_clean|early|yes|$TO_FIX|waits
EOT
# the texts of the versions before this change, word for word (idd-all at 6e97ade, idd-all before #392), and those other skills write today
while IFS='|' read -r want line; do
  assert_eq "earlier text: '$(printf '%s' "$line" | cut -c1-90)…' reads" "$want" "$(text_reads "$line")"
done <<'EOT'
free|Verify gate: not_clean, and stop mode early stops here with a merge (see the latest verify report on issue #5). /idd-all merges this PR next if CI and the close-stage guardrails pass; the findings left are listed in a follow-up issue.
free|Verify gate clean — see the verify report on issue #5. /idd-all merges this PR next if CI and the close-stage guardrails pass.
waits|Verify gate: not_clean (see the latest verify report on issue #5). /idd-all will not merge this PR; a person decides.
waits|Verify gate: clean, but stop mode early stops without a merge: a reason (see the latest verify report on issue #5). /idd-all will not merge this PR; a person decides.
waits|Verify gate clean — ready to merge → after merge, run /idd-close from a local session to finalize this issue. This run was made in a Claude Code cloud session: it never merges or closes, and its verify is Claude-only (the Codex leg did not run).
waits|Verify gate clean — ready to merge → after merge, run /idd-close to finalize this issue (this run carries --review: no automatic merge).
waits|- [x] **Verify-gated**: verify PASS — ready to merge → after merge, run /idd-close to finalize this issue (manual gate + closing summary; no auto-close trailer)
waits|- [x] **Verify-gated**: verify PASS — ready to merge → /idd-close #5 after merge
EOT
for skill in idd-implement idd-all-chain; do
  LINES=$(grep -F 'Verify-gated**: ' "$PLUGIN/skills/$skill/SKILL.md")
  assert_true "text of $skill: there is one that says who merges" '[ -n "$LINES" ]'
  assert_eq "text of $skill: it leaves the merge to a person" "waits" "$(text_reads "$LINES")"
done
# spectra-scenario: idd-all-rest / the text of an open pull request is kept / a second round over the same text
KEEP_SH=$(skill_part keep-pr-text)
KEPT='abort() { echo "ABORT $*"; exit 1; }; P5_REST=$1; PR_URL=$2; PR_LIST=$3; VERIFY_LINE=$4; PR_BODY=template; eval "$5"; printf "%s\n" "$PR_BODY"'
LIST='[{"html_url":"u1","body":"other"},{"html_url":"u2","body":"Refs #5\r\n\r\nBefore: $(touch x) `y`\r\n"}]'
ONE=$(bash -c "$KEPT" _ yes u2 "$LIST" "gate: first" "$KEEP_SH")
assert_eq "pull request text: what was there stays as it is, and the result comes after it" "$(printf 'Refs #5\n\nBefore: $(touch x) `y`\n\n<!-- idd-all:rest-verify -->\n## Verification (/idd-all rest)\ngate: first\n<!-- /idd-all:rest-verify -->')" "$ONE"
TWO=$(bash -c "$KEPT" _ yes u2 "$(python3 -c 'import json,sys; print(json.dumps([{"html_url": "u2", "body": sys.argv[1]}]))' "$ONE")" "gate: second" "$KEEP_SH")
assert_eq "pull request text: a second time only the result is replaced" "$(printf '%s\n' "$ONE" | sed 's/gate: first/gate: second/')" "$TWO"
# what a person writes below stays, in its place; without the end marker nothing is taken out, and the next result replaces its own section only
NOTE=$(printf '%s\n\n## Note\nHold: wait for the release on Monday' "$ONE")
assert_eq "pull request text: what a person added below stays" "$(printf '%s\n' "$NOTE" | sed 's/gate: first/gate: \\1 \& "second"/')" "$(text_over "$NOTE" 'gate: \1 & "second"')"
LOST=$(printf '%s\n' "$NOTE" | grep -vxF '<!-- /idd-all:rest-verify -->')
AFTER=$(text_over "$LOST" "gate: second")
assert_eq "pull request text: without the end marker all of it stays, and the result comes after it" "$(printf '%s\n\n<!-- idd-all:rest-verify -->\n## Verification (/idd-all rest)\ngate: second\n<!-- /idd-all:rest-verify -->' "$LOST")" "$AFTER"
assert_eq "pull request text: and the next one replaces that section, not what stands above it" "$(printf '%s\n' "$AFTER" | sed 's/gate: second/gate: third/')" "$(text_over "$AFTER" "gate: third")"
assert_eq "pull request text: a rest issue without an open pull request, and a run that names its issue, write their own text" "template|template" \
  "$(bash -c "$KEPT" _ yes "" "$LIST" g "$KEEP_SH")|$(bash -c "$KEPT" _ no u2 "$LIST" g "$KEEP_SH")"
# spectra-scenario: idd-all-rest / the skill goes on at the verify step / the text of the skill
REST=$(awk '/^## Rest mode/{f=1; print; next} f&&/^## /{exit} f' "$SKILL")
TAKE=$(printf '%s\n' "$REST" | awk '/^   \*\*接手 open PR 的那一張/{f=1} f&&/^   其餘的每一張/{exit} f')
assert_grep "skill: the row of next that names a pull request leads to that part" '`"pr": P, "resume_branch": B`' "$(printf '%s\n' "$REST" | grep -F '接手 open PR 的那一張')"
assert_grep "skill: it goes on on the branch of the pull request" '`RESUME_BRANCH` 為 `next` 印出的 `resume_branch`' "$TAKE"
assert_grep "skill: it looks at the questions and the premise again first" '`recheck`' "$TAKE"
assert_grep "skill: it leaves out the diagnosis and the implementation, and begins at the verify" "跳過 Phase 1 到 Phase 3b" "$TAKE"
assert_grep "skill: findings are fixed on that branch and verified again" "在這條 branch 上修，修好再 verify" "$TAKE"
assert_grep "skill: the close stage is the one of every other issue" "由同一個 close stage 合併並結案" "$REST"
assert_grep "skill: a list that cannot be read is not an empty one" "讀不到不等於沒有 PR" "$REST"
assert_eq "skill: no line merges a pull request by itself" "0" "$(grep -cE '^[^#`]*gh pr merge' "$SKILL")"

# ── block: the-skill ──
echo "── the skill ──"
# spec-example: idd-all-rest / the skill names the loop commands in order
STEP01=$(awk '/^#### Step 0\.1/{f=1} f&&/^#### Step 0\.2/{exit} f' "$SKILL")
REST=$(awk '/^## Rest mode/{f=1; print; next} f&&/^## /{exit} f' "$SKILL")
assert_grep "skill: Step 0.1 runs the argument classification" 'rest-queue.py" args' "$STEP01"
assert_grep_re "skill: Step 0.1 has a row for no positional argument" '^\| `/idd-all`[^|]*\| rest ' "$STEP01"
assert_grep_re "skill: Step 0.1 has a row for the word rest" '^\| `/idd-all rest`[^|]*\| rest ' "$STEP01"
refute_grep "skill: the two-way question is gone" "建新 issue 還是用既有 issue" "$(cat "$SKILL")"
assert_grep "skill: Step 0.1 says an unquoted description is one argument" "整段算一個引數" "$STEP01"
# spec-example: idd-existing-work-lookup / rest mode records existing work instead of acting on it
assert_grep "skill: the rest section does not take over existing work" 'existing work: ' "$REST"
assert_grep_re "skill: and every verdict other than clear is recorded so" '`verdict=clear` 以外的任何結果' "$REST"
assert_grep "skill: without a question" "不提問" "$(printf '%s\n' "$REST" | grep -F 'verdict=clear')"
STEP051=$(awk '/^#### Step 0\.5\.1/{f=1} f&&/^#### Step 0\.6/{exit} f' "$SKILL")
assert_grep "skill: Step 0.5.1 points at the rest rule" '## Rest mode' "$STEP051"
STOPS=$(printf '%s\n' "$REST" | awk '/^### 整個 run 停下/{f=1; next} f&&/^### /{exit} f' | grep -E '^\| ' | sed -n '2,$p')   # the header row is dropped; the |---| line never matches
assert_eq "skill: the whole-run stop table has six rows" "6" "$(printf '%s\n' "$STOPS" | grep -c '^| ')"
# spec-example: idd-all-rest / the skill handles a busy run (here and the current directory)
HERE_CWD=$(printf '%s\n' "$STOPS" | grep -E '^\| [^|]*`here`[^|]*以 1 結束[^|]*目前的目錄')
assert_eq "skill: one row is about a here that exits 1 because of the current directory" "1" "$(printf '%s\n' "$HERE_CWD" | grep -c '^| ')"
assert_grep "skill: that row calls stop" '`stop`' "$(printf '%s\n' "$HERE_CWD" | cut -d'|' -f3)"
assert_grep "skill: the here step sends the current directory to that row" "目前的目錄那一列" "$REST"
assert_grep "skill: Phase 5c runs no here between the close stage and /idd-close" 'close stage 與 `/idd-close` 之間不跑 `here`' "$(cat "$SKILL")"
# spec-example: idd-all-rest / the skill handles a busy run
BUSY=$(printf '%s\n' "$STOPS" | grep -E '以 4 結束')
assert_eq "skill: one row is about a command that exits 4" "1" "$(printf '%s\n' "$BUSY" | grep -c '^| ')"
assert_grep "skill: that row ends the invocation without stop or report" '不呼叫 `stop` 也不呼叫 `report`' "$BUSY"
assert_grep "skill: that row names the lock" "鎖" "$(printf '%s\n' "$BUSY" | cut -d'|' -f2)"
assert_grep "skill: and the token that is not the run's" "token 不是這個 run 的" "$(printf '%s\n' "$BUSY" | cut -d'|' -f2)"
assert_grep "skill: and a start without --take-over that finds an unfinished run" '`start` 沒帶 `--take-over`' "$(printf '%s\n' "$BUSY" | cut -d'|' -f2)"
assert_grep "skill: and an init of the close stage that exits 4" '`close-stage.py init`' "$(printf '%s\n' "$BUSY" | cut -d'|' -f2)"
assert_grep "skill: that row says not to call next again" '不再呼叫 `next`' "$BUSY"
assert_grep "skill: nor to take the run back" '不用 `start --take-over` 把它搶回來' "$BUSY"
assert_grep "skill: the here step says exit code 4 ends the invocation" "這一次的呼叫就此結束" "$(printf '%s\n' "$REST" | grep -F '它以 4 結束')"
assert_eq "skill: no sentence about a refused token sends the session back to step 3" "0" "$(printf '%s\n' "$REST" | tr '。；' '\n\n' | grep -F 'token 不是' | grep -c '回第 3 步')"
assert_grep "skill: a refused token is not a lost token" '不可以用 `--take-over` 搶回來' "$REST"
# spec-example: idd-all-rest / the skill ends when the report itself fails
FAILED_REPORT=$(printf '%s\n' "$STOPS" | grep -E '^\| [^|]*`report`[^|]*以 1 或 3 結束')
assert_eq "skill: one row is about the report that fails" "1" "$(printf '%s\n' "$FAILED_REPORT" | grep -c '^| ')"
assert_grep "skill: that row says to pass on what was printed" "已經印出" "$FAILED_REPORT"
assert_grep_re "skill: and to call neither stop nor report again" '不再呼叫 `stop` 或 `report`' "$FAILED_REPORT"
assert_grep "skill: the stop list says six cases" "只有這六種" "$REST"
# spec-example: idd-all-rest / the skill reports a failed start directly
# spec-example: idd-all-rest / the skill ends a refused run
FAILED_START=$(printf '%s\n' "$STOPS" | grep -E '^\| [^|]*`start`[^|]*以 3 結束')
assert_eq "skill: one row is about the start that fails before a run exists" "1" "$(printf '%s\n' "$FAILED_START" | grep -c '^| ')"
assert_grep "skill: that row says no run exists yet" "還沒有 run" "$FAILED_START"
assert_grep_re "skill: and to call neither stop nor report" '不呼叫 `stop` 與 `report`' "$FAILED_START"
assert_grep "skill: and to tell the user the reason" "告訴使用者" "$FAILED_START"
assert_grep "skill: a path that was only downgraded to is among its causes" "path 是降級來的" "$FAILED_START"
refute_grep "skill: and a working tree that is not clean is not" "乾淨" "$FAILED_START"
# spec-example: idd-all-rest / the skill goes on to the report when stop fails
STOP3=$(printf '%s\n' "$STOPS" | grep -E '^\| `next` 或 `record` 以 3 結束')
assert_eq "skill: one row is about next or record exiting 3" "1" "$(printf '%s\n' "$STOP3" | grep -c '^| ')"
assert_grep "skill: that row calls stop with the reason line" "照抄" "$STOP3"
assert_grep "skill: and goes on to the end when stop itself fails" '`stop` 自己也失敗時直接做「結束」一節' "$STOP3"
assert_grep "skill: gh authentication is part of that row" "gh" "$STOP3"
assert_grep_re "skill: stop case — the user interrupts, and nothing is recorded" '^\| 使用者中斷 \| 不必做任何事' "$STOPS"
refute_grep "skill: the old step 5 prose is gone" 'pull --ff-only -q' "$REST"
# spec-example: idd-all-rest / the skill runs the preflight steps once
FLOW=$(printf '%s\n' "$REST" | awk '/^### 流程/{f=1; next} f&&/^### /{exit} f')
L_STARTCMD=$(printf '%s\n' "$FLOW" | grep -n -F 'rest-queue.py" start' | head -1 | cut -d: -f1)
K=$(printf '%s\n' "$FLOW" | sed -n "1,${L_STARTCMD:-1}p" | grep -E '^[0-9]+\. ' | tail -1 | sed -E 's/^([0-9]+)\..*/\1/')   # the numbered step that calls start
STEP1=$(printf '%s\n' "$FLOW" | awk -v a="$((K - 1))" -v b="$K" '$0 ~ "^" a "\\. " {f=1} f && $0 ~ "^" b "\\. " {exit} f')   # the one before it
assert_true "skill: there is a numbered step before the one that calls start" '[ "${K:-0}" -ge 2 ] && [ -n "$STEP1" ]'
for step in '0\.2' '0\.3' '0\.35' '0\.5' '0\.6'; do
  assert_grep_re "skill: that step names Step $step" "Step $step([^0-9.]|\$)" "$STEP1"
done
assert_grep "skill: and says it runs once" "只做一次" "$(printf '%s\n' "$STEP1" | sed -n '1p')"
assert_grep "skill: the start invocation passes the path it resolved" '--path "$PATH_AXIS"' "$(printf '%s\n' "$REST" | grep -F 'rest-queue.py" start')"
assert_grep "skill: and the path that was asked for, so that a downgrade is seen" '--requested-path "$REQUESTED_PATH"' "$(printf '%s\n' "$REST" | grep -F 'rest-queue.py" start')"
assert_grep "skill: and the review flag of the invocation" '--review "$REVIEW_YN"' "$(printf '%s\n' "$REST" | grep -F 'rest-queue.py" start')"
# spec-example: idd-all-rest / the skill takes the review flag from next
RUN_STEP=$(printf '%s\n' "$FLOW" | awk '/^4\. /{f=1} f&&/^5\. /{exit} f')
assert_grep_re "skill: the review flag of an issue is the one next printed" '`REVIEW_YN`[^。]*`next` 印出的 `review`' "$RUN_STEP"
assert_grep "skill: and not a remembered one" "不從記憶" "$RUN_STEP"
# spec-example: idd-all-rest / the skill passes reasons on standard input
assert_grep "skill: record takes its reason on standard input" "--reason-stdin" "$(printf '%s\n' "$REST" | grep -F 'rest-queue.py" record')"
assert_grep "skill: and so does stop" "--reason-stdin" "$(printf '%s\n' "$REST" | grep -F 'rest-queue.py" stop')"
refute_grep "skill: no reason is passed as a shell argument in the rest section" "--reason '" "$REST"
# spec-example: idd-all-rest / Step 0.5 and Step 0.6 point at the rest rule
for step in "#### Step 0.5:" "#### Step 0.6:"; do
  assert_grep "skill: the first paragraph of $step names the rest section" '## Rest mode' "$(first_para "$step")"
  assert_grep "skill: and says a rest run does not resolve the path again" "不再重新解析" "$(first_para "$step")"
done
# spec-example: idd-all-rest / the skill's record command works as written
new skill-block 5 9
run start --path PR --review no > /dev/null 2>&1; run next > /dev/null
python3 - "$SKILL" > "$S/blocks.txt" <<'BLOCKS_PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
rest = text.split("\n## Rest mode", 1)[1].split("\n## ", 1)[0]
for fence in re.findall(r"^[ \t]*```bash\n(.*?)^[ \t]*```", rest, flags=re.S | re.M):
    if "--reason-stdin" in fence:
        print(fence, end="")
        print("#-- next block --")
BLOCKS_PY
awk '/^#-- next block --$/{n++; next} n==0' "$S/blocks.txt" | sed 's/<Stopped: 那一行>/Stopped: the price is $5 and `date` is not run/' > "$S/record.sh"
awk '/^#-- next block --$/{n++; next} n==1' "$S/blocks.txt" | sed 's/<原因>/the helper stopped/' > "$S/stop.sh"
OUT=$(cd "$S" && CLAUDE_PLUGIN_ROOT="$PLUGIN" REST_ROOT="$T" CWD="$(dir_of 5)" GITHUB_REPO="$REPO" N=5 TOKEN="$(token_of 5)" bash "$S/record.sh" 2>/dev/null)
assert_eq "skill: the record block, run as it is written, records exactly that line" 'Stopped: the price is $5 and `date` is not run' "$(printf '%s' "$OUT" | jget reason)"

OUT=$(cd "$S" && CLAUDE_PLUGIN_ROOT="$PLUGIN" REST_ROOT="$T" CWD="$(dir_of 5)" GITHUB_REPO="$REPO" TOKEN="$(run_token)" bash "$S/stop.sh" 2>/dev/null)
assert_eq "skill: and so does the stop block" "the helper stopped" "$(printf '%s' "$OUT" | jget stopped)"
# spec-example: idd-all-rest / the skill takes both review values from next
assert_grep_re "skill: REVIEW_FLAG of an issue follows the review next printed" '`REVIEW_FLAG`[^。]*`next`' "$RUN_STEP"
assert_grep "skill: the block that prepares the pull request text asks the close stage for the review flag of the rest run" 'rest-review' "$(grep -F 'REST_REVIEW=' "$SKILL")"
assert_grep "skill: Step 0.7 says a rest run does not go back to the original arguments" "rest mode 例外" "$(awk '/^#### Step 0.7:/{f=1} f&&/^#### Step 0.8|^### Phase 1/{exit} f' "$SKILL" | grep -F '原始引數')"
# spec-example: idd-all-rest / the skill says the flags are to be the same
RESUME_ROWS=$(printf '%s\n' "$STOPS" | grep -F '會接續')
assert_eq "skill: two rows of the stop table say a later command resumes the run" "2" "$(printf '%s\n' "$RESUME_ROWS" | grep -c '^| ')"
assert_eq "skill: and both say the flags are to be the same" "2" "$(printf '%s\n' "$RESUME_ROWS" | grep -c '旗標相同')"
assert_eq "skill: and both name --take-over" "2" "$(printf '%s\n' "$RESUME_ROWS" | grep -c -- '--take-over')"
assert_eq "skill: every line that says a later command within 24 hours resumes the run names --take-over" "0" \
  "$(grep -F '24 小時內' "$SKILL" | grep -F '接續' | grep -vc -- '--take-over')"
assert_eq "skill: every line that says a later command within 24 hours resumes the run says the flags are to be the same" "0" \
  "$(grep -F '24 小時內再下' "$SKILL" | grep -vc '旗標相同')"
assert_eq "skill: every line of the rest section about resuming within 24 hours says the flags are to be the same" "0" \
  "$(printf '%s\n' "$REST" | grep -F '24 小時內' | grep -F '接續' | grep -vc '旗標')"
# spec-example: idd-all-rest / the skill continues an issue in flight
FLIGHT=$(printf '%s\n' "$REST" | grep -F '"in_flight": true')
assert_eq "skill: one row is about an issue in flight" "1" "$(printf '%s\n' "$FLIGHT" | grep -c .)"
assert_grep "skill: an issue in flight with a Phase 6 result goes to record" "直接做第 5 步" "$FLIGHT"
assert_grep "skill: and it is continued in the dir that was printed" "在印出的 \`dir\` 裡接著做" "$FLIGHT"
assert_grep_re "skill: without a branch it starts again from Step 0.4" '`branch` 是 `null` 時[^。]*從 Step 0\.4 重新開始' "$FLIGHT"
assert_grep "skill: otherwise its interrupted phase is continued" "從中斷的那個 phase 接著做完" "$FLIGHT"
assert_grep "skill: and Step 0.5.1 is not run again" "不重跑 Step 0.5.1" "$FLIGHT"
for word in start phase close-stage; do assert_grep "skill: on the direct-commit path it goes by resume: $word" "\`$word\` " "${FLIGHT##*看 \`resume\`}"; done
assert_grep "skill: and the path of an issue is the one next printed" '都是 `next` 印出的 `path`' "$REST"
RECORD_STEP=$(printf '%s\n' "$FLOW" | grep -n -F 'rest-queue.py" record' | head -1 | cut -d: -f1)
assert_grep_re "skill: step 5 is the one that records" '^5\. 記下這一張的結果' "$(printf '%s\n' "$FLOW" | sed -n "1,${RECORD_STEP:-1}p" | grep -E '^[0-9]+\. ' | tail -1)"
# spec-example: idd-all-rest / the skill clears the unattended marker
RECORD5=$(printf '%s\n' "$FLOW" | awk '/^5\. /{f=1} f')
CLEAN5='close-stage.py" reset --cwd "$CWD" --issue "$N" --rest-token "$TOKEN" --finish yes'
L_CLR=$(printf '%s\n' "$RECORD5" | grep -n -F "$CLEAN5" | head -1 | cut -d: -f1)
L_BACK=$(printf '%s\n' "$RECORD5" | grep -n -F 'cd "$REST_ROOT"' | head -1 | cut -d: -f1)
L_REC=$(printf '%s\n' "$RECORD5" | grep -n -F 'rest-queue.py" record' | head -1 | cut -d: -f1)
assert_true "skill: the step that records cleans the issue up with reset --finish yes and its token, then goes back, then records" \
  "[ ${L_CLR:-0} -gt 0 ] && [ ${L_CLR:-0} -lt ${L_BACK:-0} ] && [ ${L_BACK:-0} -lt ${L_REC:-0} ]"
assert_grep "skill: it cleans up only when the here of that step exited 0" '[ "$rc" = 0 ] && ' "$(printf '%s\n' "$RECORD5" | grep -F "$CLEAN5")"
L_HERE5=$(printf '%s\n' "$RECORD5" | grep -n -F 'rest-queue.py" here' | head -1 | cut -d: -f1)
assert_true "skill: and that here is in the same block, before it" "[ ${L_HERE5:-0} -gt 0 ] && [ ${L_HERE5:-0} -lt ${L_CLR:-0} ]"
assert_grep "skill: a here that exits 1 there neither clears the marker nor runs the pipeline" "不清標記" "$(printf '%s\n' "$RECORD5" | grep -F '以 1 結束')"
assert_eq "skill: no line of the rest section clears a marker in another way" "0" "$(printf '%s\n' "$REST" | grep -c 'clear_unattended "')"
# every other line of the skill that clears the marker says that rest mode does not, but for the attended branch of
# Step 0.5, which a rest run (unattended) does not take
assert_eq "skill: every line that clears the marker outside the rest section names rest mode" "" \
  "$(grep -n 'clear_unattended "' "$SKILL" | grep -v 'rest mode' | grep -v -E '^[0-9]+:  clear_unattended "\$CWD"$')"
assert_eq "skill: and the one line left is the attended branch of Step 0.5" "else" \
  "$(grep -B1 -E '^  clear_unattended "\$CWD"$' "$SKILL" | head -1 | tr -d ' ')"
assert_grep "skill: the step that records the issue goes on to record when its reset exits 3" "清理的 \`reset\` 以 3 結束" "$(printf '%s\n' "$FLOW" | awk '/^5\. /{f=1} f')"
assert_grep "skill: Step 0.5.1 ends the invocation on a reset that exits 4, in a run that names the issue too" "不論 rest mode 或指名 issue 的 run" "$(awk '/^#### Step 0.5.1:/{f=1} f&&/^#### Step 0.6/{exit} f' "$SKILL")"
assert_grep "skill: the clean-up of Phase 6 names reset --finish yes for rest mode" 'rest mode 不在這裡 reset：改在下面 Cleanup 那一步，用一個指令 `reset --cwd "$CWD" --issue "$N" --rest-token "$TOKEN" --finish yes`' "$(cat "$SKILL")"
assert_grep "skill: and so does the abort duty" 'rest mode 不做上面兩項，改用一個指令 `close-stage.py reset --cwd "$CWD" --issue "$N" --rest-token "$TOKEN" --finish yes`' "$(cat "$SKILL")"
assert_grep "skill: Step 0.7 says that in rest mode an init that does not exit 0 does not let the issue go on" '[ "$rc" = 0 ] || [ "$REST_ROOT_OR_NONE" = none ] || {' "$(awk '/^#### Step 0.7:/{f=1} f&&/^### Phase 1/{exit} f' "$SKILL")"
assert_grep "skill: the step that runs where says that its code 1 records the issue" '以 1 結束：這一張的資料夾不在了' "$REST"
assert_grep "skill: a resumed close stage runs close-stage.py run again" '中斷的是 close stage（Phase 5c）時，再跑一次 `close-stage.py run`' "$REST"
assert_grep "skill: the scope is the closed list of six" 'rest 不防的事（封閉列舉，只有這六類' "$REST"
assert_grep "skill: the sixth class is a take-over while the earlier session still runs a phase" '6. 原本的 session 還在跑某一張的 phase' "$REST"
assert_grep "skill: the fifth class is a change to the directory of an issue between two commands" '5. rest 的兩個指令**之間**，有人或另一個程序改 issue 資料夾（clone）的 git 設定' "$REST"
assert_grep "skill: the rest section names where the takeover went" "#566" "$REST"
assert_grep "skill: the description says once per run" "每張在一次 run 裡只試一次" "$(sed -n '1,12p' "$SKILL")"
assert_grep "skill: a run that names an issue does not create rest_run" "指名 issue 的 run 不建 \`rest_run\`" "$(cat "$SKILL")"
assert_grep "skill: and the task line itself says so" "指名 issue 的 run 不建這一項" "$(grep -F 'TaskCreate(name="rest_run"' "$SKILL")"
assert_grep "skill: Step 0.1 names the word last" '`last`' "$STEP01"
for f in "$PLUGIN/MANIFESTO.md" "$PLUGIN/README.md" "$PLUGIN/skills/idd-issue/SKILL.md"; do
  refute_grep_re "docs: no bare /idd-all with only a flag as an example of one issue in $(basename "$(dirname "$f")")/$(basename "$f")" 'idd-all --(pr|no-pr)' "$(cat "$f")"
done
assert_grep "skill: outside text is not put into a shell argument" "不放進 shell 的引數" "$REST"
refute_grep_re "skill: no reason template in double quotes" '--reason "<' "$REST"
CLASSROWS=$(printf '%s\n' "$REST" | grep -E '^\| `(outsider|tracker|unreadable|needs-person|parked|blocked|meeting|verified|candidate)` ')
assert_eq "skill: the class table has the nine classes" "9" "$(printf '%s\n' "$CLASSROWS" | grep -c '^| ')"
assert_eq "skill: in the order of the decision table" "outsider tracker unreadable needs-person parked blocked meeting verified candidate" "$(printf '%s\n' "$CLASSROWS" | sed -E 's/^\| `([a-z-]+)`.*/\1/' | tr '\n' ' ' | sed 's/ $//')"
assert_grep "skill: the mode is resolved once" '只問一次' "$REST"
PHASE6=$(awk '/^### Phase 6/{f=1} f&&/^#### /{exit} f' "$SKILL")
assert_grep "skill: Phase 6 sends a rest run back to the rest section" '## Rest mode' "$PHASE6"
for sub in start next where here record stop report; do
  assert_true "skill: the rest section calls $sub" "[ -n \"\$(line_of 'rest-queue.py\" $sub')\" ]"
done
L_START=$(line_of 'rest-queue.py" start'); L_NEXT=$(line_of 'rest-queue.py" next')
L_RECORD=$(line_of 'rest-queue.py" record'); L_REPORT=$(line_of 'rest-queue.py" report')
L_STOP=$(line_of 'rest-queue.py" stop'); L_HERE=$(line_of 'rest-queue.py" here'); L_WHERE=$(line_of 'rest-queue.py" where')
assert_true "skill: start comes before next" "[ ${L_START:-0} -gt 0 ] && [ ${L_START:-0} -lt ${L_NEXT:-0} ]"
assert_true "skill: next comes before where" "[ ${L_NEXT:-0} -gt 0 ] && [ ${L_NEXT:-0} -lt ${L_WHERE:-0} ]"
assert_true "skill: where comes before here" "[ ${L_WHERE:-0} -gt 0 ] && [ ${L_WHERE:-0} -lt ${L_HERE:-0} ]"
assert_true "skill: here comes before record" "[ ${L_HERE:-0} -gt 0 ] && [ ${L_HERE:-0} -lt ${L_RECORD:-0} ]"
assert_true "skill: report comes last" "[ ${L_REPORT:-0} -gt ${L_RECORD:-0} ] && [ ${L_REPORT:-0} -gt ${L_STOP:-0} ]"
assert_eq "skill: no line of the skill calls settle" "0" "$(grep -c 'rest-queue.py" settle' "$SKILL")"
# spec-example: idd-all-rest / the skill runs each issue in its directory
RUN4=$(printf '%s\n' "$FLOW" | awk '/^4\. /{f=1} f&&/^5\. /{exit} f')
cat > "$WORK/fences.py" <<'FENCES_PY'   # a file first: bash 3.2 cannot parse backquotes in a here-document in $(...) (#785)
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
rest = text.split("\n## Rest mode", 1)[1].split("\n## ", 1)[0]
step = rest.split("\n4. ", 1)[1].split("\n5. ", 1)[0]
for i, fence in enumerate(re.findall(r"^[ \t]*```bash\n(.*?)^[ \t]*```", step, flags=re.S | re.M)):
    print(f"#-- block {i} --"); print(fence, end="")
FENCES_PY
FENCES4=$(python3 "$WORK/fences.py" "$SKILL")
CDBLOCK=$(printf '%s\n' "$FENCES4" | awk '/^#-- block 0 --$/{f=1; next} /^#-- block /{f=0} f')
HEREBLOCK=$(printf '%s\n' "$FENCES4" | awk '/^#-- block 1 --$/{f=1; next} /^#-- block /{f=0} f')
assert_grep "skill: the first block of step 4 sets CWD from the output of where" 'CWD="$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/rest-queue.py" where' "$CDBLOCK"
assert_eq "skill: no line of the rest section sets CWD to a value written between angle brackets" "0" "$(printf '%s\n' "$REST" | grep -cE 'CWD="?<')"
assert_grep "skill: and changes to it, ending the command when that fails" 'cd "$CWD" ||' "$CDBLOCK"
refute_grep "skill: and does not run here in the same block" 'rest-queue.py" here' "$CDBLOCK"
assert_grep "skill: the next block runs here with the token" '--token "$TOKEN"' "$HEREBLOCK"
assert_grep "skill: and the directory of the issue" '--cwd "$CWD"' "$HEREBLOCK"
refute_grep "skill: and does not change the directory" 'cd ' "$HEREBLOCK"
assert_grep_re "skill: step 4 says to run here again before Phase 2, Phase 3, Phase 4, Phase 5 and Phase 6" 'Phase 2[^。]*Phase 3[^。]*Phase 4[^。]*Phase 5[^。]*Phase 6[^。]*here' "$RUN4"
assert_grep "skill: the step that records runs here first" "再跑一次第 4 步的 \`here\`" "$(printf '%s\n' "$FLOW" | awk '/^5\. /{f=1} f' | sed -n '1p')"
assert_grep "skill: and ends the invocation on 4" "\`here\` 或清理的 \`reset\` 以 4 結束：照下面「整個 run 停下」的最後一列結束這一次的呼叫" "$(printf '%s\n' "$FLOW" | awk '/^5\. /{f=1} f')"
assert_grep "skill: and that a here that fails on the current directory stops the whole run" "整個 run 停下" "$(printf '%s\n' "$RUN4" | grep -F '目前的目錄')"
for sub in start next where record stop report; do
  assert_grep "skill: the $sub invocation is given the directory the run was started in" '--cwd "$REST_ROOT"' "$(printf '%s\n' "$REST" | grep -F "rest-queue.py\" $sub")"
done
for sub in next where here record stop report; do
  assert_grep "skill: the $sub invocation carries the token of the run" '--token "$TOKEN"' "$(printf '%s\n' "$REST" | grep -F "rest-queue.py\" $sub")"
done
# spec-example: idd-all-rest / the skill keeps the token of the run
STEP2=$(printf '%s\n' "$FLOW" | awk '/^2\. /{f=1} f&&/^3\. /{exit} f')
assert_grep "skill: the step that calls start sets REST_ROOT to the top of the repository" 'REST_ROOT="$(git -C "$CWD" rev-parse --show-toplevel)"' "$STEP2"
assert_grep "skill: and says to keep the token: line in the task list of the run" '`token: ` 那一行' "$STEP2"
assert_grep "skill: in the task description" "task 描述" "$STEP2"
assert_grep "skill: a start that exits 4 ends the invocation" "這一次的呼叫就此結束" "$(printf '%s\n' "$STEP2" | grep -F '以 4 結束')"
assert_grep "skill: start --take-over is for a user who asks for the run to be taken over" "使用者在這次對話裡說要接手" "$STEP2"
assert_grep "skill: a lost token is told to the user" "告訴使用者" "$(printf '%s\n' "$RUN4" | grep -F 'token 弄丟了')"
assert_grep "skill: and taken over only when the user asks" '使用者說要接手時，才' "$(printf '%s\n' "$RUN4" | grep -F 'token 弄丟了')"
refute_grep "skill: no permission to take a run over because this invocation lost its token" "後來把 token 弄丟了" "$(cat "$SKILL")"
STEP07=$(awk '/^#### Step 0.7:/{f=1} f&&/^#### Step 0.8|^### Phase 1/{exit} f' "$SKILL")
assert_grep "skill: Step 0.7 ends the invocation when init exits 4" '[ "$rc" != 4 ] || {' "$STEP07"
# the block itself, run in a shell that has only the values the block names: init's code 4 ends it, whichever shell
# variables of rest mode were lost; any other code ends it in rest mode and lets a run that names the issue go on
B07=$(printf '%s\n' "$STEP07" | awk '/^```bash/{f=1; next} f&&/^```/{exit} f')
STUB="$WORK/step07-stub"; mkdir -p "$STUB/scripts" "$STUB/bin"
cat > "$STUB/scripts/close-stage.py" <<'STUBEOF'
import os, sys
open(os.environ["STUB_LOG"], "a").write(sys.argv[1] + "\n")
open(os.path.join(os.path.dirname(os.environ["STUB_LOG"]), "args"), "w" if sys.argv[1] == "init" else "a").write(" ".join(sys.argv[1:]) + "\n")
inits = open(os.environ["STUB_LOG"]).read().split().count("init")
if sys.argv[1] == "settle-merge":
    print(os.environ.get("STUB_SETTLE") or '{"status": "none"}'); sys.exit(int(os.environ.get("STUB_SETTLE_RC", "0")))
if sys.argv[1] == "reset":
    sys.exit(int(os.environ.get("STUB_RESET_RC", "0")))
sys.exit((int(os.environ["STUB_RC"]) if inits == 1 else int(os.environ.get("STUB_RC2", "0"))) if sys.argv[1] == "init" else 0)
STUBEOF
printf '#!/bin/sh\necho main\n' > "$STUB/bin/gh"; chmod +x "$STUB/bin/gh"
PYDIR=$(dirname "$(command -v python3)")
assert_true "skill: the Step 0.7 block was found" '[ -n "$B07" ]'
step07 4; assert_exit "Step 0.7 block: init exits 4 and every value of rest mode is lost: the block exits 4" 4 "$?"
assert_eq "Step 0.7 block: and it runs no reset" "init" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
step07 4 /r 0123; assert_exit "Step 0.7 block: init exits 4 in rest mode: the block exits 4" 4 "$?"
assert_eq "Step 0.7 block: and it runs no reset" "init" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
step07 64 /r 0123; assert_exit "Step 0.7 block: init exits 64 in rest mode: the block exits 64" 64 "$?"
assert_eq "Step 0.7 block: and it runs no reset" "init" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
step07 64; assert_exit "Step 0.7 block: init exits 64 in a run that names the issue: the run goes on" 0 "$?"
assert_eq "Step 0.7 block: and it runs reset" "init reset" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
# spec-example: idd-all-rest / a run that names the issue settles an earlier run before it records its own
step07 3; assert_eq "Step 0.7 block: init exits 3, nothing to settle: init runs again and the run goes on (#668)" "0|init settle-merge init" "$?|$(ran)"
SETTLE='{"status": "not-merged", "pr": 9}'; step07 3; assert_eq "Step 0.7 block: the earlier merge did not happen: init runs again with the flags of this call (#668)" "0|init settle-merge init" "$?|$(ran)"
SETTLE='{"status": "merged", "closes": true}'; step07 3; assert_eq "Step 0.7 block: the earlier pull request is merged: the block exits 10 and runs nothing more (#668)" "10|init settle-merge" "$?|$(ran)"
SETTLE='{"status": "unsettled", "reason": "PR #9 cannot be read"}'; SETTLE_RC=3; step07 3; assert_eq "Step 0.7 block: it cannot be read whether a merge happened: the block exits 3, no reset, no second init (#668)" "3|init settle-merge" "$?|$(ran)"
assert_grep "Step 0.7 block: the line it stops with holds the reason settle-merge gave (#668)" "cannot be settled now: PR #9 cannot be read" "$(tail -1 "$STUB/out")"
SETTLE_RC=4; step07 3; assert_eq "Step 0.7 block: settle-merge exits 4: the block exits 4 (#668)" "4|init settle-merge" "$?|$(ran)"
SETTLE=; SETTLE_RC=; SETTLE='{"status": "merged", "closes": true}'; step07 3 /r 0123; assert_eq "Step 0.7 block: init exits 3 in rest mode, the pull request is merged: settled, the block exits 10 (#668)" "10|init settle-merge" "$?|$(ran)"
assert_grep "Step 0.7 block: and settle-merge was given the token of the run" "settle-merge --cwd $WORK/x --repo o/r --issue 5 --merged-branch delete --rest-token 0123" "$(cat "$STUB/args")"
SETTLE='{"status": "not-merged"}'; step07 3 /r 0123; assert_eq "Step 0.7 block: init exits 3 in rest mode, not merged: init runs again and the issue goes on (#668)" "0|init settle-merge init" "$?|$(ran)"
SETTLE=; RC2=3; step07 3 /r 0123; assert_eq "Step 0.7 block: init exits 3 twice in rest mode: the block exits 3, no reset (#668)" "3|init settle-merge init" "$?|$(ran)"; RC2=
step07 64 /r 0123; assert_eq "Step 0.7 block: init exits 64 in rest mode: the block exits 64 and settles nothing (#668)" "64|init" "$?|$(ran)"
mkdir -p "$WORK/x/.claude/.idd/state"; : > "$WORK/x/.claude/.idd/state/idd-all-run-5.json"
RC2=3; step07 3; assert_eq "Step 0.7 block: init fails again after the settling: the block exits 3 and the run does not go on (#668)" "3|init settle-merge init" "$?|$(ran)"
RC2=; step07 64; assert_eq "Step 0.7 block: init exits 64 and an earlier record is still there after reset: the block exits 3 (#668)" "3|init reset" "$?|$(ran)"
RC2=; rm -r "$WORK/x/.claude"
RESET_RC=4; step07 64; assert_eq "Step 0.7 block: init exits 64 and reset exits 4: the block exits 4 (#668)" "4|init reset" "$?|$(ran)"; RESET_RC=
step07_at "" 0; assert_exit "Step 0.7 block: an empty CWD stops it with an error" 1 "$?"
assert_eq "Step 0.7 block: and it runs nothing" "" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
step07_at "/r/.claude/worktrees/rest-5" 64; assert_exit "Step 0.7 block: a run that names the issue in a folder a rest run left, init exits 64: the run goes on (r17 #9)" 0 "$?"
assert_eq "Step 0.7 block: and it runs reset" "init reset" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
step07_at "/r/.claude/worktrees/rest-5" 4; assert_exit "Step 0.7 block: init exits 4 at the place of the directory of an issue: the block exits 4" 4 "$?"
assert_eq "Step 0.7 block: and it runs no reset" "init" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
refute_grep_re "skill: Step 0.7 does not tell rest mode by the path of the folder" 'AT_REST_PLACE' "$STEP07"
STEP04=$(awk '/^#### Step 0.4:/{f=1} f&&/^#### Step 0.5:/{exit} f' "$SKILL")
B04=$(printf '%s\n' "$STEP04" | awk '/^```bash/{f=1; next} f&&/^```/{exit} f')
assert_true "skill: Step 0.4 has a block" '[ -n "$B04" ]'
assert_grep "skill: and it runs close-stage.py place, with the issue when it is known" 'close-stage.py" place --cwd "$CWD" "${ISSUE_ARG[@]}"' "$B04"
step04 4; assert_exit "Step 0.4 block: place exits 4: the block exits 4" 4 "$?"
step04 0; assert_exit "Step 0.4 block: place exits 0: the block goes on" 0 "$?"
assert_eq "Step 0.4 block: and it ran place" "place" "$(tr '\n' ' ' < "$STUB/log" | sed 's/ $//')"
L_PLACE=$(grep -n -F 'close-stage.py" place --cwd "$CWD" "${ISSUE_ARG[@]}"' "$SKILL" | head -1 | cut -d: -f1)
L_MARK=$(grep -n -F 'mark_unattended "$CWD" "idd-all"' "$SKILL" | head -1 | cut -d: -f1)
assert_true "skill: the place check comes before the marker of Step 0.5" "[ ${L_PLACE:-0} -gt 0 ] && [ ${L_PLACE:-0} -lt ${L_MARK:-0} ]"
assert_grep "skill: and its reset is given the token of a rest run" '"${REST_TOKEN_ARG[@]}"' "$(printf '%s\n' "$STEP07" | grep -F 'close-stage.py" reset')"
assert_eq "skill: every close-stage.py reset of the skill names the token of a rest run" "0" "$(grep -F 'close-stage.py' "$SKILL" | grep -F ' reset --cwd' | grep -vc -e '--rest-token' -e 'REST_TOKEN_ARG')"
assert_eq "skill: no line of the skill holds next --take-over" "0" "$(grep -c 'next --take-over' "$SKILL")"
assert_grep "skill: Step 0.7 gives init the token of a rest run" '--rest-token "$REST_TOKEN_OR_NONE"' "$(awk '/^#### Step 0.7:/{f=1} f&&/^#### Step 0.8|^### Phase 1/{exit} f' "$SKILL")"
assert_grep "skill: Phase 5c gives run the token of a rest run" 'REST_TOKEN_ARG=(--rest-token' "$(grep -F 'REST_TOKEN_ARG=' "$SKILL")"
assert_grep "skill: and passes it to run" '"${REST_TOKEN_ARG[@]}"' "$(grep -F 'close-stage.py" run --cwd' "$SKILL")"

# spec-example: idd-all-rest / the skill takes the directory from where
new 'where-$(touch made-by-the-path)' 5 9
begin
printf '%s\n' "$CDBLOCK" > "$S/cd.sh"; printf 'pwd -P\n' >> "$S/cd.sh"
OUT=$(cd "$S" && CLAUDE_PLUGIN_ROOT="$PLUGIN" REST_ROOT="$T" GITHUB_REPO="$REPO" N=5 TOKEN="$(run_token)" bash "$S/cd.sh" 2> "$S/cd.err" | tail -1)
assert_eq "skill: the cd block, run as it is written in a run whose path holds a command, ends in the directory of #5" "$(dir_of 5)" "$OUT"
assert_true "skill: and nothing in the path was run" '[ -z "$(find "$WORK" -name made-by-the-path 2> /dev/null)" ]'
assert_grep "skill: step 4 says the sub-skills are still given --cwd" '子 skill 照樣帶 `--cwd "$CWD"`' "$RUN4"
# spec-example: idd-all-rest / no text describes the removed step between two issues
for f in "$SKILL" "$PLUGIN/CLAUDE.md" "$PLUGIN/references/parallel-orchestration.md" "$PLUGIN/references/working-tree-writers.md" "$PLUGIN/../../docs/commands.md"; do
  name=$(basename "$f")
  assert_eq "docs ($name): no rest-queue.py settle and no \`settle\`" "0" "$(grep -c -e 'rest-queue.py" settle' -e 'rest-queue.py settle' -e '`settle`' "$f")"
  assert_eq "docs ($name): no sentence about rest mode speaks of between two issues" "0" "$(grep -i 'rest' "$f" | grep -ci 'between two issues\|兩張之間')"
  assert_eq "docs ($name): no pointer file" "0" "$(grep -ci 'pointer file\|idd-all-rest-run' "$f")"
done
assert_eq "docs (CHANGELOG.md): no pointer file" "0" "$(grep -ci 'pointer file\|idd-all-rest-run' "$PLUGIN/CHANGELOG.md")"
CMDS="$PLUGIN/../../docs/commands.md"
refute_grep "docs (commands.md): a rest run does not need a clean working tree" "needs the working tree clean" "$(cat "$CMDS")"
refute_grep "docs (commands.md): and nothing says not to work in it" "Do not work in the same working tree" "$(cat "$CMDS")"
# spec-example: idd-all-rest / the skill says that the starting working tree is not used
assert_grep "skill: a rest run does not work in the working tree it was started in" "rest 不在啟動它的那個工作樹裡做事" "$REST"
assert_grep "skill: and a person may go on working there" "人或別的 session 也可以繼續在那裡工作" "$REST"

# ── one reading of the rest run's state ──
# spec-example: idd-all-rest / the review flag of a rest run has one reader
new rr-none 5 9
assert_eq "rest-review: no rest run and no record: off" "off" "$(rest_review "$T")"
flight5 rr-yes yes bare; init yes > /dev/null 2>&1
assert_eq "rest-review: review yes, #5 in flight, recorded with the rest root: on" "on" "$(rest_review)"
assert_eq "rest-review: the same run asked where it was started: elsewhere" "elsewhere" "$(rest_review "$T")"
flight5 rr-no no
assert_eq "rest-review: review no, #5 in flight, recorded with the rest root: off" "off" "$(rest_review)"
assert_eq "rest-review: the same run asked where it was started: elsewhere" "elsewhere" "$(rest_review "$T")"
flight5 rr-norecord no bare
assert_eq "rest-review: #5 in flight and no record in its directory: elsewhere" "elsewhere" "$(rest_review)"
# #911: an issue in flight for longer than a day writes nothing, and the run is there all the same
for flag in yes:on no:off; do
  flight5 "rr-old-${flag%:*}" "${flag%:*}" bare; init "${flag%:*}" > /dev/null 2>&1
  set_state 's["updated_at"] = "2020-01-01T00:00:00Z"'; age "$(state_file)" 25
  assert_eq "rest-review: review ${flag%:*}, the named run wrote nothing for 25 hours: ${flag#*:}" "${flag#*:}" "$(rest_review)"
  assert_eq "rest-review: the same run asked where it was started, where no issue names it: off" "off" "$(rest_review "$T")"
done
for lacks in version path default; do
  flight5 "rr-lacks-$lacks" no
  set_state "s.pop('$lacks')"
  assert_eq "rest-review: a recent state without $lacks, review false: unreadable" "unreadable" "$(rest_review)"
  run start --path PR --review no > /dev/null 2>&1; assert_exit "rest-review: and start stops on the same file" 3 "$?"
  python3 "$CS" run --cwd "$D" --repo "$REPO" --issue 5 > "$S/run.out" 2>&1
  assert_output_grep "rest-review: and the close stage stays at verified for it" "is there but cannot be used" "$S/run.out"
done
flight5 rr-not-json no
printf '{"review": fal' > "$(state_file)"
assert_eq "rest-review: a recent file that is not JSON: unreadable" "unreadable" "$(rest_review)"
flight5 rr-link no
mv "$(state_file)" "$S/real.json"; ln -s "$S/real.json" "$(state_file)"
assert_eq "rest-review: a state file that is a symbolic link to a usable state with review off: unreadable" "unreadable" "$(rest_review)"
run start --path PR --review no > /dev/null 2>&1; assert_exit "rest-review: and start stops on that link too" 3 "$?"
flight5 rr-reported no
run report > /dev/null 2>&1
assert_eq "rest-review: the run was ended by report after the issue was recorded: unreadable" "unreadable" "$(rest_review)"
flight5 rr-moved no
mv "$D" "$S/moved"; ln -s "$S/moved" "$D"
assert_eq "rest-review: the directory moved to U with a link at its place, asked in U: unreadable" "unreadable" "$(rest_review "$S/moved")"
rm "$D"; mv "$S/moved" "$D"
# spec-example: idd-all-rest / the close stage sees a rest run from anywhere in its working tree
new anywhere 3 5
run start --path PR --review yes > /dev/null 2>&1; run next > /dev/null 2>&1; run record --issue 3 --reason x > /dev/null 2>&1; run next > /dev/null 2>&1
assert_eq "anywhere: #5 is in flight, after #3 was recorded" "5" "$(run next 2> /dev/null | jget next)"
mkdir -p "$T/sub" "$(dir_of 5)/sub"
ANY=("$T/sub" "$(dir_of 5)/sub" "$(dir_of 3)")
UPPER="$(dirname "$T")/TREE"   # T is …/tree: the same folder on a file system that does not tell letter case apart
if [ -d "$UPPER" ] && [ "$(cd "$UPPER" && pwd -P)" != "$T" ] && [ "$(ls -di "$UPPER" | cut -d' ' -f1)" = "$(ls -di "$T" | cut -d' ' -f1)" ]; then ANY+=("$UPPER"); fi
for at in "${ANY[@]}"; do
  init no "$at" none > /dev/null 2>&1; rc=$?
  want=64; case "$at" in "$(dir_of 5)/sub"|"$(dir_of 3)") want=4 ;; esac   # a directory the run made, or below it: the one decision first
  assert_exit "anywhere ($(basename "$at")): init --rest-root none exits $want" "$want" "$rc"
  assert_eq "anywhere ($(basename "$at")): and writes no run state there" "no" "$(runstate "$at")"
  assert_eq "anywhere ($(basename "$at")): rest-review prints elsewhere" "elsewhere" "$(rest_review "$at")"
done
# ── block: the-direct-commit-path ──
echo "── a rest run on the direct-commit path (#583) ──"
# spec-example: idd-all-rest / a rest run on the direct-commit path
CS="$PLUGIN/scripts/close-stage.py"
new direct 5 9
begin_direct; D=$(dir_of 5); D9=$(dir_of 9)
assert_output_grep "direct: start says which path the run is on, and where the commits of an issue that stops stay" "path: direct-commit — no pull request" "$S/start.out"
assert_output_grep "direct: and that a clean issue is pushed, not merged" "pushed to the default branch and closed" "$S/start.out"
assert_eq "direct: nothing committed yet: next prints #5 in flight, no branch of its own, the path and 0 commits ahead" "5|true|null|direct-commit|0|start" "$(nextf next in_flight branch path ahead resume)"
commit_in "$D" one.txt "one (#5)"; commit_in "$D" two.txt "two (#5)"; TIP=$(git -C "$D" rev-parse HEAD)
assert_eq "direct: two commits that were not pushed: next hands out the same directory again and says 2" "5|true|$D|2|phase" "$(nextf next in_flight dir ahead resume)"
run start --path direct-commit --requested-path direct-commit --review no --take-over > /dev/null 2>&1
assert_eq "direct: after a take-over as well" "5|true|$D|2" "$(nextf next in_flight dir ahead)"
assert_eq "direct: and the commits are there as they were" "$TIP" "$(git -C "$D" rev-parse HEAD)"
init_on direct-commit direct-commit attended > /dev/null 2>&1
printf '{"status": "stopped", "push_attempted": true}\n' > "$D/.claude/.idd/state/idd-all-result-5.json"
assert_eq "direct: a push that was started there: the close stage is run again" "2|close-stage" "$(nextf ahead resume)"
printf '{"status": "stopped", "push_attempted": "refused"}\n' > "$D/.claude/.idd/state/idd-all-result-5.json"
assert_eq "direct: a push that origin refused is not one" "2|phase" "$(nextf ahead resume)"
python3 "$CS" reset --cwd "$D" --issue 5 --rest-token "$(run_token)" --finish yes > /dev/null 2>&1; assert_exit "direct: the clean-up of #5 exits 0" 0 "$?"
run record --issue 5 --reason "verify gate: not_clean" > /dev/null 2>&1
assert_eq "direct: the clean-up and record leave the commits in the directory" "$TIP" "$(git -C "$D" rev-parse main)"
assert_eq "direct: #9 is handed out in a directory of its own, with the path" "9|false|$D9|direct-commit" "$(nextf next in_flight dir path)"
assert_eq "direct: which is at the commit of origin, without the commits of #5" "$(git -C "$T.origin.git" rev-parse main)" "$(git -C "$D9" rev-parse HEAD)"
assert_true "direct: and does not have them at all" '! git -C "$D9" cat-file -e "$TIP" 2> /dev/null'
mkdir -p "$D9/.claude/.idd/state"; printf '{}\n' > "$D9/.claude/.idd/state/idd-all-run-9.json"
assert_eq "direct: no commit yet, and its run is recorded there: it is not started over" "0|phase" "$(nextf ahead resume)"
rm "$D9/.claude/.idd/state/idd-all-run-9.json"
commit_in "$D9" nine.txt "nine (#9)"; git -C "$D9" push -q origin main 2> /dev/null
assert_eq "direct: the push of #9 brought one commit to origin, its own" "nine (#9)" "$(git -C "$T.origin.git" log --format=%s "$(git -C "$D9" rev-parse HEAD~1)..main")"
assert_eq "direct: once pushed, #9 is 0 commits ahead" "9|0" "$(nextf next ahead)"
git -C "$D9" update-ref -d refs/remotes/origin/main
assert_eq "direct: commits that cannot be counted are null, not 0, and it is not started over" "9|null|phase" "$(nextf next ahead resume)"
git -C "$D9" fetch -q origin 2> /dev/null; echo CLOSED > "$G/state-9"; run record --issue 9 > /dev/null 2>&1
run report > "$S/report.out" 2>&1
IDS=$(git -C "$D" rev-list --abbrev-commit -2 HEAD | paste -sd, - | sed 's/,/, /')
assert_grep "direct: the report names the two commits of #5 that were not pushed, under #5" "    commits there that were not pushed: 2 — $IDS" "$(entry_of 5)"
refute_grep "direct: and not under #9" "not pushed" "$(entry_of 9)"
assert_eq "direct: and says so of no other issue" "1" "$(grep -c 'commits there that were not pushed' "$S/report.out")"
assert_true "direct: both directories are still there" '[ -d "$D/.git" ] && [ -d "$D9/.git" ]'
list_dirs > "$S/dirs.out" 2>&1
assert_grep_re "direct: the list of the directories counts them as well" 'commits that no remote-tracking ref of the directory holds: 1 — main \(2\)$' "$(dirs_part "$D")"
issues 5; run start --path direct-commit --requested-path direct-commit --review no > /dev/null 2>&1
assert_eq "direct: a later run does not take up an issue whose directory is there" "true" "$(run next 2> /dev/null | jget done)"
assert_grep "direct: it is recorded as existing work, with the directory" "existing work: directory $D" "$(attempt 5 reason)"

# spec-example: idd-all-rest / a resumed run keeps its path
new direct-resume 5 9; begin_direct; cp "$(state_file)" "$S/before.json"
run start --path PR --review no --take-over > /dev/null 2> "$S/err"; assert_exit "path kept: a direct-commit run is not taken over with the PR path (exit 3)" 3 "$?"
assert_output_grep "path kept: the reason names both paths" "is on the direct-commit path, and this command resolved to PR" "$S/err"
require "path kept: and nothing is changed" cmp -s "$S/before.json" "$(state_file)"
new pr-resume 5 9; begin
run start --path direct-commit --requested-path direct-commit --review no --take-over > /dev/null 2> "$S/err"; assert_exit "path kept: nor a PR run with direct-commit (exit 3)" 3 "$?"
assert_eq "path kept: on the PR path next prints the path and no count" "5|PR|<missing>" "$(nextf next path ahead)"

# a push whose outcome is open is not called unpushed: the report says how it is settled
new direct-open-push 5; begin_direct; D=$(dir_of 5); commit_in "$D" one.txt "one (#5)"; TIP=$(git -C "$D" rev-parse HEAD); mkdir -p "$D/.claude/.idd/state"
printf '{"status": "stopped", "push_attempted": true, "push_to": "%s"}\n' "$TIP" > "$D/.claude/.idd/state/idd-all-result-5.json"
run record --issue 5 --reason x > /dev/null 2>&1; run report > "$S/report.out" 2>&1
assert_grep "direct, open push: the report says so under the issue, and how to go on" "a push of $(printf '%s' "$TIP" | cut -c1-7) from there was started, and it is not known whether it landed" "$(entry_of 5)"
refute_grep "direct, open push: and does not call the commit unpushed" "were not pushed" "$(entry_of 5)"

# a run nobody ended with its report: the next start says what it left
new direct-forgotten 5; begin_direct; commit_in "$(dir_of 5)" one.txt "one (#5)"
set_state 'import time; s["updated_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 25 * 3600))'
run start --path PR --review no > "$S/start.out" 2>&1; assert_exit "direct, forgotten: a new run starts" 0 "$?"
assert_grep_re "direct, forgotten: and says first which commits the earlier one left unpushed" '^    commits there that were not pushed: 1 — [0-9a-f]+$' "$(cat "$S/start.out")"

# ── block: rest-review-and-a-fifo (serial) ──
# the reader is ended after 5 s: one that starts late would fail the check without having waited on the FIFO
new rr-fifo 5 9
mkdir -p "$T/.claude/.idd/state"; mkfifo "$(state_file)"
# the reader runs as a direct child with its output in a file, so a reader that waits on the FIFO is ended after
# 5 seconds and the test fails; it does not wait with it (a command substitution would wait for the reader's pipe)
python3 "$CS" rest-review --cwd "$T" --repo "$REPO" --issue 5 > "$S/fifo.out" 2> /dev/null & P=$!
( sleep 5; kill "$P" 2> /dev/null ) > /dev/null 2>&1 & W=$!
wait "$P" 2> /dev/null; kill "$W" 2> /dev/null
OUT=$(cat "$S/fifo.out")
assert_eq "rest-review: a FIFO at the place of the state: unreadable, without waiting" "unreadable" "$OUT"
# ── block: the-skill-2 ──
assert_eq "skill: the two lines of Phase 5 are the call and the line that uses its answer" "2" "$(grep -F -A1 'REST_REVIEW=$(python3' "$SKILL" | grep -c 'REST_REVIEW')"
new p5-none 5 9
assert_eq "phase 5: no rest run leaves the review of the issue as it is" "no" "$(phase5 "$T")"
flight5 p5-on yes bare; init yes > /dev/null 2>&1
assert_eq "phase 5 (on): the close stage reads on" "on" "$(rest_review)"
assert_eq "phase 5: a rest run with review that has the issue in flight makes it a review" "yes" "$(phase5)"
flight5 p5-off no
assert_eq "phase 5: a rest run without review leaves it as it is" "no" "$(phase5)"
assert_eq "phase 5: the same run, with the pipeline in the wrong place, makes it a review" "yes" "$(phase5 "$T")"
flight5 p5-unreadable no
printf '{"review": fal' > "$(state_file)"
assert_eq "phase 5: a recent state that cannot be used makes it a review" "yes" "$(phase5)"
PHASE5=$(grep -F 'REST_REVIEW=' "$SKILL")
assert_grep "skill: Phase 5 asks the close stage what the rest run says" 'close-stage.py" rest-review' "$PHASE5"
assert_eq "skill: and no line of the skill reads the rest run's state file with jq" "0" "$(grep -F 'idd-all-rest.json' "$SKILL" | grep -c 'jq ')"

# ── two requirements of other capabilities that #478 touched (each to point at idd-all-rest) ──
# spec-example: idd-all-chain / DFS vs BFS queue order with a single spawn
CHAIN="$PLUGIN/skills/idd-all-chain/SKILL.md"
POP=$(grep -F 'QUEUE=("${QUEUE[@]:1}")' "$CHAIN" | sed 's/ *#.*$//')
PUSH=$(awk '/# Push semantics dispatch/{f=1; next} f{print} f&&/^ *fi$/{exit}' "$CHAIN")
assert_eq "chain: one line of the skill pops the front of the queue" "1" "$(printf '%s\n' "$POP" | grep -c .)"
assert_eq "chain: the skill's push block is the five lines after its comment" "5" "$(printf '%s\n' "$PUSH" | grep -c .)"
assert_eq "chain, DFS: #44 is popped, the spawn goes to the front and is next" "44|X 45 50|X" "$(queue_after dfs)"
assert_eq "chain, BFS: #44 is popped, the spawn goes to the back and #45 is next" "44|45 50 X|45" "$(queue_after bfs)"

# spec-example: idd-pr-hitl-modes / the skill asks once in rest mode for the whole run
PRE=$(grep -F 'Step 0.5 只做解析' "$SKILL")
assert_grep "skill: in rest mode pr_policy: ask is asked once, in the preflight step" '`pr_policy: ask` 在這裡只問一次' "$PRE"
assert_grep "skill: the question names both paths, for the whole run" "整個 run 走 PR path 還是 direct-commit" "$PRE"
assert_grep "skill: Step 0.5 says rest does not resolve the path again for each issue" "不再重新解析 path 與 interaction" "$(grep -F '**rest mode（`## Rest mode`）**' "$SKILL")"

# ── block: every-process-the-suite-started (serial) ──
# The last block of the file, and serial: it runs after every other block has ended, and reads what the watcher wrote
# in all of them (lib.sh gives every block a log of its own in one folder, and spawn_bad and spawn_ok read the folder).
# spec-example: idd-all-rest / every process the helpers start goes without GIT_CONFIG (row 1, this suite)
assert_eq "every process rest-queue.py and close-stage.py started in this suite got an environment without GIT_CONFIG" "" "$(spawn_bad)"
assert_true "and the watcher saw starts of both helpers (it was on)" '[ "$(spawn_ok rest-queue.py)" -ge 100 ] && [ "$(spawn_ok close-stage.py)" -ge 100 ]'

print_summary "rest-queue"
