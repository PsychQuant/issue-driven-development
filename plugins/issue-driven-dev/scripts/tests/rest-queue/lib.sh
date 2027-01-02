# lib.sh — what the suites of rest-queue.py share (#478): a scenario (a repository with an origin, and GitHub's
# answers), the helper's commands, and the states the directory of an issue can be in. Sourced after
# ../../lib/assert-helpers.sh; fake-gh.py and scenario.py are beside this file.
RQT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RQ="$RQT/../../rest-queue.py"
PLUGIN="$(cd "$RQT/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-all/SKILL.md"
# Every block of run_parallel.py runs these lines, so each has a sandbox of its own (#452): no GIT_* variable of the
# caller is left, GIT_CONFIG (#667) among them, git reads no configuration of this machine, and the EXIT trap removes
# it all, also a folder a test left that cannot be listed. A case that is about one of those variables sets its own.
. "$RQT/../../lib/git-fixture-helpers.sh"
git_fixture_setup
: > "$GIT_CONFIG_GLOBAL"   # no identity there: next carries the user.name it finds at the starting tree into each clone
WORK=$(git_fixture_mktemp) || exit 1
export IDD_CLOSE_STAGE_TEST=1 IDD_GH="$RQT/fake-gh.py"
# Every process the two helpers start in this suite is watched (../spawn-audit/sitecustomize.py, #667): the log gets one
# line for each, and the suite ends by reading it. Python finds the watcher on PYTHONPATH when a helper starts.
# Under run_parallel.py (#593) every block is a process of its own with a $WORK of its own: the runner names one folder
# for the whole run in IDD_RQ_AUDIT_DIR, each block (and each row of a table) writes its log there, and the check at the
# end of the suite reads every log of the folder. Run as one shell, there is the one log in $WORK.
SPAWN_LOGS=
[ -z "${IDD_RQ_BLOCK:-}" ] || [ ! -d "${IDD_RQ_AUDIT_DIR:-}" ] || SPAWN_LOGS="$IDD_RQ_AUDIT_DIR"
export IDD_SPAWN_AUDIT="$WORK/spawn-audit.log" PYTHONPATH="$RQT/../spawn-audit${PYTHONPATH:+:$PYTHONPATH}"
[ -z "$SPAWN_LOGS" ] || IDD_SPAWN_AUDIT="$SPAWN_LOGS/$IDD_RQ_BLOCK${IDD_RQ_ROW:+.row-$IDD_RQ_ROW}.log"
: > "$IDD_SPAWN_AUDIT"
spawn_all() { # → every line the watcher wrote: in this shell, or under the runner in every block that has run
  # A log that is not a readable file, or a read that fails, is a BAD line too: grep would read nothing and find no BAD (#756)
  { [ -f "$IDD_SPAWN_AUDIT" ] && [ -r "$IDD_SPAWN_AUDIT" ]; } || { echo "BAD the log of the watcher cannot be read"; return; }
  if [ -n "$SPAWN_LOGS" ]; then find "$SPAWN_LOGS" -type f -name '*.log' -exec cat {} + || echo "BAD a log of the watcher cannot be read"
  else cat "$IDD_SPAWN_AUDIT" || echo "BAD the log of the watcher cannot be read"; fi
}
spawn_bad() { # → the starts that were not allowed, counted; a search that fails (grep exit 2) is reported, not read as clean
  local all bad rc
  all=$(spawn_all)
  if bad=$(printf '%s\n' "$all" | grep '^BAD '); then rc=0; else rc=$?; fi
  [ "$rc" -le 1 ] || { echo "BAD the log of the watcher could not be searched (grep exit $rc)"; return; }
  [ -z "$bad" ] || printf '%s\n' "$bad" | LC_ALL=C sort | uniq -c
}
spawn_ok() { spawn_all | grep -c "^OK ${1:-}" || true; }                       # [helper] → how many allowed starts were seen
export GIT_TERMINAL_PROMPT=0 \
  GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
REPO=o/r
SHIM="$WORK/shim"; mkdir -p "$SHIM"
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$RQT/fake-gh.py" > "$SHIM/gh"
/bin/chmod u+x "$SHIM/gh"
export PATH="$SHIM:$PATH"   # scripts/check-existing-work.sh, which next asks, calls gh by name
WORK=$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$WORK")   # the paths next prints are real paths

