#!/usr/bin/env bash
# reorganize-cloud — /idd-reorganize in a Claude Code cloud session, and its list of what was built on an issue (#959,
# capability cloud-session-runtime).
#
#   list      Step 2 of skills/idd-reorganize/SKILL.md as written: a whole local clone and a new cloud clone of depth 1 give
#             the same items; a source that cannot be read is named and stops the step
#   post      Step 0.3 and Step 4 as written: the comment names what was not read, and leaves through gh-egress.sh
#
# GitHub is the stand-in of the cloud-session suite: it answers REST and refuses porcelain, GraphQL and search; a refused call
# is a line REJECT in calls.log. origin is a repository in the sandbox; with IDD_CLOSE_STAGE_TEST=1 its path reads as
# github.com/o/r. A git in front of the real one fails the calls $GIT_BREAK matches. The gates are the real
# gh-egress.sh, which needs the packages of requirements-egress.txt. No network.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN="$(cd "$HERE/../../.." && pwd)"
SKILL="$PLUGIN/skills/idd-reorganize/SKILL.md"
. "$PLUGIN/scripts/lib/assert-helpers.sh"
. "$PLUGIN/scripts/lib/git-fixture-helpers.sh"; git_fixture_setup
W="$(git_fixture_mktemp)" || exit 1
trap git_fixture_cleanup EXIT
export TMPDIR="$W/"   # with a slash at the end, as on macOS
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.test GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.test
export PYTHONDONTWRITEBYTECODE=1 IDD_CLOUD_HOLD="$W/cloud-hold" XDG_CACHE_HOME="$W/cache" IDD_CLAUDE_JSON=/nonexistent
unset CLAUDE_PLUGIN_ROOT IDD_GH_BIN GH_TOKEN GH_REPO GH_HOST CLAUDE_CODE_REMOTE CLAUDE_CODE_SESSION_ATTENDED
mkdir -p "$W/bin" "$W/gh"
export CLOUD_GH="$W/gh"
REAL_GIT="$(command -v git)"
printf '#!/usr/bin/env bash\nexec python3 "%s" "$@"\n' "$HERE/../cloud-session/fake-gh.py" > "$W/bin/gh"
printf '#!/usr/bin/env bash\nif [ -n "${GIT_BREAK:-}" ] && printf "%%s" "$*" | grep -qE -- "$GIT_BREAK"; then echo "fatal: broken for the test" >&2; exit 128; fi\nexec "%s" "$@"\n' "$REAL_GIT" > "$W/bin/git"
chmod +x "$W/bin/gh" "$W/bin/git"
calls() { cat "$CLOUD_GH/calls.log" 2>/dev/null; }
rejected() { calls | grep '^REJECT'; }
writes() { calls | grep -cE ' (PATCH|POST)( |$)'; }
hold() { if [ "$1" = none ]; then rm -f "$IDD_CLOUD_HOLD"; else printf 'kind=%s\nreason=r1\n' "$1" > "$IDD_CLOUD_HOLD"; fi; }

# ── the repository: #7 and its neighbour #70 ────────────────────────────────
SRC="$W/o/r"; git_fixture_init "$SRC" -b main
put() { mkdir -p "$SRC/$(dirname "$1")"; printf '%s\n' "$2" > "$SRC/$1"; git -C "$SRC" add "$1"; }
note() { git -C "$SRC" commit -q --allow-empty -m "$1"; }
put openspec/changes/idd-7-a/proposal.md '**GitHub-side tracker**: #7'; put openspec/changes/idd-70-b/proposal.md '**GitHub-side tracker**: #70'
put openspec/changes/archive/2026-01-02-idd-3-c/specs/x/spec.md 'as #7 decided'; put openspec/changes/archive/2026-01-01-idd-7-old/proposal.md 'x'
put openspec/changes/archive/2026-01-03-idd-4-d/proposal.md 'other/x#7 and #71'
note "fix: a (#7)"; note "fix: near (#70)"; note "chore: x#7 glued"; note "docs: full form o/r#7"; note "docs: in another letter case O/R#7"; note "docs: o/r#70"; note "docs: other/x#7"; note "docs: the old name old/r#7"
git -C "$SRC" checkout -q -b idd/7-wip; put openspec/changes/idd-7-wip/tasks.md '- [ ] 1.1'; note "wip: b (#7)"
git -C "$SRC" checkout -q -b idd/70-near main; note "wip: near (#70)"; git -C "$SRC" branch -q idd/cluster-70-71
git -C "$SRC" checkout -q -b idd/cluster-parsers main; put openspec/changes/parsers/proposal.md 'for #7 and #8'; note "feat: cluster (#7)"
git -C "$SRC" checkout -q -b idd/cluster-6-7 main; put openspec/changes/idd-70-b/design.md 'built on the premise of #7'; note "docs: design"
git -C "$SRC" checkout -q main; note "chore: later"
git clone -q "file://$SRC" "$W/whole"; git -C "$W/whole" remote set-url origin "$SRC"
new_clone() { rm -rf "$W/new"; git clone -q --depth 1 "file://$SRC" "$W/new"; git -C "$W/new" remote set-url origin "$SRC"; }

