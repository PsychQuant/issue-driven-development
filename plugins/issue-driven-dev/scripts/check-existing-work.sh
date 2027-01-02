#!/usr/bin/env bash
# check-existing-work.sh — does a PR or a branch already address issue N? (#366)
#
# Usage:
#   check-existing-work.sh [--cwd DIR] [--skip-branches] [--issues-file F] [--pr-limit L] <owner/repo> <issue-number> [<issue-number>...]
#   --skip-branches (#547): no git fetch and no remote-tracking branches in DIR (a clone without a remote, opted
#   into its local branch; a clone without any remote is not fetched without the flag either, and says so in
#   "notes", but its own idd/N branches are read, #552); the PR lookups run as usual and a top-level "notes" list says the lookup was skipped.
#
#   --issues-file F (#581): F is a JSON array of issues a caller has already listed (number, state, createdAt; other
#   keys are ignored). An issue number whose entry has both a state and a creation time is not read again; any
#   other number is read as without the flag. With the flag the issue numbers may be left out: every entry whose
#   state is OPEN is then asked about (none: an answer without issues, and no PR list is fetched). The matching,
#   the evidence and the verdicts are the same either way.
#
#   --pr-limit L (#940): read up to L open and up to L merged pull requests (100 to 10000). Without it the limit is 100 open and
#   1000 merged ones. The merged list is read no further than the oldest issue asked about needs (#955), and no more than 30 pages of
#   it (three times as many as L merged ones fill, when that is more): GitHub lists those closed without a merge among them.
#
# Stdout: JSON
#   {"repo":..., "truncated":bool, "errors":[...], "limits":[...],
#    "issues":{"<N>":{"verdict":"blocked|resume|unknown|clear","reason":...,"evidence":[{"kind":"E1",...}]}}}
# An issue for which the merged list of <owner/repo> was not read whole also has "merged_unread" (#955): why. Its verdict need not be
# `unknown`: an open PR blocks without that list.
# "errors" also names every read about one issue that failed, whatever its verdict is; the others are answered as without it (#954).
# "limits" (#940) names those of "errors" that are a limit of this check (a list that is longer than what is read) and
# not a read that failed: reading again changes nothing about them.
# Exit: 0 a result was produced (including `unknown` verdicts) · 1 no result could be produced · 2 usage error
#
# This is the ONLY implementation of "which PR/branch addresses issue N". Skills call it; they do not embed a
# pattern of their own (contract: references/pr-issue-matching.md, spec idd-existing-work-lookup). The rule for
# "this text references #N" itself is scripts/lib/issuerefs.py, shared with scripts/pr-ref-index.py (#368).
#
# Evidence — a closed list, no content similarity:
#   E1 open PR with a line (outside a fenced block) starting Refs|Closes|Fixes|Resolves that holds #N   → blocks
#      (not when its head is the issue's own idd/N[-*] branch: that is a resume)
#   E2 open PR that holds #N otherwise                                                                   → shown
#   E3 merged PR that satisfies E1 while the issue is still OPEN                                         → blocks
#      (shown only when the issue was reopened after the PR's merge; `"events_unread": true` when that could not be read, #954)
#   E4 remote branch idd/N or idd/N-* that is not a stale merged leftover; or such a branch that is only
#      in --cwd, with a commit that is not on the default branch (`"local": true`, #416)                 → resume
#   E6 commit not on the default branch with a line `Refs #N`, on a branch that is not stale-merged      → shown
#   E7 open PR of <owner/repo>, not E1, that a `**PR**:` line under `## Current Status` of the issue's own body names
#      (#871), by `#P`, `<owner/repo>#P` or its address                                                  → blocks
#      (its head is the issue's own idd/N[-*] branch: a resume; the issue's author cannot write to the repository
#      (`"trusted": false`): shown only, since anyone can open an issue; a verdict that is not `blocked` has it in "reason",
#      which is all that some callers print). Only the references the value starts with count, with `,` or `、` between
#      them, up to the first other word; the words PR, draft and open, brackets, backticks and emphasis may stand before
#      one. One that is struck out or in an HTML comment is not there. An open PR further on in the line is no evidence,
#      and "reason" names it in the same way
# Evidence of a separate code repository (#861). When `origin` of --cwd is another repository on github.com than <owner/repo>
# (scripts/lib/issueprs.py, place), E1, E2 and E3 are also read there, and only the full form `<owner/repo>#N` counts;
# such an entry has a "repo" key and its ref is `PR CODE-OWNER/CODE-REPO#n`. The branches are origin's, so the default
# branch and the merged heads that make a branch stale are that repository's too. Its two pull request lists are read
# once for all issues. When they could not be read (or, down to the issue, not whole), a verdict that is not `blocked` is `unknown`, also
# where a branch would say `resume`: an open pull request there may block. An origin on another host is not read; a note
# says so. With --skip-branches --cwd is not looked at, and neither is its origin.
# `#N` matches only when the char before it is not [A-Za-z0-9_/-] and the char after the digits is not a digit.
# A PR created before the issue is never reported (pr-issue-matching.md, #305), except as E7: there the issue names the
# PR, and that can be an older one. E7 is not looked for in an issue taken from --issues-file: a listing does not say
# whether its author can write.
# The merged list is read page by page, newest-created first, until a page ends with a PR created before the oldest issue
# asked about (#955). Each page overlaps the one before (lib/gh_rest.py, steady_pages), here and in the open list: a PR that
# leaves a list while it is read moves the others up, and with pages that only touch, one of them would be on none.
# A PR list at its limit makes the verdict `unknown`, with one exception (#471): the merged list, for an issue created
# after the oldest PR that was read (no unread one qualifies). A page that cannot be read ends the merged list there, and
# the same exception holds for what was read before it.
# stale-merged: the branch tip equals the head commit of a merged PR (decided by commit, not by name).
# Branches come from `git fetch` + remote-tracking refs, so --cwd must be a clone of the repo. The default branch
# comes from GitHub (repo-view), not from the clone's origin/HEAD (which can be stale).
# GitHub is read through lib/gh-rest.sh (REST, porcelain field names): porcelain `gh pr list` / `gh repo view` /
# `gh issue view` are GraphQL, which Claude Code cloud sessions block (#416). The two lists are read with the module behind
# it (lib/gh_rest.py), page by page (#955). The messages keep naming the
# porcelain form of each read: idd-close Step 1.5 matches them.
set -u
IDD_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib"
IDD_LIB="$IDD_LIB" IDD_GH_REST="$IDD_LIB/gh-rest.sh" exec python3 -I - "$@" <<'PY'
import json, os, re, subprocess, sys