ci_config() { # dir json → the untracked .claude/.idd/local.json of dir, as the CI gate accepts it
  (umask 022; mkdir -p "$1/.claude/.idd"; printf '%s\n' "$2" > "$1/.claude/.idd/local.json")
}
git_tree() { # dir → a clone of a bare origin whose main holds a.txt; the run state is ignored. The origin is at
            # dir.origin/o/r.git (an absolute path whose last two names are the repository, which the origin check of
            # both helpers takes for github.com/o/r under the test suite), and dir.origin.git is a link to it
  git_fixture_init "$1.origin/o/r.git" --bare -b main && ln -s "$1.origin/o/r.git" "$1.origin.git"
  git_fixture_init "$1" -b main
  printf '.claude/.idd/state/\n.claude/.idd/local.json\n' >> "$1/.git/info/exclude"
  ci_config "$1" '{"ci":{"mode":"remote"}}'   # start begins no run without a configured CI gate (#856)
  printf 'a\n' > "$1/a.txt"
  git -C "$1" add a.txt && git -C "$1" commit -q -m init
  git -C "$1" remote add origin "$(origin_of "$1")" && git -C "$1" push -q -u origin main 2>/dev/null
}
origin_of() { printf '%s' "$1.origin/o/r.git"; }   # dir → the URL of the origin of git_tree dir
new() { # name issue-spec… → S (scenario dir), G (gh answers), T (working tree, a git clone with an origin)
  S="$WORK/$1"; G="$S/gh"; T="$S/tree"; shift
  mkdir -p "$G"
  git_tree "$T"
  export FAKE_GH_DIR="$G"
  python3 "$RQT/scenario.py" "$G" "$@"
}
# what idd-diagnose leaves is written by the real writer, with gh and curl replaced on PATH
STUB="$WORK/stub"; mkdir -p "$STUB"
cat > "$STUB/gh" <<'GHSTUB'
#!/usr/bin/env bash
case "${1:-}" in
  issue) case "${GH_STUB_MODE:-empty}" in
           empty)    printf '{"body":"no attachment here","comments":[]}\n' ;;
           with_url) printf '{"body":"spec: https://github.com/user-attachments/files/123/spec.docx ok","comments":[]}\n' ;;
         esac ;;
  auth)  echo stub-token ;;
  *)     echo "gh stub: unhandled: $*" >&2; exit 1 ;;