state() { # a new GitHub: #7, two comments, and a timeline of more than one page
  : > "$CLOUD_GH/calls.log"; rm -f "$CLOUD_GH/fail"
  python3 -I - "$CLOUD_GH/state.json" <<'PY'
import json, sys
def ref(n, title, state="open", pr=None, repo="o/r"):
    issue = {"number": n, "title": title, "state": state, "html_url": f"https://github.com/{repo}/{'pull' if pr is not None else 'issues'}/{n}"}
    if pr is not None:
        issue["pull_request"] = {"merged_at": pr or None}
    return {"event": "cross-referenced", "source": {"type": "issue", "issue": issue}}
def note(n, body):
    return {"id": n, "node_id": f"IC_{n}", "user": {"login": "me", "type": "User"}, "html_url": f"https://github.com/o/r/issues/7#issuecomment-{n}",
            "author_association": "OWNER", "created_at": f"2026-01-0{n}T00:00:00Z", "updated_at": f"2026-01-0{n}T00:00:00Z", "body": body}
issue = {"number": 7, "title": "Crash", "state": "open", "body": "x", "comments": 2, "labels": [], "assignees": [], "milestone": None, "user": {"login": "me"},
         "html_url": "https://github.com/o/r/issues/7", "repository_url": "https://api.github.com/repos/o/r", "created_at": "2026-01-01T00:00:00Z"}
json.dump({"repo": {"id": 1, "full_name": "o/r", "name": "r", "owner": {"login": "o"}, "default_branch": "main", "fork": False, "private": False,
                    "html_url": "https://github.com/o/r", "permissions": {"admin": True, "push": True, "pull": True}},
           "issues": {"7": issue, "12": dict(issue, number=12, html_url="https://github.com/o/r/pull/12", pull_request={}),
                      "13": dict(issue, number=13, html_url="https://github.com/o/r/issues/99")},
           "comments": {"7": [note(1, "\n## Diagnosis\n\nwrong"), note(2, "## Implementation Plan")]}, "pulls": [], "renamed": {"old/r": "o/r"},
           "timeline": {"7": [ref(8, "fix: a", "closed", "2026-01-03T00:00:00Z")] + [{"event": "labeled"}] * 110
                             + [ref(9, "a \u001b[31mred\nline"), ref(9, "again"), ref(3, "elsewhere", pr="", repo="other/x"), ref(7, "itself"), ref(10, "closed", "closed", "")]}},
          open(sys.argv[1], "w"))
PY
}
st() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); C=d["comments"]["7"]; print(eval(sys.argv[2]))' "$CLOUD_GH/state.json" "$1"; }
edit() { python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); exec(sys.argv[2]); json.dump(d, open(p, "w"))' "$CLOUD_GH/state.json" "$1"; }

