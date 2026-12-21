"""workdirs.py — what is in the working folders of a repository besides its main one (#836, #850).

Two kinds of folder, and one way to look at each:

  linked worktree   every entry of `git worktree list` but the first, whatever its name and wherever it is.
  standalone clone  a folder directly under `<main folder>/.claude/worktrees/` with a git directory of its own:
                    `clone-<N>` (idd-clone.py), `rest-<N>` (rest-queue.py), or another name.

Everything here reads. Nothing is fetched, removed or changed: git runs without optional locks, and the numbers
about a remote are those of the last fetch.

What a row says (`look`):
  tracked    entries of `git status` that are not untracked files (staged or not, conflicts included)
  untracked  untracked files that git does not ignore. An ignored file is neither.
  detached   HEAD names no branch
  loose      commits reachable from HEAD that no branch, tag or remote-tracking ref reaches. A linked worktree
             shares the refs of its repository, so this is more than 0 only on a detached HEAD: removing the
             worktree leaves those commits with no name.
  unpushed   (standalone clone) commits reachable from HEAD or a local branch that no remote-tracking ref reaches
  stashes    (standalone clone) entries of `git stash list`; a linked worktree shares the stash of its repository
A value that could not be read is None, and `error` says why. None is never shown as 0.
"""

import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import gh_rest  # noqa: E402  (split_repo: which repository a URL names)

GIT_ENV_DROPPED = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY", "GIT_PREFIX")
WORKTREES = (".claude", "worktrees")
PR_LIMIT = 1000   # pull requests asked for in the one list; a list that holds this many may have been cut
PR_ORDER = ("OPEN", "MERGED", "CLOSED")


def git(cwd, *args, **extra_env):
    """(exit code, stdout without its last newline, stderr). Never raises for a git that fails."""
    env = dict({k: v for k, v in os.environ.items() if k not in GIT_ENV_DROPPED}, GIT_OPTIONAL_LOCKS="0", **extra_env)
    try:
        p = subprocess.run(["git", "-C", cwd, *args], capture_output=True, text=True, errors="surrogateescape", env=env)
    except OSError as exc:
        return 127, "", f"could not run git: {exc.strerror or exc}"
    return p.returncode, p.stdout.strip("\n"), p.stderr.strip()


def worktrees(root):
    """(main folder, [linked worktree, …]) of the repository that holds `root`, or (None, why).
    Each linked worktree: {"path", "head", "branch" (None when detached or bare), "detached", "bare", "locked",
    "prunable"}."""
    rc, out, err = git(root, "worktree", "list", "--porcelain", "-z")
    if rc != 0:
        return None, (err.splitlines() or [f"git worktree list exited {rc}"])[-1]
    entries, current = [], None
    for field in out.split("\0"):
        if not field:
            current = None
            continue
        key, _, value = field.partition(" ")
        if key == "worktree":
            current = {"path": value, "head": "", "branch": None, "detached": False, "bare": False, "locked": False,
                       "prunable": False}
            entries.append(current)
        elif current is None:
            return None, "git worktree list printed a field before any worktree"
        elif key == "HEAD":
            current["head"] = value
        elif key == "branch":
            current["branch"] = value[len("refs/heads/"):] if value.startswith("refs/heads/") else value
        elif key in ("detached", "bare", "locked", "prunable"):
            current[key] = True
    if not entries:
        return None, "git worktree list printed no worktree"
    return entries[0]["path"], entries[1:]


def count(cwd, *revs):
    rc, out, _ = git(cwd, "rev-list", "--count", *revs)
    return int(out) if rc == 0 and out.isdigit() else None