esac
GHSTUB
cat > "$STUB/curl" <<'CURLSTUB'
#!/usr/bin/env bash
out=""; while [ $# -gt 0 ]; do [ "$1" = "-o" ] && out="$2"; shift; done
[ -n "$out" ] && printf 'attachment bytes\n' > "$out"
CURLSTUB
chmod +x "$STUB/gh" "$STUB/curl"
download() { # issue [dir] [mode] → process-attachments.sh download, run from dir (default: the working tree)
  (cd "${2:-$T}" && PATH="$STUB:$PATH" GH_STUB_MODE="${3:-empty}" IDD_CALLER=idd-diagnose \
     bash "$PLUGIN/scripts/process-attachments.sh" download "$1" --repo "$REPO" > /dev/null 2>&1)
}
reason_shape() { # label file → the reason line fits the limit and says what to do next before any detail
  assert_true "$1: the reason fits the limit for a reason" "[ \"\$(sed 's/^rest-queue: //' '$2' | wc -m | tr -d ' ')\" -le 301 ]"
  assert_grep_re "$1: and says what to do next before git's words or any path" 'then run the same /idd-all command again \(same flags\)( \(.*\))?$' "$(cat "$2")"
}
kept_of() { # issue → the kept entries of that attempt in the run state, as compact JSON
  python3 -c 'import json,sys; a=[x for x in json.load(open(sys.argv[1]))["attempts"] if x["issue"]==int(sys.argv[2])][0]; print(json.dumps(a.get("kept", []), separators=(",",":")))' "$(state_file)" "$1"
}
remote_ahead() { # origin/main gets one commit the working tree does not have
  git clone -q "$T.origin.git" "$S/other" 2>/dev/null && printf 'b\n' > "$S/other/b.txt" \
    && git -C "$S/other" add b.txt && git -C "$S/other" commit -q -m remote && git -C "$S/other" push -q origin main 2>/dev/null
}
stand_in_check() { # json → next runs from a copy of the helper beside a stand-in for the existing-work check (#954): S/copy/calls gets
  # the issues of each call on a line. json: {"<issue>": [what it says the first time it is asked about it, the second, …]}, the
  # last one from then on, clear for any other: clear, blocked (by an open pull request), named (by one that only the issue names), merged (by a merged one), merged-unread (by a merged
  # one, and whether the issue was reopened could not be read), resume (its branch), fail (a read about this issue failed), limit
  # (a list was cut), limit-beside (the same, and the reason goes on with a pull request that is only shown), die (the next that asked is killed). "shared": the calls, counted from 1, in which a read for all of them failed
  mkdir -p "$S/copy/lib"; cp "$RQ" "$S/copy/rest-queue.py"; cp -R "$PLUGIN/scripts/lib/." "$S/copy/lib/"
  cp "$PLUGIN/scripts/idd-ci-gate.sh" "$S/copy/idd-ci-gate.sh"; printf '%s' "$1" > "$S/copy/says"; : > "$S/copy/calls"
  printf 'exec python3 "$0.py" "$@"\n' > "$S/copy/check-existing-work.sh"
  cat > "$S/copy/check-existing-work.sh.py" <<'PY'
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
ns = [a for a in sys.argv[1:] if a.isdigit()]
before = open(os.path.join(here, "calls")).read().split("\n")
with open(os.path.join(here, "calls"), "a") as fh:
    fh.write(" ".join(ns) + "\n")
says, errors, limits, issues = json.load(open(os.path.join(here, "says"))), [], [], {}
shared = len(before) in says.get("shared", [])   # a file that ends in a newline splits into one more
FOUND = {"blocked": ("blocked", {"kind": "E1", "ref": "PR #9%s", "own": False}), "named": ("blocked", {"kind": "E7", "ref": "PR #9%s", "own": False, "trusted": True}),
         "merged": ("blocked", {"kind": "E3", "ref": "PR #9%s", "excused": False}),
         "merged-unread": ("blocked", {"kind": "E3", "ref": "PR #9%s", "excused": False, "events_unread": True}),
         "resume": ("resume", {"kind": "E4", "ref": "branch idd/%s-x"})}
if shared:
    errors.append("gh pr list --state merged failed: HTTP 502")
for n in ns:
    turns = says.get(n, ["clear"])
    what = turns[min(sum(n in line.split() for line in before), len(turns) - 1)]
    if what == "die":
        os.kill(os.getppid(), 9)
        sys.exit(1)
    verdict, ev = FOUND.get(what, ("unknown" if what in ("fail", "limit", "limit-beside") or shared else "clear", None))
    ev = [dict(ev, ref=ev["ref"] % n)] if ev else []
    why = {"fail": "could not read issue #%s" % n, "limit": "a list reached its limit (100); older ones were not checked"}.get(what.split("-beside")[0], errors[0] if shared else "")
    why = "%s (%s)" % (ev[0]["ref"], ev[0]["kind"]) if ev else why
    errors += ["gh issue view %s failed" % n] if what == "fail" else ["gh api events for #%s failed" % n] if what == "merged-unread" else [why] if what.startswith("limit") and why not in errors else []
    limits += [why] if what.startswith("limit") and why not in limits else []
    why += "; PR #98 (E7, shown only)" if what == "limit-beside" else ""
    issues[n] = {"verdict": verdict, "reason": why, "evidence": ev}
print(json.dumps({"errors": errors, "limits": limits, "issues": issues}))
PY
}
copy_next() { python3 "$S/copy/rest-queue.py" next --cwd "$T" --repo "$REPO" --token "$(run_token)" 2> /dev/null; }   # next of that copy
calls() { tr '\n' '|' < "$S/copy/calls"; }                                    # → the issues of each call of the stand-in
recorded() { # → "issue outcome" of every attempt in the run state, as recorded
  python3 -c 'import json,sys; print(", ".join("%d %s" % (x["issue"], x["outcome"]) for x in json.load(open(sys.argv[1]))["attempts"]))' "$(state_file)"; }
issues() { python3 "$RQT/scenario.py" "$G" "$@"; }   # replace the open issues of the current scenario
rq() { python3 "$RQ" "$@"; }
NO_TOKEN_YET=000000000000000000000000   # a well-formed token that is no run's: what a command gets before any start
TEST_TOKEN=00112233445566778899aabb      # the token of a state that write_state writes by hand
run_token() { # → the token the last start of this scenario printed (or write_state stored)
  cat "$S/token" 2> /dev/null || printf '%s' "$NO_TOKEN_YET"
}
token_of() { run_token; }   # one token per run: every issue of a run has the run's
run() { # subcommand args… → rest-queue.py at T; start keeps the token it prints, and every command that takes one is
        # given it unless the call names one
  local sub="$1" out rc tok; shift
  case "$sub" in
    start)
      out=$(rq start --cwd "$T" --repo "$REPO" "$@"); rc=$?
      tok=$(printf '%s\n' "$out" | sed -n 's/^token: \([0-9a-f]\{24\}\)$/\1/p' | head -1)
      [ -n "$tok" ] && printf '%s' "$tok" > "$S/token"
      [ -n "$out" ] && printf '%s\n' "$out"
      return "$rc" ;;
    next|where|recheck|record|stop|report)
      case " $* " in *" --token "*) ;; *) set -- "$@" --token "$(run_token)" ;; esac ;;
  esac
  rq "$sub" --cwd "$T" --repo "$REPO" "$@"
}
here_in() { # directory issue [token] → here, run in that directory
  (cd "$1" && python3 "$RQ" here --cwd "$1" --repo "$REPO" --issue "$2" --token "${3:-$(run_token)}")
}
jget() { # dotted.key → the value as compact JSON (strings unquoted); <missing> when absent
  python3 -c '
import json, sys
v = json.loads(sys.stdin.read() or "{}")
for k in sys.argv[1].split("."):
    v = v.get(k, "<missing>") if isinstance(v, dict) else "<missing>"
print(v if isinstance(v, str) else json.dumps(v, separators=(",", ":")))' "$1"
}
state_file() { printf '%s' "$T/.claude/.idd/state/idd-all-rest.json"; }
stash0() { # key → that key of the first stash in the JSON on standard input
  python3 -c '
import json, sys
s = (json.loads(sys.stdin.read() or "{}").get("stashes") or [{}])[0]
v = s.get(sys.argv[1], "<missing>")
print(v if isinstance(v, str) else json.dumps(v, separators=(",", ":")))' "$1"
}
write_state() { # hours-since-last-activity attempts-json
  mkdir -p "$T/.claude/.idd/state"
  python3 - "$(state_file)" "$1" "$2" <<'PY'
import hashlib, json, sys, time
path, hours, attempts = sys.argv[1], float(sys.argv[2]), json.loads(sys.argv[3])
stamp = lambda t: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(t))
at = time.time() - hours * 3600
for a in attempts:
    a.setdefault("handed_at", stamp(at)); a.setdefault("recorded_at", stamp(at)); a.setdefault("reason", "")
    a.setdefault("dir", None); a.setdefault("made", False); a.setdefault("left", "none" if a["outcome"] else None)