fill() { # <a line the block holds> <PLACEHOLDER=>value>… → $W/block.sh, the block with the values filled in
  PLUGIN_AS_TEXT="$PLUGIN" python3 -I - "$SKILL" "$@" > "$W/block.sh" <<'PY'
import os, re, sys
text = open(sys.argv[1], encoding="utf-8").read().replace("${CLAUDE_PLUGIN_ROOT}", os.environ["PLUGIN_AS_TEXT"])
hits = [b for b in re.findall(r"^```bash\n(.*?)^```", text, re.S | re.M) if sys.argv[2] in b]
if len(hits) != 1:
    sys.exit(f"{len(hits)} blocks hold {sys.argv[2]!r}")
for pair in sys.argv[3:]:
    key, _, value = pair.partition("=>")
    if key not in hits[0]:
        sys.exit(f"no {key!r} in the block")
    hits[0] = hits[0].replace(key, value)
print(hits[0])
PY
}
run() { # → OUT (both streams), RC: the block as one Bash call of a cloud session (REMOTE= is a local one)
  OUT="$(cd "$W" && PATH="$W/bin:$PATH" IDD_CLOSE_STAGE_TEST=1 GIT_BREAK="${GIT_BREAK:-}" CLAUDE_CODE_REMOTE="${REMOTE-true}" CLAUDE_CODE_SESSION_ATTENDED="${WHO-1}" bash "$W/block.sh" 2>&1)"; RC=$?; }
step2() { # [clone] [issue] [repository]
  fill "reorganize-downstream.py\" list" "<N>=>${2:-7}" "<OWNER/REPO>=>${3:-o/r}" "<CWD>=>${1:-$W/new}" || { OUT="$(cat "$W/block.sh")"; RC=no-block; return; }
  run; }
part() { printf '%s\n' "$OUT" | awk -v s="[$1]" 'index($0, "[") == 1 { on = (index($0, s) == 1) } on && /^  / && !/^  ℹ/ { print }'; }
head_of() { printf '%s\n' "$OUT" | grep "^\[$1\]"; }
last() { printf '%s\n' "$OUT" | tail -1; }

# ── Step 2 ──────────────────────────────────────────────────────────────────
echo "reorganize-cloud: Step 2, the list"
# spectra-scenario: cloud-session-runtime / a premise turns out wrong in a new cloud session / the same list from a whole local clone and from a new cloud clone
state; REMOTE="" step2 "$W/whole"; LOCAL="$OUT"
assert_eq "local, a whole clone: every source is read" "0 complete" "$RC $(last)"
assert_eq "comments: date, id, author, first line" "  2026-01-01  comment:1  me  ## Diagnosis|  2026-01-02  comment:2  me  ## Implementation Plan" "$(part comments | paste -sd '|' -)"
assert_eq "references: from every page, each once, not the issue itself; merged, closed and open told apart; another repository by its name" \
  "  PR #8  merged  fix: a|  issue #9  open  a ?[31mred?line|  PR #10  closed  closed|  PR other/x#3  open  elsewhere" "$(part references | paste -sd '|' -)"
# spectra-scenario: cloud-session-runtime / a premise turns out wrong in a new cloud session / work on a branch whose name does not say the issue
assert_eq "commits: those of #7 on every branch, in both forms (#993); not #70, o/r#70, x#7 or other/x#7" "docs: full form o/r#7|docs: in another letter case O/R#7|feat: cluster (#7)|fix: a (#7)|wip: b (#7)" \
  "$(part commits | cut -c17- | LC_ALL=C sort | paste -sd '|' -)"
assert_eq "branches: idd/7-wip and the cluster that holds 7; not idd/70-near or idd/cluster-70-71" "idd/7-wip idd/cluster-6-7" "$(part branches | awk '{print $1}' | paste -sd ' ' -)"
assert_eq "changes: the issue's own first, the one that names it, those on a branch; not #71" \
  "openspec/changes/archive/2026-01-01-idd-7-old|openspec/changes/idd-7-a|openspec/changes/idd-7-wip|openspec/changes/archive/2026-01-02-idd-3-c|openspec/changes/idd-70-b|openspec/changes/parsers" "$(part changes | awk '{print $1}' | paste -sd '|' -)"