def look(path, standalone=False):
    """What is in the working folder `path` (see the module text). Never raises."""
    row = {"tracked": None, "untracked": None, "branch": None, "detached": None, "head": "", "loose": None,
           "missing": False, "error": ""}
    if standalone:
        row.update(unpushed=None, stashes=None)
    if not os.path.isdir(path):
        row.update(missing=True, error="the folder is not there")
        return row
    rc, out, err = git(path, "status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignore-submodules=none")
    if rc != 0:
        row["error"] = (err.splitlines() or [f"git status exited {rc}"])[-1][:200]
        return row
    tracked = untracked = 0
    fields = out.split("\0") if out else []
    i = 0
    while i < len(fields):
        entry = fields[i]
        i += 1
        if len(entry) < 3:
            continue
        if entry[:2] == "??":
            untracked += 1
        else:
            tracked += 1
            if entry[0] in "RC" or entry[1] in "RC":
                i += 1   # a rename or a copy is followed by the path it came from
    row.update(tracked=tracked, untracked=untracked)
    rc, name, _ = git(path, "symbolic-ref", "--quiet", "--short", "HEAD")
    row["detached"] = rc != 0
    row["branch"] = name if rc == 0 and name else None
    rc, head, _ = git(path, "rev-parse", "--verify", "--quiet", "HEAD^{commit}")
    row["head"] = head if rc == 0 else ""
    if row["head"]:
        row["loose"] = count(path, "HEAD", "--not", "--branches", "--tags", "--remotes")
    else:
        row["loose"] = 0   # a branch without a commit yet
    if standalone:
        row["unpushed"] = count(path, "--branches", "HEAD", "--not", "--remotes") if row["head"] else 0
        rc, out, _ = git(path, "stash", "list")
        row["stashes"] = len(out.splitlines()) if rc == 0 else None
    return row


def clones_under(main):
    """Standalone clones directly under <main>/.claude/worktrees: [{"path", "name", "kind", "issue"}], by name.
    kind is `clone` (clone-<N>), `rest` (rest-<N>) or `other-clone`. A folder reached through a link, a folder
    without a `.git` directory of its own (a linked worktree has a `.git` file) and a name that starts with a dot
    are left out."""
    parent = main
    for part in WORKTREES:
        parent = os.path.join(parent, part)
        if os.path.islink(parent) or not os.path.isdir(parent):
            return []
    found = []
    for name in sorted(os.listdir(parent)):
        path = os.path.join(parent, name)
        gitdir = os.path.join(path, ".git")
        if name.startswith(".") or os.path.islink(path) or os.path.islink(gitdir) or not os.path.isdir(gitdir):
            continue
        kind, issue = "other-clone", None
        for prefix, k in (("clone-", "clone"), ("rest-", "rest")):
            digits = name[len(prefix):]
            if name.startswith(prefix) and digits.isdigit() and not digits.startswith("0"):
                kind, issue = k, int(digits)
        found.append({"path": path, "name": name, "kind": kind, "issue": issue})
    return found


def pr_states(cwd, gh_repo=None):
    """({branch: [(number, state), …]}, complete) from one `gh pr list`, or (None, why) when gh did not answer.
    `complete` is False when the list holds PR_LIMIT entries: a branch that is not in it may still have one. A pull
    request from a fork is left out: its head is a branch of another repository."""
    cmd = ["gh", "pr", "list", "--state", "all", "--limit", str(PR_LIMIT), "--json", "number,state,headRefName,isCrossRepository"]
    if gh_repo:
        cmd += ["--repo", gh_repo]
    try:
        p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError) as exc:
        return None, f"gh could not be run ({type(exc).__name__})"
    if p.returncode != 0:
        return None, (p.stderr.strip().splitlines() or [f"gh exited {p.returncode}"])[-1][:200]
    try:
        rows = json.loads(p.stdout)
    except ValueError:
        return None, "gh did not print JSON"
    if not isinstance(rows, list):
        return None, "gh did not print a list"
    by_branch = {}
    for r in rows:
        if not isinstance(r, dict) or not isinstance(r.get("headRefName"), str) or not isinstance(r.get("state"), str) \
                or isinstance(r.get("number"), bool) or not isinstance(r.get("number"), int):
            return None, "an entry of the pull request list cannot be read"
        if r.get("isCrossRepository") is True:
            continue
        by_branch.setdefault(r["headRefName"], []).append((r["number"], r["state"].upper()))
    return by_branch, len(rows) < PR_LIMIT


def pr_text(branch, states, complete):
    """`#12 open`, `#12 merged (+2 more)`, `none`, `unknown`, or `-` for a folder that is on no branch."""
    if not branch:
        return "-"
    if states is None:
        return "unknown"
    prs = states.get(branch) or []
    if not prs:
        return "none" if complete else "unknown"
    best = sorted(prs, key=lambda pr: (PR_ORDER.index(pr[1]) if pr[1] in PR_ORDER else len(PR_ORDER), -pr[0]))[0]
    more = f" (+{len(prs) - 1} more)" if len(prs) > 1 else ""
    return f"#{best[0]} {best[1].lower()}{more}"