top = path[:-len("/.claude/.idd/state/idd-all-rest.json")]
json.dump({"version": 7, "repo": "o/r", "path": "PR", "default": "main", "origin": top + ".origin/o/r.git", "review": False, "started_at": stamp(at - 60), "updated_at": stamp(at),
           "token_digest": hashlib.sha256(b"00112233445566778899aabb").hexdigest(), "attempts": attempts, "stop": None}, open(path, "w"))
PY
  printf '%s' "$TEST_TOKEN" > "$S/token"
}

# ── the directory of an issue ──
dir_of() { printf '%s' "$T/.claude/worktrees/rest-$1"; }
EDITS=".claude/.idd/$(printf 'arch%s' ive)"   # where idd-edit-helper.py keeps earlier versions of corrected GitHub text
ROUTING=".claude/.idd/routing-stats.jsonl"
begin() { run start --path PR --review no > /dev/null 2>&1; run next > /dev/null 2>&1; }   # a new run, the first candidate handed out
attempt() { # issue key → that key of the attempt in the run state (strings as they are, the rest as compact JSON)
  python3 -c '
import json, sys
a = [x for x in json.load(open(sys.argv[1]))["attempts"] if x["issue"] == int(sys.argv[2])][0]
v = a.get(sys.argv[3], "<missing>")
print(v if isinstance(v, str) else json.dumps(v, separators=(",", ":"), ensure_ascii=False))' "$(state_file)" "$1" "$2"
}
pushed() { # the directory of #5 on its branch idd/5-x with one commit, pushed
  local d; d=$(dir_of 5)
  git -C "$d" checkout -q -b idd/5-x && printf 'w\n' > "$d/w.txt" && git -C "$d" add w.txt \
    && git -C "$d" commit -q -m "work (#5)" && git -C "$d" push -q -u origin idd/5-x 2>/dev/null
}
snap() { tar -C "$WORK" -cf "$WORK/$1.tar" "$1"; }                          # a scenario as it is now …
restore() { # … and brought back to that, at the same place. Unpacking makes new folders, so the device and inode next
  # recorded for each directory it handed out are set to those of the folder unpacked at its place: the folder the
  # scenario saved is still the folder the run made (r16 #12). A folder a scenario replaced is not one next recorded.
  rm -rf "${WORK:?}/$1"; tar -C "$WORK" -xf "$WORK/$1.tar"
  find "$WORK/$1" -path '*/.claude/.idd/state/idd-all-rest.json' -type f | while IFS= read -r f; do
    python3 - "$f" "$WORK/$1.tar" <<'PY' || true
import json, os, sys
p = sys.argv[1]
try:
    s = json.load(open(p))
except Exception:
    sys.exit(0)
changed = False
for a in s.get("attempts", []) if isinstance(s, dict) else []:
    d = a.get("dir") if isinstance(a, dict) else None
    if isinstance(a, dict) and isinstance(a.get("ident"), list) and isinstance(d, str) and os.path.isdir(d):
        st = os.stat(d)
        a["ident"] = [st.st_dev, st.st_ino]; changed = True
if changed:
    json.dump(s, open(p, "w"))
PY
  done
}