assert_eq "a change of the working tree that names the issue on a branch only: listed, with the branch" 1 "$(part changes | grep -c 'idd-70-b  (names the issue, idd/cluster-6-7)$')"
assert_grep "… and how many others there are" "1 more change(s) in the working tree do not name the issue, on no branch either" "$OUT"
assert_eq "a local session asks origin nothing, and says so at the three sources of the clone" 3 "$(printf '%s\n' "$OUT" | grep -c 'origin was not asked: what was pushed since the last fetch')"
git clone -q "file://$SRC" "$W/behind"; git -C "$W/behind" remote set-url origin "$SRC"; git -C "$W/behind" checkout -q -b other "$(git -C "$SRC" rev-list --max-parents=0 main)"; git -C "$W/behind" branch -q -D main
REMOTE="" step2 "$W/behind"; assert_eq "a local session on an old branch: the default branch it knows and the others are read too" "$(OUT="$LOCAL"; part commits | sort)|0" "$(part commits | sort)|$RC"
git -C "$W/behind" checkout -q --detach; mkdir -p "$W/behind/openspec/changes/idd-7-gone"; echo x > "$W/behind/openspec/changes/idd-7-gone/tasks.md"
git -C "$W/behind" add openspec; git -C "$W/behind" commit -q -m "fix: detached (#7)"; rm "$W/behind/openspec/changes/idd-7-gone/tasks.md"
REMOTE="" step2 "$W/behind"; assert_eq "… and HEAD, when it is on no branch, with a change that was removed since" "1 1" "$(part commits | grep -c 'fix: detached') $(part changes | grep -c 'idd-7-gone  (the change of the issue, HEAD)')"
state; new_clone; assert_eq "a new clone has one commit and no branch of the issue (control)" "1 0" "$(git -C "$W/new" rev-list HEAD | grep -c .) $(git -C "$W/new" branch -a | grep -c idd/)"
step2; assert_eq "cloud, a new clone of depth 1: every source is read" "0 complete" "$RC $(last)"
for s in comments references commits changes; do assert_eq "… $s: the same as locally" "$(OUT="$LOCAL"; part $s)" "$(part $s)"; done
assert_eq "… branches: the same names and commits" "$(OUT="$LOCAL"; part branches | cut -d'(' -f1)" "$(part branches | cut -d'(' -f1)"
refute_grep "… and origin was asked" "origin was not asked" "$OUT"
assert_eq "… the clone got no branch" "main|" "$(git -C "$W/new" branch --format='%(refname:short)' | paste -sd ' ' -)|$(git -C "$W/new" branch -r | grep idd/)"
assert_eq "… no call was refused, and nothing was written" " 0" "$(rejected) $(writes)"
assert_eq "… the clone stands where it stood" "main 0" "$(git -C "$W/new" rev-parse --abbrev-ref HEAD) $(git -C "$W/new" status --porcelain | grep -c .)"
git -C "$SRC" checkout -q main; put openspec/changes/idd-7-late/proposal.md x; note "fix: merged since (#7)"
step2; assert_eq "merged after the clone was made: its commit and its change are listed" "1 1" "$(part commits | grep -c 'merged since') $(part changes | grep -c 'idd-7-late  (the change of the issue, the default branch of origin)')"
git -C "$W/new" checkout -q -b idd/7-local; step2; assert_eq "a branch that was never pushed is listed as this clone's" 1 "$(part branches | grep -c '^  idd/7-local .*(this clone)$')"
step2 "$W/new" 7 old/r; assert_eq "a renamed repository: read, and the name it has now is said" "0 1" "$RC $(printf '%s\n' "$OUT" | grep -c '^ℹ old/r is now o/r')"
assert_eq "… the commit that has the old name is listed as well" "1 0" "$(part commits | grep -c 'the old name') $(OUT="$LOCAL"; part commits | grep -c 'the old name')"
mkdir -p "$W/old"; ln -s "$SRC" "$W/old/r"; git -C "$W/new" remote set-url origin "$W/old/r"; step2
assert_eq "origin still has the old name: the same repository, and its old name is searched for" "0 1" "$RC $(part commits | grep -c 'the old name')"
git -C "$W/new" remote set-url origin "$SRC"
step2 "$W/new" 12; assert_eq "a pull request is not an issue: no list" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '#12 is a pull request')"
step2 "$W/new" 13; assert_eq "an issue that was moved: no list" "1 1" "$RC $(printf '%s\n' "$OUT" | grep -c '#13 was moved: it is o/r#99')"
U="$(printf 'x\342\200\250\342\234\223 forged\302\205deadbeef0000\tforged\vf\ff (#7)')"
git -C "$W/new" commit -q --allow-empty -m "$U"; step2; assert_eq "a subject with other line separators is one line" "0 1 1" "$RC $(part commits | grep -c forged) $(printf '%s\n' "$OUT" | grep -c forged)"
git -C "$W/new" reset -q --hard HEAD~1
L="$(git -C "$SRC" log -1 --format=%H --grep 'fix: a')"; D1="$(printf '%040d' 1)"; D2="$(printf '%040d' 2)"; D3="$(printf '%040d' 3)"
state; edit 'g = lambda sha, repo="o/r", kind="referenced": {"event": kind, "commit_id": sha, "commit_url": sha and f"https://api.github.com/repos/{repo}/commits/{sha}"}
d["commits"] = {"'$D1'": {"commit": {"message": "fix: on a deleted branch (#7)\n\nbody"}}}
d["timeline"]["7"] += [g("'$L'"), g("'$D1'"), g("'$D1'"), g("'$D2'", "other/x"), g("'$D3'", kind="closed"), g(None, kind="closed")]'
step2; assert_eq "a commit GitHub recorded that is on no branch: listed once, with where it is" \
  "$(printf '%.12s  fix: on a deleted branch (#7)  (recorded by GitHub; the search of the branches did not find it)|%.12s  (its message could not be read)  (recorded by GitHub in other/x; the search of the branches did not find it)|%.12s  (its message could not be read)  (recorded by GitHub; the search of the branches did not find it)|0' $D1 $D2 $D3)" \
  "$(part commits | grep 'recorded by GitHub' | sed 's/^  //' | paste -sd '|' -)|$RC"