GH_REST = ["bash", os.environ["IDD_GH_REST"]]
# The matching rule has one definition, scripts/lib/issuerefs.py (#368); the idd-list index imports the same one.
# This program arrives on stdin and has no file of its own, so the wrapper hands over the directory.
sys.path.insert(0, os.environ["IDD_LIB"])
try:
    from issuerefs import COMMIT_REFS, _outside_fences, declares, numbers, precise
    from commentauthor import TRUSTED, association
    import gh_rest
    import issueprs
except ImportError as e:
    print(f"check-existing-work.sh: cannot load scripts/lib/issuerefs.py, commentauthor.py, gh_rest.py and issueprs.py ({e}); no result", file=sys.stderr)
    sys.exit(1)

LIMIT = 100           # of the open list
MERGED_LIMIT = 1000   # of the merged one, counted in merged pull requests (#955); --pr-limit sets both
MERGED_PAGES = 30     # of that list at most, whatever is on them: the ones closed without a merge are listed among the merged
FIRST = 100           # merged pull requests that are read in any case: their head commits tell a leftover branch


def usage(msg):
    print(f"check-existing-work.sh: {msg}", file=sys.stderr)
    print("usage: check-existing-work.sh [--cwd DIR] [--skip-branches] [--issues-file F] [--pr-limit L] <owner/repo> <issue-number>...", file=sys.stderr)
    sys.exit(2)