# The rows of the example "what becomes of a directory": one function per row, run with D set to the directory of #5.
s_pushed()     { pushed; }
s_manifest()   { pushed; mkdir -p "$D/.claude/.idd/attachments/issue-5"; printf '{"t":1}\n' > "$D/.claude/.idd/attachments/issue-5/_manifest.json"
                 git -C "$D" add -f .claude/.idd/attachments; git -C "$D" commit -q -m "manifest (#5)"; git -C "$D" push -q origin idd/5-x 2>/dev/null
                 printf '{"t":2}\n' > "$D/.claude/.idd/attachments/issue-5/_manifest.json"; }
s_attachment() { pushed; mkdir -p "$D/.claude/.idd/attachments/issue-5"; printf 'bytes\n' > "$D/.claude/.idd/attachments/issue-5/spec.docx"; }
s_ignored()    { pushed; printf 'build/\n' >> "$D/.git/info/exclude"; mkdir -p "$D/build"; printf 'bin\n' > "$D/build/out.bin"; }
s_nothing()    { :; }
s_on_main()    { printf 'w\n' > "$D/w.txt"; git -C "$D" add w.txt; git -C "$D" commit -q -m "work (#5)"; }   # the direct-commit path: a commit on the default branch, not pushed (#583)
s_unpushed()   { git -C "$D" checkout -q -b idd/5-x; printf 'w\n' > "$D/w.txt"; git -C "$D" add w.txt; git -C "$D" commit -q -m "work (#5)"; }
s_changed()    { pushed; printf 'changed\n' >> "$D/a.txt"; }
s_untracked()  { pushed; printf 'n\n' > "$D/notes.txt"; }
s_stash()      { pushed; printf 'changed\n' >> "$D/a.txt"; git -C "$D" stash -q; }
s_tag_local()  { pushed; git -C "$D" tag idd-5-verified; }
s_tag_pushed() { pushed; git -C "$D" tag idd-5-verified; git -C "$D" push -q origin idd-5-verified 2>/dev/null; }
s_tag_moved()  { pushed; git -C "$D" tag idd-5-verified main; git -C "$D" push -q origin idd-5-verified 2>/dev/null
                 git -C "$D" tag -f idd-5-verified idd/5-x > /dev/null; }   # origin has the tag at another commit
s_worktree()   { pushed; git -C "$D" worktree add -q "$S/second" -b side 2>/dev/null; }
s_edits()      { pushed; printf '%s/\n' "$EDITS" >> "$D/.git/info/exclude"; mkdir -p "$D/$EDITS/edits"; printf 'old text\n' > "$D/$EDITS/edits/c1.md"; }
s_parked()     { pushed; mkdir -p "$D/.git/spectra-app/changes/x"; printf 'p\n' > "$D/.git/spectra-app/changes/x/proposal.md"; }
s_deleted()    { pushed; git -C "$T.origin.git" branch -q -D idd/5-x; }   # pushed, then deleted on origin (as after a squash merge)
s_assume()     { pushed; git -C "$D" update-index --assume-unchanged a.txt; printf 'hidden\n' >> "$D/a.txt"; }
s_skip()       { pushed; git -C "$D" update-index --skip-worktree a.txt; printf 'hidden\n' >> "$D/a.txt"; }
s_index()      { pushed; printf 'not an index' > "$D/.git/index"; }
s_detached()   { git -C "$D" checkout -q --detach; printf 'w\n' > "$D/w.txt"; git -C "$D" add w.txt; git -C "$D" commit -q -m "no branch (#5)"; }
s_routing()    { pushed; mkdir -p "$D/.claude/.idd"; printf '{"n":2}\n{"n":3}\n' > "$D/$ROUTING"; }   # a routing log stays in the directory
# the states of the directory of #5 that the tests make (record leaves each of them as it is)
LEAVE_NAMES="pushed manifest attachment ignored nothing on_main unpushed changed untracked stash tag_local tag_pushed tag_moved worktree edits parked detached deleted assume skip index routing"