assert_eq "… one that a branch has is listed as before, once" 1 "$(part commits | grep -c "$(printf '%.12s' "$L")")"
state; edit 'sub = lambda n, t: dict(d["issues"]["12"], number=n, title=t, html_url=f"https://github.com/o/r/issues/{n}", pull_request=None)
d["issues"]["7"]["sub_issues_summary"] = {"total": 2}; d["issues"]["7"]["issue_dependencies_summary"] = {"blocking": 0, "total_blocking": 1, "blocked_by": 1, "total_blocked_by": 1}
d["issues"]["7"]["parent_issue_url"] = "https://api.github.com/repos/o/r/issues/20"; d["issues"]["20"] = sub(20, "epic")
d["links"] = {"7": {"sub_issues": [sub(9, "again"), sub(21, "child")], "dependencies/blocking": [sub(22, "waits")], "dependencies/blocked_by": [sub(23, "first")]}}'; cp "$CLOUD_GH/state.json" "$W/links.json"
step2; assert_eq "sub-issues, the parent and what blocks or is blocked: listed, one that also refers to the issue once" \
  "0|issue #9  open  a ?[31mred?line  (sub-issue)|issue #20  open  epic  (the parent)|issue #21  open  child  (sub-issue)|issue #22  open  waits  (blocked by this one)|issue #23  open  first  (blocks this one)" \
  "$RC|$(part references | grep -E '\(|#9 ' | sed 's/^  //' | paste -sd '|' -)"
state
# spectra-scenario: cloud-session-runtime / a source of the list cannot be read / a clone of another repository
mkdir -p "$W/code"; cp -R "$W/new" "$W/code/tool"; git -C "$W/code/tool" remote set-url origin "$W/code/tool"
REMOTE="" step2 "$W/code/tool"; assert_eq "origin is another repository: the three sources of the clone are not read" "3 NOT READ: commits, branches, changes 3" \
  "$RC $(last) $(printf '%s\n' "$OUT" | grep -c 'NOT READ: origin of this clone is github.com/code/tool, not o/r: a bare #7 there can be its own number')"
assert_grep "… what it holds is listed all the same" "fix: a (#7)" "$(part commits)"
git -C "$W/code/tool" remote remove origin; REMOTE="" step2 "$W/code/tool"; assert_eq "no origin: not read either" "3 3" "$RC $(printf '%s\n' "$OUT" | grep -c 'NOT READ: origin of this clone does not read as a repository')"
assert_eq "… the record keeps the clone and its origin" "$(cd "$W/code/tool" && pwd -P) None" "$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["cwd"], d["origin"])' "$W/cache/idd/reorganize/o__r-7.json")"
fill "reorganize-downstream.py\" list"; run; assert_eq "the placeholders were not filled in: nothing is read" "1 0" "$RC $(printf '%s\n' "$OUT" | grep -c '^\[')"