args = sys.argv[1:]
cwd = "."
skip_branches = False
seen_cwd = False
issues_file = None
while args[:1] in (["--cwd"], ["--skip-branches"], ["--issues-file"], ["--pr-limit"]):
    if args[0] == "--pr-limit":
        if not re.fullmatch(r"[0-9]{3,5}", "".join(args[1:2])) or not 100 <= int(args[1]) <= 10000:
            usage("--pr-limit needs a number from 100 to 10000")
        LIMIT = MERGED_LIMIT = int(args[1])
        MERGED_PAGES = max(MERGED_PAGES, 3 * -(-MERGED_LIMIT // 100))
        args = args[2:]
        continue
    if args[0] == "--skip-branches":
        skip_branches, args = True, args[1:]
        continue
    if args[0] == "--issues-file":
        if issues_file is not None:
            usage("--issues-file given more than once")
        if len(args) < 2:
            usage("--issues-file needs a file")
        issues_file, args = args[1], args[2:]
        continue
    if seen_cwd:
        usage("--cwd given more than once")
    if len(args) < 2:
        usage("--cwd needs a directory")
    cwd, args, seen_cwd = args[1], args[2:], True
if len(args) < (1 if issues_file is not None else 2):
    usage("need <owner/repo> and at least one issue number (or --issues-file)")
repo, issues = args[0], args[1:]
if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repo):
    usage(f"bad repo '{repo}'")
if not all(re.fullmatch(r'[0-9]+', i) for i in issues):
    usage("issue numbers must be positive integers")
issues = [int(i) for i in issues]

listed = {}   # number -> {"createdAt", "state"} from --issues-file: what `issue-view` would have answered
if issues_file is not None:
    try:
        with open(issues_file, encoding="utf-8") as fh:
            rows = json.load(fh)
    except (OSError, ValueError) as e:
        usage(f"--issues-file: cannot read {issues_file} as JSON ({e})")
    if not isinstance(rows, list) or not all(isinstance(r, dict) for r in rows):
        usage(f"--issues-file: {issues_file} is not a JSON array of objects")
    file_open = []
    for r in rows:
        n, st, ct = r.get("number"), str(r.get("state") or "").upper(), r.get("createdAt")
        if not isinstance(n, int) or isinstance(n, bool) or n <= 0:
            continue
        if st == "OPEN" and n not in file_open:
            file_open.append(n)
        if st in ("OPEN", "CLOSED") and isinstance(ct, str) and ct:
            listed[n] = {"createdAt": ct, "state": st}
    if not issues:
        issues = file_open
        if not issues:   # nothing to ask: no fetch at all
            print(json.dumps({"repo": repo, "truncated": False, "errors": [], "limits": [], "issues": {},
                              "notes": ["--issues-file holds no OPEN issue; nothing was looked up"]}, ensure_ascii=False))
            sys.exit(0)

errors = []        # what stands in the way of an answer for every issue; those of one issue are added at the end
issue_reads = []   # reads about one issue that failed (#954)
limits = []   # those of errors that no further read would change (#940)
truncated = False


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def gh_json(cmd, what, errs=errors):
    r = run(cmd)
    if r.returncode != 0:
        errs.append(f"{what} failed: {(r.stderr or '').strip()[:160]}")
        return None
    try:
        return json.loads(r.stdout)
    except Exception:
        errs.append(f"{what} returned unparseable output")
        return None


def own(head, n):   # the same naming rule as BRANCH_OF in scripts/rest-queue.py: change both together
    return bool(re.fullmatch(r'idd/%d(-.*)?' % n, head or ""))


def read_issue(n):
    """(what issue-view answers for issue n, or None; why it could not be read)"""
    errs = []
    got = gh_json(GH_REST + ["issue-view", str(n), "--repo", repo, "--json", "createdAt,state,body"], f"gh issue view {n}", errs)
    if got is not None and not (isinstance(got, dict) and isinstance(got.get("createdAt"), str)):
        got, errs = None, [f"gh issue view {n} gave no creation time"]
    return got, errs


metas, to_read = dict(listed), [n for n in dict.fromkeys(issues) if n not in listed]
for n, (got, errs) in zip(to_read, gh_rest.each(read_issue, to_read)):   # eight at a time: one read for each issue is what a long call takes
    metas[n] = got
    issue_reads += errs


# ── fetch once for the whole call ────────────────────────────────────────────
def pulls(state):
    """The pages of the pull requests in `state`, newest-created first (GitHub's default order), each with whether it is the last."""
    def read(size, page):
        rows = gh_rest.api(f"repos/{repo}/pulls?state={state}&per_page={size}&page={page}", None, "pr-list")
        if not isinstance(rows, list) or not all(isinstance(it, dict) for it in rows):
            raise gh_rest.GhError("pr-list returned a page that is no list of pull requests")
        return rows
    return gh_rest.steady_pages(read)


def rows_of(found):
    return [{f: gh_rest._pr_value(it, f) for f in ("number", "body", "headRefName", "headRefOid", "createdAt", "mergedAt", "url")}
            for it in found]


opened = {}   # by number: a row can be on two pages
try:
    for rows, last in pulls("open"):
        for it in rows:
            opened.setdefault(it.get("number"), it)
        if last or len(opened) >= LIMIT:
            break
except gh_rest.GhError as e:
    opened = {}
    errors.append(f"gh pr list --state open failed: {str(e).strip()[:160]}")
open_prs = rows_of(opened.values())
if len(open_prs) >= LIMIT:
    truncated = True
    errors.append(f"open PR list reached its limit ({LIMIT}); older PRs were not checked")
    limits.append(errors[-1])


# The merged list, page by page (#955). E3 never reports a PR created before the issue, so reading stops at a page that ends
# before the oldest issue asked about, once FIRST merged ones were read. When it stops earlier (at one of its limits, or at a page
# that cannot be read), an issue created after the oldest PR read is still answered (#471): every unread one was created
# earlier still. The bound is the creation time, not the merge time: a PR created early and merged late sits far down the
# list. When the order is not the expected one, no issue is exempt.
merged_cut, merged_floor, merged_why, merged_failed, seen = True, None, "", False, {}
since = min((metas[n]["createdAt"] for n in issues if metas[n]), default="~")   # no issue could be read: no need to read on
ordered, floor, merged_count, reached = True, "~", 0, ""
try:
    for page, (rows, last) in enumerate(pulls("closed"), 1):
        times = [it.get("created_at") or "" for it in rows]   # the page overlaps the one before: ordered each, ordered all
        ordered = ordered and all(times) and all(a >= b for a, b in zip(times, times[1:]))
        for it in rows:
            if it.get("number") in seen:
                continue
            seen[it.get("number")] = it
            floor = min(floor, it.get("created_at") or "")
            merged_count += bool(it.get("merged_at"))
            if merged_count == MERGED_LIMIT:
                reached = f"{MERGED_LIMIT}"
                break
        merged_floor = floor if ordered and seen else None
        if last and not reached:
            merged_cut = False
            break
        if merged_floor and merged_floor < since and merged_count >= FIRST:
            break
        if reached or page == MERGED_PAGES:
            merged_why = f"merged PR list reached its limit ({reached or f'{MERGED_PAGES} pages of closed PRs'}); " \
                         + (f"read down to {merged_floor[:10]}, " if merged_floor else "") + "older merged PRs were not checked"
            break
except gh_rest.GhError as e:
    merged_failed, merged_why = True, f"gh pr list --state merged failed: {str(e).strip()[:160]}"
merged_prs = rows_of(it for it in seen.values() if it.get("merged_at"))
if merged_failed and not seen:   # nothing was read: no issue can be told
    merged_cut = False
    errors.append(merged_why)
elif merged_failed and merged_floor:
    merged_why += f" (read down to {merged_floor[:10]})"
if merged_cut:
    truncated = True
    if merged_floor is None:
        errors.append("merged PR list was not ordered newest-created first; the issue's creation time cannot bound it")
        limits.append(errors[-1])
merged_cut_matters = False


def merged_cut_covers(created):
    """True when the cut of the merged list cannot hide a PR that E3 would report for an issue created then."""
    return merged_floor is not None and merged_floor < created


branches, default = {}, None
notes = []
rm = run(["git", "-C", cwd, "remote"])
# #552: without any remote there is nothing to fetch, and git would read a directory named `origin`. That is an answer,
# not a failed lookup; only the clone's own idd/N branches can hold earlier work.
no_remote = not skip_branches and rm.returncode == 0 and not rm.stdout.strip()
if no_remote:
    notes.append("--cwd has no remote: no git fetch, no remote-tracking branches read; its own idd/N branches were read")
elif skip_branches:
    # #547: a clone without a remote (spec_archive.ref=local) has no remote-tracking branches to read
    notes.append("branch lookup skipped (--skip-branches): no git fetch, no remote-tracking branches read in --cwd")
else:
    f = run(["git", "-C", cwd, "fetch", "--quiet", "--prune", "origin"])
    if f.returncode != 0:
        errors.append(f"git fetch failed: {(f.stderr or '').strip()[:160]}")
    r = run(["git", "-C", cwd, "for-each-ref", "--format=%(refname:short)\t%(objectname)", "refs/remotes/origin"])
    if r.returncode == 0:
        for line in r.stdout.splitlines():
            name, _, oid = line.partition("\t")
            if name.startswith("origin/") and name != "origin/HEAD":
                branches[name[len("origin/"):]] = oid
    else:
        errors.append("git for-each-ref failed")
local_only = {}   # idd/N[-*] branches of the clone that origin does not have: a run that stopped before its push
if not skip_branches:
    r = run(["git", "-C", cwd, "for-each-ref", "--format=%(refname:lstrip=2)\t%(objectname)", "refs/heads/idd"])
    if r.returncode == 0:
        local_only = {name: oid for name, _, oid in (line.partition("\t") for line in r.stdout.splitlines())
                      if name not in branches}
    else:
        errors.append("git for-each-ref failed")

# ── a separate code repository (#861) ────────────────────────────────────────
code, code_lists, code_heads, code_unread = None, {"open": [], "merged": []}, set(), ""   # code: the repository of origin, when it is another one
code_cuts = {}   # why a list of it was not read whole -> when the oldest PR read was created: an issue created after that has it whole (#954)
if not skip_branches and not no_remote:
    kind, where = issueprs.place(cwd, repo)
    if kind == "other":
        code = where
        born = [metas[n]["createdAt"] for n in issues if metas[n]]
        for which in code_lists if born else ():   # each by itself: what one holds is not lost with the other
            try:
                whole, code_lists[which] = issueprs.listed(code, which, min(born), code_heads)
                if not whole:
                    code_cuts[f"the {which} pull requests of origin ({issueprs.name_of(code)}) were not read whole"] = \
                        code_lists[which][-1]["created_at"] if code_lists[which] else ""
            except (issueprs.Unread, gh_rest.GhError, OSError) as exc:
                errors.append(f"the {which} pull requests of origin ({issueprs.name_of(code)}) could not be read: {issueprs.shown(exc, 160)}")
                code_unread = "; ".join(x for x in (code_unread, errors[-1]) if x)
    elif kind == "not-github":
        notes.append(f"the pull requests of origin ({issueprs.shown(where)}) were not looked at: it is not a repository on github.com")
# The default branch comes from GitHub. The clone's refs/remotes/origin/HEAD is a snapshot from clone time and can
# point at an old feature branch (seen on a real clone), which makes every commit on the real default branch look
# unmerged. It is only the fallback when GitHub cannot be asked. With --skip-branches there are no branches to
# compare, so the default branch is not looked up at all (and origin/HEAD, a remote-tracking ref, is not read; #547).
if not skip_branches:
    rv = gh_json(GH_REST + ["repo-view", "--repo", code or repo, "--json", "defaultBranchRef"], "gh repo view")
    default = ((rv or {}).get("defaultBranchRef") or {}).get("name")
    if default is None and no_remote:   # no origin/HEAD to read: the clone's own main or master (PR #853 review)
        default = next((d for d in ("main", "master")
                        if run(["git", "-C", cwd, "rev-parse", "--verify", "--quiet", f"refs/heads/{d}"]).returncode == 0), None)
    elif default is None:
        h = run(["git", "-C", cwd, "symbolic-ref", "--short", "refs/remotes/origin/HEAD"])
        if h.returncode == 0 and h.stdout.strip().startswith("origin/"):
            default = h.stdout.strip()[len("origin/"):]
        else:
            default = next((d for d in ("main", "master") if d in branches), None)
    if default is None and not no_remote:
        errors.append("could not determine the default branch")

merged_heads = {p["headRefOid"] for p in merged_prs}
merged_heads |= code_heads   # squashed there: its branch is a leftover, whenever the issue was opened
stale = {b for b, oid in branches.items() if oid in merged_heads}

def unmerged(oid):   # an empty branch, or one merged by rebase or fast-forward, holds no work to continue
    r = run(["git", "-C", cwd, "rev-list", "--count", oid, "^" + (f"refs/heads/{default}" if no_remote else f"refs/remotes/origin/{default}")]) \
        if default in branches or no_remote and default else None
    return r is None or r.returncode != 0 or r.stdout.strip() != "0"


commit_refs = {}  # branch -> [commit message, ...] not on the default branch
if default:
    for b in branches:
        if b == default or b in stale:
            continue
        lr = run(["git", "-C", cwd, "log", "--format=%B%x1e", f"origin/{default}..origin/{b}"])
        if lr.returncode == 0:
            commit_refs[b] = [m for m in lr.stdout.split("\x1e") if m.strip()]


def reopened_after(n, when):
    """What an E3 entry says about it: `excused` (it was), and `events_unread` when that could not be read: it is not excused then."""
    r = run(["gh", "api", f"repos/{repo}/issues/{n}/events", "--paginate"])
    unread = {"excused": False, "events_unread": True}   # the issue is `blocked` then
    if r.returncode != 0:
        issue_reads.append(f"gh api events for #{n} failed; reopen exception not applied")
        return unread
    dec, s, i, times = json.JSONDecoder(), r.stdout.strip(), 0, []
    try:
        while i < len(s):
            obj, j = dec.raw_decode(s, i)
            times += [e.get("created_at", "") for e in obj if e.get("event") == "reopened"]
            i = j
            while i < len(s) and s[i].isspace():
                i += 1
    except Exception:
        issue_reads.append(f"gh api events for #{n} returned unparseable output; reopen exception not applied")
        return unread
    return {"excused": any(t > when for t in times)}


# E7 (#871): the one line of the body that is read, and only in the section idd-update writes
STATUS_PR = re.compile(r"\s*(?:[-*]\s+)?\*\*PR\*\*\s*[:：](.*)")
OWN_FULL = re.compile(r"(?:https://github\.com/%s/pull/|(?<![A-Za-z0-9_./-])%s#)(?=\d)" % (re.escape(repo), re.escape(repo)), re.I)


NOT_THERE = re.compile(r"<!--.*?(?:-->|$)|(~~?)(?!~)[^~]+\1")   # an HTML comment; struck-out text
MARKUP = re.compile(r"[`*]+|(?<![A-Za-z0-9_./-])_+")   # backticks and emphasis; the `_` of `a_b` and `a/_b` is part of a name
FOREIGN = re.compile(r"\[[^\[\]]*\]\((?![\s<]*#[0-9])[^)]*\)")   # after OWN_FULL: a link to anything but a PR here, whatever its text says
# `#P`; before it, in any order: PR, draft, open, an opening bracket, the text of a link whose address it is. Closed list
LEADING_PR = re.compile(r"(?:\s|(?:PR|draft|open)\b[:：]?|[<(（]|\[[^\[\]]*\]\(|\[)*(#[0-9]+)\S*\s*", re.I)


def leading(value):
    """The numbers of the references `value` starts with, separated by commas. `#328 (stacked on #327)` names 328 alone."""
    found = []
    for item in re.split("[,，、]", value):
        m = LEADING_PR.match(item)
        if m:
            found += numbers(m.group(1))[1]
        if item.strip() and not (m and m.end() == len(item)):
            break
    return found


def status_prs(body):
    """(the numbers the `**PR**:` lines under `## Current Status` start with, all numbers on those lines). The section
    ends at the next `#` or `##` heading."""
    here, found, on_line = False, [], []
    for line in _outside_fences((body or "").replace("\r\n", "\n")):
        if re.match(r"##?\s", line):
            here = line.rstrip() == "## Current Status"
        m = STATUS_PR.match(line) if here else None
        if m:
            value = FOREIGN.sub(" (a link) ", OWN_FULL.sub(" #", MARKUP.sub(" ", NOT_THERE.sub(" ", m.group(1)))))
            found += leading(value)
            on_line += numbers(value)[1]
    return found, on_line


def author_can_write(n):
    """True or False; None when GitHub did not say."""
    try:
        data = gh_rest.api(f"repos/{repo}/issues/{n}", None, "the issue's author")
    except gh_rest.GhError:
        return None
    return association(data) in TRUSTED if isinstance(data, dict) else None


out, code_cuts_matter = {}, {}
for n in issues:
    meta = metas[n]
    ev, issue_errs = [], []
    if meta is None:
        out[str(n)] = {"verdict": "unknown", "reason": f"could not read issue #{n}", "evidence": []}
        continue
    created, state = meta["createdAt"], meta["state"]
    if merged_cut and merged_cut_covers(created):
        notes.append(f"merged PR list was not read to its end; the oldest one read was created before #{n}, "
                     f"so no unread merged PR could be reported for it")
    elif merged_cut:
        merged_cut_matters = True
        issue_errs.append(merged_why)
    pat = precise(n)
    for p in open_prs:
        if p["createdAt"] < created or not pat.search(p.get("body") or ""):
            continue
        if declares(p["body"], n):
            ev.append({"kind": "E1", "ref": f"PR #{p['number']}", "pr": p["number"], "head": p["headRefName"],
                       "url": p.get("url"), "own": own(p["headRefName"], n)})
        else:
            ev.append({"kind": "E2", "ref": f"PR #{p['number']}", "pr": p["number"], "head": p["headRefName"], "url": p.get("url")})
    shown_only = []
    declared, (starts, on_line) = {e["pr"] for e in ev if e["kind"] == "E1"}, status_prs(meta.get("body"))
    passed_by = [f"PR #{p['number']} (on the **PR** line of issue #{n}, not counted: the line does not start with it)"
                 for p in open_prs if p["number"] in on_line and p["number"] not in declared.union(starts)]
    named = [p for p in open_prs if p["number"] in starts and p["number"] not in declared]
    if named:
        trusted = author_can_write(n)
        if trusted is None:
            issue_errs.append(f"the author of issue #{n} could not be read; what its body names "
                              f"({', '.join('PR #%d' % p['number'] for p in named)}) was not counted")
            issue_reads.append(issue_errs[-1])
        for p in named:
            ev.append({"kind": "E7", "ref": f"PR #{p['number']}", "pr": p["number"], "head": p["headRefName"],
                       "url": p.get("url"), "own": own(p["headRefName"], n), "trusted": bool(trusted)})
            if trusted is False:
                shown_only.append(f"PR #{p['number']} (E7, shown only: the author of issue #{n} cannot write to the repository)")
    if state == "OPEN":
        for p in merged_prs:
            if p["createdAt"] >= created and declares(p.get("body"), n):
                ev.append({"kind": "E3", "ref": f"PR #{p['number']}", "pr": p["number"], "head": p["headRefName"],
                           "url": p.get("url"), "mergedAt": p.get("mergedAt"),
                           **reopened_after(n, p.get("mergedAt") or "")})
    if code:
        home, name = issueprs.name_of(repo), issueprs.name_of(code)
        rx, mine, unread = issueprs.reference(n, home), {}, ""
        for which in ("open", "merged") if state == "OPEN" else ("open",):
            try:
                mine[which] = issueprs.matching(code_lists[which], rx, created)
            except issueprs.Unread as exc:
                unread = f"{which} pull requests of origin ({name}) could not be read: {issueprs.shown(exc, 160)}"
                issue_errs.append(unread)
                issue_reads.append(unread)
        for p in mine.get("open", ()):
            e = {"kind": "E1" if p["declared"] else "E2", "ref": f"PR {name}#{p['number']}", "pr": p["number"], "head": p["head"],
                 "url": p["url"], "repo": name}
            ev.append(dict(e, own=own(p["head"], n)) if p["declared"] else e)
        for p in mine.get("merged", ()):
            if p["declared"]:
                ev.append({"kind": "E3", "ref": f"PR {name}#{p['number']}", "pr": p["number"], "head": p["head"], "url": p["url"],
                           "repo": name, "mergedAt": p["merged_at"], **reopened_after(n, p["merged_at"])})
        cuts = [why for why, floor in code_cuts.items() if not floor or floor >= created]
        code_cuts_matter.update(dict.fromkeys(cuts))
        unread = unread or "; ".join(x for x in (code_unread, *cuts) if x)
    for b in sorted(branches):
        if b in stale or b == default:
            continue
        if own(b, n):
            ev.append({"kind": "E4", "ref": f"branch {b}", "branch": b})
        if any(declares(m, n, COMMIT_REFS) for m in commit_refs.get(b, [])):
            ev.append({"kind": "E6", "ref": f"commit on {b}", "branch": b})
    for b in sorted(local_only):
        if own(b, n) and local_only[b] not in merged_heads and unmerged(local_only[b]):
            ev.append({"kind": "E4", "ref": f"local branch {b}", "branch": b, "local": True})

    claims = [e for e in ev if e["kind"] == "E1" or (e["kind"] == "E7" and e["trusted"])]   # this PR addresses the issue
    blocking = [e for e in ev if (e in claims and not e["own"]) or (e["kind"] == "E3" and not e["excused"])]
    resume = [e for e in ev if (e in claims and e["own"]) or e["kind"] == "E4"]
    if blocking:
        verdict, reason = "blocked", "; ".join(f"{e['ref']} ({e['kind']})" for e in blocking)
    elif code and unread:   # a pull request that blocks may be among those not read (#861)
        verdict, reason = "unknown", "; ".join([unread] + [f"{e['ref']} ({e['kind']})" for e in resume])
    elif resume:
        verdict, reason = "resume", "; ".join(f"{e['ref']} ({e['kind']})" for e in resume)
    elif errors or issue_errs:
        verdict, reason = "unknown", "; ".join(errors + issue_errs)
    else:
        verdict, reason = "clear", ""
    if verdict != "blocked":
        reason = "; ".join(x for x in [reason] + shown_only + passed_by if x)
    out[str(n)] = {"verdict": verdict, "reason": reason, "evidence": ev}
    if merged_failed and not seen or merged_cut and not merged_cut_covers(created):
        out[str(n)]["merged_unread"] = merged_why

if merged_cut and (merged_cut_matters or merged_failed):
    errors.append(merged_why)
    limits += [] if merged_failed else [merged_why]
errors += [*code_cuts_matter, *dict.fromkeys(issue_reads)]
limits += code_cuts_matter
result = {"repo": repo, "truncated": truncated, "errors": errors, "limits": limits, "issues": out}
if notes:
    result["notes"] = notes
print(json.dumps(result, ensure_ascii=False))
PY