leave_row() { # name → record leaves the directory in the state s_<name> as it is, and the run goes on
  local name="$1" OUT rc
  new "leave-$name" 5 9; begin; D=$(dir_of 5); "s_$name"
  python3 "$RQT/treecheck.py" whole "$D" > "$S/dir-before.txt"
  OUT=$(run record --issue 5 --reason x 2> "$S/err"); rc=$?
  assert_exit "record leaves the directory ($name): record exits 0" 0 "$rc"
  python3 "$RQT/treecheck.py" whole "$D" > "$S/dir-after.txt"
  require "record leaves the directory ($name): its files, index, branches, tags and stash are as they were" cmp -s "$S/dir-before.txt" "$S/dir-after.txt"
  assert_eq "record leaves the directory ($name): record prints it" "$D" "$(printf '%s' "$OUT" | jget dir)"
  assert_true "record leaves the directory ($name): no routing log reached the working tree the run was started in" '[ ! -e "$T/$ROUTING" ]'
  assert_eq "record leaves the directory ($name): the following next hands out the next candidate" "9" "$(run next 2> /dev/null | jget next)"
}
leave_rows() { local name; for name in $LEAVE_NAMES; do leave_row "$name"; done; }

# ── the list of the directories (rest-queue.py dirs, #597) ──
list_dirs() { rq dirs --cwd "$T" --repo "$REPO"; }
dirs_part() { # path [file] → the lines the list prints under that path (the list is in the file, default $S/dirs.out)
  awk -v p="$1" '$0 == p {f = 1; next} f && substr($0, 1, 2) != "  " {exit} f' "${2:-$S/dirs.out}"
}
gh_tags() { # → tags.json: the tags GitHub has are the tags of the origin of the scenario
  git --git-dir "$(origin_of "$T")" for-each-ref --format='%(objectname) %(refname)' refs/tags | python3 -c '
import json, sys
print(json.dumps([{"ref": l.split(" ", 1)[1], "sha": l.split(" ", 1)[0]} for l in sys.stdin.read().splitlines() if " " in l]))' > "$G/tags.json"
}
dirs_row() { # name → the list leaves the directory of #5 in the state s_<name> as it is, and says what that state holds
  local name="$1" want rc
  new "dirs-$name" 5 9; begin; D=$(dir_of 5); "s_$name"; gh_tags
  python3 "$RQT/treecheck.py" whole "$T" > "$S/tree-before.txt"
  list_dirs > "$S/dirs.out" 2> "$S/err"; rc=$?
  python3 "$RQT/treecheck.py" whole "$T" > "$S/tree-after.txt"
  assert_exit "dirs ($name): exits 0" 0 "$rc"
  require "dirs ($name): every file below the starting working tree, the directory and both git directories included, is as it was" cmp -s "$S/tree-before.txt" "$S/tree-after.txt"
  case "$name" in
    unpushed)   want='commits that no remote-tracking ref of the directory holds: 1 — idd/5-x \(1\)$' ;;
    on_main)    want='commits that no remote-tracking ref of the directory holds: 1 — main \(1\)$' ;;
    detached)   want='commits that no remote-tracking ref of the directory holds: 1 — the commit checked out \(no branch\) \(1\)$' ;;
    pushed|deleted) want='commits that no remote-tracking ref of the directory holds: 0$' ;;
    changed)    want='files changed or untracked: 1 — a\.txt$' ;;
    untracked)  want='files changed or untracked: 1 — notes\.txt$' ;;
    ignored)    want='files and folders git ignores: 1 — build/$' ;;
    routing)    want='files (changed or untracked|and folders git ignores): 1 — \.claude/\.idd/' ;;
    assume|skip) want='told not to compare .*: 1 — a\.txt$' ;;
    stash)      want='stash entries: 1 — stash@\{0\}$' ;;
    tag_local|tag_moved) want='tags GitHub does not have, or has at another object \(of 1 here\): 1 — idd-5-verified$' ;;
    tag_pushed) want='tags GitHub does not have, or has at another object \(of 1 here\): 0$' ;;
    worktree)   want='linked working trees elsewhere that use its git directory: 1 — ' ;;
    index)      want='files changed or untracked, and files git ignores: could not be read \(' ;;
    *)          want='stash entries: 0$' ;;
  esac
  assert_grep_re "dirs ($name): the list says what the directory holds" "$want" "$(dirs_part "$D")"
}
person_tree() { # T as a person left it: on wip, with a staged and an unstaged change, an untracked and an ignored file, a stash and a branch
  printf 'local/\n' > "$T/.gitignore"; printf 'c\n' > "$T/c.txt"; git -C "$T" add .gitignore c.txt
  git -C "$T" commit -q -m "more"; git -C "$T" push -q origin main 2>/dev/null
  git -C "$T" branch side; git -C "$T" checkout -q -b wip
  printf 'd\n' > "$T/d.txt"; git -C "$T" add d.txt; git -C "$T" commit -q -m "d"
  printf 'stashed\n' >> "$T/a.txt"; git -C "$T" stash -q
  printf 'staged\n' >> "$T/a.txt"; git -C "$T" add a.txt; printf 'changed\n' >> "$T/c.txt"; printf 'b\n' > "$T/b.txt"
  mkdir -p "$T/local"; printf 'mine\n' > "$T/local/notes.txt"
  touch -t 202001010000 "$T/d.txt"   # the stat of d.txt no longer matches the index: a git status that may write would refresh it
}