# spectra-scenario: cloud-session-runtime / a source of the list cannot be read / each source that cannot be read stops the list
unread() { # <what> <sources, as the last line names them> <words of the reason>
  assert_eq "$1: exit 3, and the last line names it" "3 NOT READ: $2" "$RC $(last)"
  for s in comments references commits branches changes; do case ", $2," in
    *", $s,"*) assert_grep "… [$s] NOT READ, with the reason" "$3" "$(head_of $s | grep '^\[[a-z]*\] NOT READ: ')" ;;
    *) assert_grep_re "… [$s] is still read" '\] read: [1-9]' "$(head_of $s)" ;; esac; done; }
state; new_clone; echo repos/o/r/issues/7/comments > "$CLOUD_GH/fail"; step2; unread "the comments" comments "reading the comments failed"
state; edit 'd["issues"]["7"]["comments"] = 5'; step2; unread "fewer comments than GitHub counts" comments "GitHub counts 5 comments and 2 were read"
state; echo repos/o/r/issues/7 > "$CLOUD_GH/fail"; step2; unread "the issue itself: how much there has to be is not known" "comments, references" "the issue itself could not be read"
state; echo repos/o/r/issues/7/timeline > "$CLOUD_GH/fail"; step2; assert_eq "the timeline: exit 3" "3 NOT READ: references, commits" "$RC $(last)"
assert_grep "… at the references" "reading the timeline failed" "$(head_of references)"; assert_grep "… and at the commits, some of which only GitHub knows" "the timeline was not read" "$(head_of commits)"
state; edit 'd["timeline"]["7"] += [{"event": "referenced", "commit_id": None, "commit_url": None}]'; step2; unread "a recorded commit that does not say which it is" commits "1 commit(s) GitHub recorded at the issue do not say which they are"
state; cp "$W/links.json" "$CLOUD_GH/state.json"; edit 'd["links"]["7"]["sub_issues"].pop()'; step2; unread "fewer sub-issues than the issue says" references "GitHub counts 2 as 'sub-issue' and 1 were read"
state; cp "$W/links.json" "$CLOUD_GH/state.json"; echo repos/o/r/issues/7/dependencies/blocking > "$CLOUD_GH/fail"; step2; unread "the issues it blocks" references "reading the issues linked as 'blocked by this one' failed"
state; edit 'd["timeline"]["7"][0]["source"] = None'; step2; unread "a reference without its issue" references "do not say which issue they are"
assert_eq "… the other references are listed all the same" 3 "$(part references | grep -c '#')"
state; edit 'd["timeline"]["7"] += [{"event": "connected"}, {"event": "connected"}, {"event": "disconnected"}]'; step2; unread "a pull request linked by hand" references "1 pull request(s) or branch(es) are linked by hand"
state; new_clone; GIT_BREAK='fetch .*--unshallow' step2; unread "the history cannot be completed" commits "this clone is shallow and the rest of its history could not be fetched"
new_clone; REMOTE="" step2; assert_eq "a shallow clone in a local session: not read either, and nothing is fetched" "3 true" "$RC $(git -C "$W/new" rev-parse --is-shallow-repository)"; assert_grep "… with the command that completes it" "git fetch --unshallow" "$OUT"
new_clone; GIT_BREAK=' fetch -q origin HEAD' step2; unread "the default branch of origin" "commits, changes" "what was merged since this clone was made was not read"
new_clone; GIT_BREAK='ls-remote' step2; assert_eq "origin's branches: exit 3" "3 NOT READ: commits, branches, changes" "$RC $(last)"
for s in commits branches changes; do assert_grep "… [$s] with the reason" "a branch another session pushed is not known here" "$(head_of $s)"; done
new_clone; GIT_BREAK=" fetch .*origin [0-9a-f]{40}" step2; unread "the commits of branches cannot be fetched" "commits, changes" "could not be fetched: idd/7-wip, idd/cluster-6-7, "
new_clone; X="$(git -C "$SRC" rev-parse idd/cluster-parsers)"; GIT_BREAK=" fetch .*origin .*$X" step2; unread "one of them cannot" "commits, changes" "the commit of 1 branch(es) could not be fetched: idd/cluster-parsers"
new_clone; GIT_BREAK=' log ' step2; unread "git log fails" commits "git log failed"
new_clone; GIT_BREAK=' ls-tree -r ' step2; unread "the changes on a branch" changes "git ls-tree failed"
new_clone; GIT_BREAK=' cat-file --batch$' step2; unread "the text of the changes on a branch" changes "git cat-file failed"
new_clone; printf 'spec_dir: "openspec\n' > "$W/new/.spectra.yaml"; step2; unread "the spec directory" changes "has an unclosed quote"
git -C "$SRC" checkout -q -b odd main; printf 'spec_dir: "x\n' > "$SRC/.spectra.yaml"; git -C "$SRC" add .spectra.yaml; note "chore: odd"; git -C "$SRC" checkout -q main
new_clone; step2; unread "the spec directory of one branch" changes "has an unclosed quote"; assert_eq "… the changes of the others are listed all the same" "$(OUT="$LOCAL"; part changes)" "$(part changes | grep '^  openspec/' | grep -v idd-7-late)"; git -C "$SRC" branch -q -D odd
mkdir -p "$W/plain"; state; step2 "$W/plain"; assert_eq "not a git repository: three sources" "3 NOT READ: commits, branches, changes" "$RC $(last)"
state; WHO="" step2 "$W/plain"; assert_eq "nobody attends: the same answer" 3 "$RC"