def listing(root, with_pr=True, gh_repo=None):
    """(rows, notes) for every linked worktree and standalone clone of the repository that holds `root`, or
    (None, [why]). A row is `look` plus "kind" (worktree, clone, rest, other-clone), "path", "issue", "pr",
    "locked", "prunable"."""
    main, linked = worktrees(root)
    if main is None:
        return None, [linked]
    rows, notes = [], []
    for wt in linked:
        row = look(wt["path"])
        if row["missing"] or row["error"]:   # git's own record stands in for what the folder cannot say
            row.update(branch=wt["branch"], detached=wt["detached"], head=wt["head"])
        row.update(kind="worktree", path=wt["path"], issue=None, locked=wt["locked"], prunable=wt["prunable"])
        rows.append(row)
    for clone in clones_under(main):
        row = look(clone["path"], standalone=True)
        row.update(kind=clone["kind"], path=clone["path"], issue=clone["issue"], locked=False, prunable=False)
        rows.append(row)
    states, complete = (None, False)
    if with_pr and any(r["branch"] for r in rows):
        states, complete = pr_states(main, gh_repo)
        if states is None:
            notes.append(f"pull requests could not be read ({complete}); the pr column says unknown")
            complete = False
        elif not complete:
            notes.append(f"the pull request list stopped at {PR_LIMIT} entries; a branch that is not in it says unknown")
    elif not with_pr:
        notes.append("pull requests were not asked for; the pr column says unknown")
    ref = repo_key(gh_repo, main) if gh_repo else origin_key(main)
    for row in rows:
        row["pr"] = pr_text(row["branch"], states, complete)
        # a standalone clone answers for the pull requests of the repository it is a clone of (review of PR #860):
        # one whose origin is another repository, or cannot be read, does not take this repository's by branch name
        if row["kind"] != "worktree" and row["pr"] not in ("-",) and (ref is None or origin_key(row["path"]) != ref):
            row["pr"] = "unknown"
    return rows, notes


def repo_key(spec, base):
    """('url', host, OWNER/REPO in lower case) for a repository URL or name, ('path', real path) for a local path
    read from `base`, or None."""
    if not spec:
        return None
    try:
        host, name = gh_rest.split_repo(spec)
        return ("url", (host or "github.com").lower(), name.lower())
    except gh_rest.UsageError:
        pass
    path = spec[len("file://"):] if spec.startswith("file://") else spec
    if re.match(r"^[A-Za-z][A-Za-z0-9+.-]*://", path) or (":" in path.split("/")[0] and not os.path.isabs(path)):
        return None   # another kind of URL: not judged
    real = os.path.realpath(os.path.join(base, path)).rstrip("/")
    return ("path", real[:-len("/.git")] if real.endswith("/.git") else real)


def origin_key(folder):
    rc, url, _ = git(folder, "remote", "get-url", "origin")
    return repo_key(url, folder) if rc == 0 and url else None


def number(value):
    return "?" if value is None else str(value)


def line(row):
    """One tab-separated line of a row: kind, path, branch, pr=, changes=<tracked>+<untracked>, loose= or unpushed=,
    and what needs a second look."""
    if row["detached"]:
        where = f"(detached HEAD {row['head'][:10] or '?'})"
    else:
        where = row["branch"] or "?"
    last = f"unpushed={number(row['unpushed'])}" if "unpushed" in row else f"loose={number(row['loose'])}"
    flags = []
    if row["missing"]:
        flags.append("folder-missing")
    elif row["error"]:
        flags.append("unreadable: " + row["error"])
    if row["detached"]:
        flags.append("DETACHED")
    if row["loose"]:
        flags.append(f"{row['loose']} commit(s) on no branch or tag: removing this folder leaves them without a name")
    if row.get("stashes"):
        flags.append(f"stashes={row['stashes']}")
    if row["locked"]:
        flags.append("locked")
    if row["prunable"]:
        flags.append("prunable")
    return "\t".join([row["kind"], row["path"], where, f"pr={row['pr']}",
                      f"changes={number(row['tracked'])}+{number(row['untracked'])}", last, "; ".join(flags)])