# ── the open pull requests a rest run takes over (#940) ──
pr_branch() { # branch → the head commit of that branch on origin, with one commit of its own (made in a clone beside the tree)
  [ -d "$S/other" ] || git clone -q "$T.origin.git" "$S/other" 2>/dev/null
  git -C "$S/other" checkout -q -b "$1" origin/main && printf 'w\n' > "$S/other/w-${1##*/}.txt" && git -C "$S/other" add . \
    && git -C "$S/other" commit -q -m "work (#$(printf '%s' "${1#idd/}" | sed 's/[^0-9].*//'))" && git -C "$S/other" push -q origin "$1" 2>/dev/null
  git -C "$S/other" rev-parse HEAD
}
open_pr() { # number branch issue [key=JSON…] → one more open pull request of this account in prs-open.json: its text says
            # Refs #issue, unless body= says otherwise; its head commit is that of the branch on origin
  python3 - "$G/prs-open.json" "$(git -C "$S/other" rev-parse --verify -q "refs/heads/$2" || printf '%040d' 1)" "$@" <<'PY'
import json, os, sys
path, sha, number, branch, issue = sys.argv[1:6]
prs = json.load(open(path)) if os.path.exists(path) else []
pr = {"number": int(number), "body": f"Refs #{issue}\n\nBefore: x\n", "headRefName": branch, "headRefOid": sha,
      "createdAt": "2026-11-20T00:00:00Z", "url": f"https://github.com/o/r/pull/{number}",
      "isCrossRepository": False, "author": {"login": "tester"}}
for kv in sys.argv[6:]:
    k, v = kv.split("=", 1)
    pr[k] = json.loads(v)
json.dump(prs + [pr], open(path, "w"))
PY
}
more_work() { # message [path content [branch]] → one more commit on the branch of #77 on origin (or on `branch`), and #77 is at it
  local at="${4:-idd/5-x}" file="${2:-more.txt}"
  git -C "$S/other" checkout -q "$at" && mkdir -p "$(dirname "$S/other/$file")" && printf '%s\n' "${3:-more}" > "$S/other/$file" \
    && git -C "$S/other" add . && git -C "$S/other" commit -q -m "$1" && git -C "$S/other" push -q origin "$at" 2> /dev/null
  [ -n "${4:-}" ] || python3 -c 'import json,sys; prs=json.load(open(sys.argv[1])); [p.update(headRefOid=sys.argv[2]) for p in prs if p["number"]==77]; json.dump(prs, open(sys.argv[1],"w"))' \
    "$G/prs-open.json" "$(git -C "$S/other" rev-parse HEAD)"
}
said() { # issue login body created [edited] → one more comment on the issue, by that account (`bot:NAME`: a bot), at these times
  python3 - "$G/issues.json" "$@" <<'PY'
import json, sys
path, n, login, body, at, *edited = sys.argv[1:]
nodes = json.load(open(path))
c = next(x for x in nodes if x["number"] == int(n))["comments"]
c["nodes"].append({"authorAssociation": "MEMBER", "body": body.replace("\\n", "\n"), "at": at, "edited": (edited or [at])[0],
                   "author": {"login": login.split(":")[-1], "__typename": "Bot" if login.startswith("bot:") else "User"}})
c["totalCount"] += 1
json.dump(nodes, open(path, "w"))
PY
}
ci_said() { # result [commit] [when] → the record of the CI gate on #5, as Phase 4.5 posts it, for that commit (default: the head of #77)
  said 5 tester "## Local CI: $1\n\n- **Commit**: \`${2:-$(git -C "$S/other" rev-parse idd/5-x)}\`\n- **Exit code**: 1" "${3:-2026-11-25T00:00:00Z}"
}
record_of() { # run|result|gate JSON (@SHA@: the head of #77) [working tree] → a record an /idd-all run of #5, or the CI gate, left there
  local at sha; sha=$(git -C "$S/other" rev-parse idd/5-x); at="${3:-$T}/.claude/.idd/state"; mkdir -p "$at"
  case "$1" in gate) at="$at/idd-ci-gate-$sha.json" ;; *) at="$at/idd-all-$1-5.json" ;; esac
  printf '%s' "$2" | sed "s/@SHA@/$sha/g" > "$at"
}
bot_review() { # state → a bot reviewed #77 with that state, and commented on it
  printf '{"reviews":{"totalCount":1,"nodes":[{"author":{"login":"rev","__typename":"Bot"},"state":"%s"}]},"comments":{"totalCount":1,"nodes":[{"author":{"login":"rev","__typename":"Bot"}}]}}' "$1" > "$G/pr-people-77.json"
}
many_prs() { # count → that many open pull requests that declare nothing
  python3 -c 'import json,sys; json.dump([{"number": 100 + i, "body": "x", "headRefName": "b%d" % i, "headRefOid": "%040d" % i, "createdAt": "2026-11-20T00:00:00Z", "url": "u"} for i in range(int(sys.argv[2]))], open(sys.argv[1], "w"))' "$G/prs-open.json" "$1"
}
set_pr() { # number key=JSON… → those fields of that open pull request replaced in prs-open.json
  python3 - "$G/prs-open.json" "$@" <<'PY'
import json, sys
path, n, *more = sys.argv[1:]
prs = json.load(open(path))
next(p for p in prs if p["number"] == int(n)).update({k: json.loads(v) for k, v in (kv.split("=", 1) for kv in more)})
json.dump(prs, open(path, "w"))
PY
}
clone_put() { # issue place → the clone another session made for it with idd-clone.py create --dir (#880)
  mkdir -p "$(dirname "$2")"
  python3 "$PLUGIN/scripts/idd-clone.py" create "$1" --dir "$2" --repo-root "$T" > "$S/clone.out" 2>&1 || { cat "$S/clone.out"; exit 1; }
}
commit_by() { # author committer (a login or null) → GitHub's account of the one commit of #77
  printf '[{"sha":"%s","author":%s,"committer":%s}]' "$(git -C "$S/other" rev-parse idd/5-x)" "$1" "$2" > "$G/pr-commits-77.json"
}
merged_before() { # count created-at → that many merged pull requests, the newest first, all created at that time
  python3 -c 'import json,sys; json.dump([{"number": 90000-i, "body": "x", "headRefName": "b%d" % i, "headRefOid": "%040d" % i, "createdAt": sys.argv[3], "mergedAt": "2026-11-01T00:00:00Z", "url": "u"} for i in range(int(sys.argv[2]))], open(sys.argv[1], "w"))' "$G/prs-merged.json" "$1" "$2"
}
prs_state() { # → the state's record of the pull requests, as compact JSON (<none> when it has none), of each one left its number and reason
  python3 -c 'import json,sys; prs=json.load(open(sys.argv[1])).get("prs", "<none>")
if prs != "<none>": prs["left"] = [{k: p[k] for k in ("number", "reason")} for p in prs["left"]]
print(json.dumps(prs, separators=(",",":")))' "$(state_file)"
}
left_reason() { # number → why that pull request is left for a person, as the run state has it
  python3 -c 'import json,sys; print(next((p["reason"] for p in json.load(open(sys.argv[1]))["prs"]["left"] if p["number"]==int(sys.argv[2])), "<not left>"))' "$(state_file)" "$1"
}
unread() { # label → next exits 3, hands out nothing and records nothing
  local out rc; out=$(run next 2> "$S/err"); rc=$?
  assert_eq "unread ($1): next exits 3, hands out nothing, records nothing, and that part of the run is not over" '3||{"done":false,"left":[]}|0' \
    "$rc|$out|$(prs_state)|$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["attempts"]))' "$(state_file)")"
}
pr_case() { # name [issue spec of #5] → a scenario with #5 (diagnosed, its premise holds) and #9, and the branch idd/5-x on origin
  new "$1" "${2:-5:diag=premise1}" 9; pr_branch idd/5-x > /dev/null
}
# the parts of Phase 5 that write and read the text of a pull request (#940)
skill_part() { awk -v a="  # >>> $1" -v b="  # <<< $1" '$0 == a {f=1} f; $0 == b {exit}' "$SKILL"; }   # name → that marked part of the skill
WAITS_PY='import sys; sys.path.insert(0, sys.argv[1]); import openpr; print("waits" if openpr.waits("Refs #5\n\n## Verification\n" + sys.argv[2] + "\n") else "free")'
text_reads() { python3 -B -c "$WAITS_PY" "$PLUGIN/scripts/lib" "$1"; }   # text → what the rule reads in a pull request with it
text_over() { # the text of the open pull request, the new result → what the step (KEPT, KEEP_SH) makes of it
  bash -c "$KEPT" _ yes u2 "$(python3 -c 'import json,sys; print(json.dumps([{"html_url": "u2", "body": sys.argv[1]}]))' "$1")" "$2" "$KEEP_SH"
}