# ── Step 0.3 and Step 4 ─────────────────────────────────────────────────────
echo "reorganize-cloud: Step 4, the comment"
prep() { fill "--for idd-reorganize" "<OWNER/REPO>=>${1:-o/r}"; run; }
text() { printf '%b' "$1" > "$W/body.md"; }
post() { # [the value of COMMENT_SHOWN]
  fill "reorganize-downstream.py\" check" "<N>=>7" "<OWNER/REPO>=>o/r" "<SCRUB>=>warn" "<FILE>=>$W/body.md" "COMMENT_SHOWN=''=>COMMENT_SHOWN='${1:-}'"; run; }
posted() { st 'len(C) - 2'; }
B='## Re-baseline\n\n### 錯的是什麼\n\nthe layer\n'; HEADING='\n### 沒有查的來源\n\n'; GAP="$HEADING"'- `commits`：沒有讀到。歷史補不齊，可能漏掉較早的 commit\n'
state; prep; assert_eq "Step 0.3: ready, with the privacy level" "0 SCRUB=warn" "$RC $(last)"
prep x/other; assert_eq "… a repository that is not attached: stopped" "1 1" "$RC $(last | grep -c '^idd-reorganize stopped: x/other cannot be read')"
REMOTE="" prep; assert_eq "… silent in a local session" "0|" "$RC|$OUT"
hold security; prep; assert_eq "… a security hold: stopped" 1 "$RC"; hold none

# spectra-scenario: cloud-session-runtime / a source of the list cannot be read / the comment names what was not read
rm -rf "$W/cache"; state; text "$B"; post; assert_eq "Step 2 was not run: not posted" "1 0" "$RC $(posted)"; assert_grep "… and says so" "run Step 2 first" "$OUT"
state; new_clone; step2; post; assert_eq "a complete list: posted, through REST" "0 1 " "$RC $(posted) $(rejected)"
assert_eq "… the text as it was written" True "$(st "C[-1]['body'].startswith('## Re-baseline')")"
without_commits() { state; new_clone; GIT_BREAK='fetch .*--unshallow' step2; }
without_commits; text "$B"; post; assert_eq "a list without the commits, a comment that does not say so: not posted" "1 0" "$RC $(posted)"; assert_grep "… and names the source with its reason" '`commits` (this clone is shallow' "$OUT"
LINE="$(printf '%s\n' "$OUT" | grep '^- ')"; assert_eq "… and prints the line the comment needs" '- `commits`：沒有讀到。' "$LINE"
text "$B\n- \`commits\`：沒有讀到。\n"; post; assert_eq "… named somewhere else only: not posted" "1 0" "$RC $(posted)"
text "$B\n\`\`\`\n$GAP\`\`\`\n"; post; assert_eq "… named in a code block only: not posted" "1 0" "$RC $(posted)"
text "$B<!--\n$GAP-->\n"; post; assert_eq "… named in an HTML comment only: not posted" "1 0" "$RC $(posted)"
text "$B$HEADING<!-- - \`commits\`：沒有讀到。 -->\n"; post; assert_eq "… in one on the line itself: not posted" "1 0" "$RC $(posted)"
for t in '- `commits`：都查過了，沒有漏' '- `commits`：沒有讀到的都補上了' '- `branches`、`commits`：沒有讀到。' '- `commits`、`branches`：沒有讀到。' '- `branches`：沒有讀到。`commits` 讀到了'; do
  text "$B$HEADING$t\n"; post; assert_eq "… a line that does not say it of this source alone ($t): not posted" "1 0" "$RC $(posted)"; done
cp -R "$W/whole" "$W/code/whole"; git -C "$W/code/whole" remote set-url origin "$W/code/whole"; REMOTE="" step2 "$W/code/whole"
text "$B"; post; assert_eq "a second list, from the whole clone of another repository, does not clear the gap: not posted" "1 0" "$RC $(posted)"; assert_grep "… and says which clone was read" "$W/code/whole" "$OUT"
without_commits; assert_eq "Step 2 prints the line as well" "$LINE" "$(printf '%s\n' "$OUT" | grep '^- ')"
text "$B$GAP"; WHO="" post; assert_eq "… nobody attends: not posted, whatever it says" "1 0" "$RC $(posted)"
post; assert_eq "… named under the heading: posted" "0 1" "$RC $(posted)"
without_commits; text "$B$HEADING$LINE\n"; post; assert_eq "… the printed line as it is: posted" "0 1" "$RC $(posted)"
state; new_clone; step2; python3 -I -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d["at"] -= 90000; json.dump(d, open(p,"w"))' "$W/cache/idd/reorganize/o__r-7.json"
text "$B"; post; assert_eq "a list of more than 24 hours ago: not posted" "1 0" "$RC $(posted)"; assert_grep "… and says to run it again" "older than 24 hours" "$OUT"
echo '{}' > "$W/cache/idd/reorganize/o__r-7.json"; post; assert_eq "a record that does not read: not posted" "1 0" "$RC $(posted)"
state; step2; step2 "$W/new" 12; post; assert_eq "another issue's failed list leaves this one's record" "0 1" "$RC $(posted)"

# spectra-scenario: cloud-session-runtime / a premise turns out wrong in a new cloud session / the comment of a session that shows its texts first
state; step2; hold show-first; post; D="$(printf '%s\n' "$OUT" | sed -n 's/.*--shown \([0-9a-f]\{64\}\)$/\1/p')"
assert_eq "a session that shows its texts: not posted, the digest is printed" "17 0 64" "$RC $(posted) ${#D}"
post "$D"; assert_eq "… after the person agreed: posted" "0 1" "$RC $(posted)"; hold none

# ── text ────────────────────────────────────────────────────────────────────
echo "reorganize-cloud: the text"
REF="$PLUGIN/references/claude-code-remote-tools.md"
assert_eq "the skill has no call that needs GraphQL or a search" 0 "$(grep -cE 'gh (issue|pr) (view|list)|--search' "$SKILL")"
assert_output_grep "the skill: exit 3 stops the step" '停下，不帶著缺一塊的清單往下裁定' "$SKILL"
assert_output_grep "the skill: without a person it ends there" '沒有人在場就到此為止：不裁定、不貼' "$SKILL"
assert_output_grep "the skill: the closed list of what differs in a cloud session" '封閉列舉，不得依性質相似類推' "$SKILL"
assert_eq "the skill and the script name the same five sources" "$(python3 -I -c 'import re,sys; print(" ".join(re.search(r"^SOURCES = \((.*)\)", open(sys.argv[1]).read(), re.M).group(1).replace(chr(34), "").replace(",", "").split()))' "$PLUGIN/scripts/reorganize-downstream.py")" \
  "$(awk '/^\| 來源 \| 內容 \|/ { on = 1 } /^$/ { on = 0 } on' "$SKILL" | grep -oE '^\| `[a-z]+` \|' | tr -d '|` ' | paste -sd ' ' -)"
assert_eq "the reference no longer lists it as not ported" 0 "$(grep -c 'not ported' "$REF")"
assert_eq "the reference no longer says that the REST search is blocked" 0 "$(grep -cE "gh api search/…|search API is blocked" "$REF")"
print_summary "reorganize-cloud (#959)"
