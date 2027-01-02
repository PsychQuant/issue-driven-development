"""workdirs.py — what is in the working folders of a repository besides its main one (#836, #850).

Two kinds of folder, and one way to look at each:

  linked worktree   every entry of `git worktree list` but the first, whatever its name and wherever it is.
  standalone clone  a folder directly under `<main folder>/.claude/worktrees/` with a git directory of its own:
                    `clone-<N>` (idd-clone.py), `rest-<N>` (rest-queue.py), or another name; and the clone of an
                    issue at the place `idd-clone.py create --dir` was given (#880).

`nested_repositories` answers another question: which git repositories lie below a folder that is about to be removed,
and may hold something that is nowhere else (#880). As a program, for idd-worktree.sh: `workdirs.py nested <dir>` prints
one line for each, `<path below dir>: <why>`, and exits 0; exit 2 on a usage error.

Everything here reads. Nothing is fetched, removed or changed: git runs without optional locks, and the numbers
about a remote are those of the last fetch.

What a row says (`look`):
  tracked    entries of `git status` that are not untracked files (staged or not, conflicts included)
  untracked  untracked files that git does not ignore. An ignored file is neither.
  detached   HEAD names no branch
  loose      commits reachable from HEAD that no branch, tag or remote-tracking ref reaches. A linked worktree
             shares the refs of its repository, so this is more than 0 only on a detached HEAD: removing the
             worktree leaves those commits with no name.
  own_log    (linked worktree) commits only this worktree's own records reach: its HEAD reflog, ORIG_HEAD, FETCH_HEAD
             and the refs git keeps for one worktree (refs/bisect, refs/worktree, refs/rewritten). `git worktree
             remove` deletes those records with the folder (#863). Not counted: a commit that a branch, a tag, any
             other shared ref, HEAD of this worktree (that is `loose`) or a shared reflog (of a branch, of another ref, of
             the main folder's HEAD) still reaches. Mostly versions from before an amend or a rebase, so they are
             kept apart from `loose`.
  unpushed   (standalone clone) commits reachable from HEAD or a local branch that no remote-tracking ref reaches
  stashes    (standalone clone) entries of `git stash list`; a linked worktree shares the stash of its repository
A value that could not be read is None, and `error` says why. None is never shown as 0.
"""

import json
import os
import re
import shlex
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import gh_rest  # noqa: E402  (split_repo: which repository a URL names)
import mainworktree  # noqa: E402  (#865)

GIT_ENV_DROPPED = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY", "GIT_PREFIX",
                   "GIT_CONFIG")   # `git config` would read the file it names (#667); rest-queue.py starts no git with it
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
    main = entries[0]["path"]
    try:
        main = mainworktree.find(root, git)   # in a submodule checkout git prints the git directory first (#865)
    except mainworktree.NoMain:
        pass   # a bare repository: its worktrees are listed, and it has no folder that could hold clones
    return main, entries[1:]


def count(cwd, *revs):
    rc, out, _ = git(cwd, "rev-list", "--count", *revs)
    return int(out) if rc == 0 and out.isdigit() else None


SHA = re.compile(r"[0-9a-f]{40}(?:[0-9a-f]{24})?")
OWN_REFS = ("refs/bisect/", "refs/worktree/", "refs/rewritten/")   # what git keeps for one worktree (gitrepository-layout)


def _log_ids(path):
    """The object ids of the reflog file at `path` (none when it is not there): of both columns, since git keeps what an
    entry moved from as well as what it moved to, and the entry before can have expired. A row of zeros is no object."""
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return {m for line in fh for m in line.split(" ", 2)[:2] if SHA.fullmatch(m) and m.strip("0")}
    except FileNotFoundError:
        return set()


def own_log(path):
    """How many commits only the records of the linked worktree at `path` reach (see `own_log` above), or None."""
    rc, own, _ = git(path, "rev-parse", "--absolute-git-dir")
    rc2, common, _ = git(path, "rev-parse", "--git-common-dir")
    rc3, storage, _ = git(path, "config", "--get", "extensions.refstorage")
    if rc or rc2 or storage not in ("", "files"):   # another storage keeps reflogs elsewhere: not read as 0
        return None
    common = os.path.realpath(os.path.join(path, common))
    rc, refs, _ = git(path, "for-each-ref", "--format=%(objectname) %(refname)")
    if rc:
        return None
    try:
        mine = _log_ids(os.path.join(own, "logs", "HEAD"))
        for name in ("ORIG_HEAD", "FETCH_HEAD"):
            try:
                with open(os.path.join(own, name), encoding="utf-8", errors="replace") as fh:
                    mine |= {m for m in (line.split()[0] for line in fh if line.split()) if SHA.fullmatch(m)}
            except FileNotFoundError:
                pass
        kept = _log_ids(os.path.join(common, "logs", "HEAD"))
        for here, _, names in os.walk(os.path.join(common, "logs", "refs")):
            for name in names:
                kept |= _log_ids(os.path.join(here, name))
    except OSError:
        return None
    for ref in refs.splitlines():
        sha, _, name = ref.partition(" ")
        (mine if name.startswith(OWN_REFS) else kept).add(sha)
    rc, head, _ = git(path, "rev-parse", "--verify", "--quiet", "HEAD")
    if rc == 0 and head:
        kept.add(head)
    if not mine - kept:
        return 0
    env = dict({k: v for k, v in os.environ.items() if k not in GIT_ENV_DROPPED}, GIT_OPTIONAL_LOCKS="0")
    ask = lambda args, lines: subprocess.run(["git", "-C", path, *args], input="\n".join(lines) + "\n",
                                             capture_output=True, text=True, env=env)
    # an entry can name a commit git has pruned already; `^{commit}` also turns a fetched tag into its commit
    p = ask(["cat-file", "--batch-check=%(objectname) %(objecttype)"], [sha + "^{commit}" for sha in sorted(mine | kept)])
    if p.returncode != 0:
        return None
    there = [l.split(" ")[0] if l.endswith(" commit") else None for l in p.stdout.splitlines()]
    if len(there) != len(mine | kept):
        return None
    commit = dict(zip(sorted(mine | kept), there))
    p = ask(["rev-list", "--count", "--stdin"], [commit[s] for s in sorted(mine) if commit[s]]
            + ["^" + commit[s] for s in sorted(kept) if commit[s]])
    if not any(commit[s] for s in mine):
        return 0
    return int(p.stdout) if p.returncode == 0 and p.stdout.strip().isdigit() else None


def look(path, standalone=False):
    """What is in the working folder `path` (see the module text). Never raises."""
    row = {"tracked": None, "untracked": None, "branch": None, "detached": None, "head": "", "loose": None,
           "missing": False, "error": ""}
    if not standalone:
        row["own_log"] = None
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
    if not standalone:
        row["own_log"] = own_log(path)
    if standalone:
        row["unpushed"] = count(path, "--branches", "HEAD", "--not", "--remotes") if row["head"] else 0
        rc, out, _ = git(path, "stash", "list")
        row["stashes"] = len(out.splitlines()) if rc == 0 else None
    return row


CLONE_MARK = "idd-clone-mark"   # in the git directory of a clone idd-clone.py made (its MARK_NAME)
REST_MARK = "idd-rest-mark"     # the same for the clone rest-queue.py makes for an issue (lib/reststate.py MARK_NAME)


def one_origin(one, two):
    """Whether origin names the same repository in both folders: by host and name, else by the address as it is written, a
    path by the folder it leads to."""
    said = []
    for folder in (one, two):
        rc, url, _ = git(folder, "remote", "get-url", "origin")
        if rc != 0 or not url:
            return False
        host, name, over_ssh = gh_rest.parse_repo_url(url) or ("", "", False)
        said.append(((gh_rest._ssh_host(host) if over_ssh else host).lower(), name.lower()) if name
                    else url if "://" in url else os.path.realpath(os.path.join(folder, url)))
    return said[0] == said[1]


def made_from(cwd):
    """(top, main): the top of the working tree that holds `cwd`, and the main folder it was made from: for a linked
    worktree the main working tree, for a clone with one of the two marks above its `root`, for a submodule of either
    the same submodule there, when it is checked out. None when it is none of these (a main folder, a worktree of a
    bare repository, no repository). Raises NoMain when it is one and its main folder is not there or cannot be told
    (#420, #880). The `root` of a mark counts only when it is the top of a git working tree with the origin of the clone:
    any folder can stand where the main one was before it moved away."""
    rc, top, _ = git(cwd, "rev-parse", "--show-toplevel")
    if rc != 0 or not top:
        return None
    try:
        main = mainworktree.find(cwd, git)
    except mainworktree.NoMain:
        if git(cwd, "config", "--type=bool", "--get", "core.bare")[1] == "true":
            return None
        raise
    if os.path.realpath(main) != os.path.realpath(top):
        return top, main
    rc, gitdir, _ = git(cwd, "rev-parse", "--absolute-git-dir")
    if rc != 0:
        raise mainworktree.NoMain(f"git names no git directory for {top}")
    for name in (CLONE_MARK, REST_MARK):
        path = os.path.join(gitdir, name)
        if not os.path.lexists(path):
            continue
        try:
            with open(path, encoding="utf-8") as fh:
                root = json.load(fh)["root"]
            there = os.path.isabs(root) and os.path.isdir(root)
        except (OSError, ValueError, KeyError, TypeError):
            raise mainworktree.NoMain(f"the mark {path}, which names the main folder of this clone, cannot be read")
        if not there:
            raise mainworktree.NoMain(f"{root}, the main folder of the clone {top}, is not there")
        rc, own, _ = git(root, "rev-parse", "--show-toplevel")
        if rc != 0 or os.path.realpath(own) != os.path.realpath(root) or not one_origin(root, top):
            raise mainworktree.NoMain(f"{root}, where the main folder of the clone {top} was, is no working tree of its origin now")
        return top, root
    rc, outer, _ = git(cwd, "rev-parse", "--show-superproject-working-tree")
    step = made_from(outer) if rc == 0 and outer else None
    if step:
        there = os.path.join(step[1], os.path.relpath(os.path.realpath(top), os.path.realpath(step[0])))
        if os.path.lexists(os.path.join(there, ".git")):
            return top, there
    return None


def looks_bare(path):
    """Whether `path` is itself laid out as a git directory."""
    return os.path.isfile(os.path.join(path, "HEAD")) and all(os.path.isdir(os.path.join(path, d)) for d in ("objects", "refs"))


def nested_repositories(top):
    """[(path below `top`, why)] of the git repositories below the folder `top`, other than its own, that may hold
    something no other place has. git says nothing of one in an ignored folder, and it goes with the folder (#880).
    Left out, because it was read and nothing of its own was found (a closed list): a repository with a `.git` folder,
    not below a `.claude/worktrees`, without the mark of idd-clone.py, without linked worktrees and submodules, whose
    `git status` is empty and whose every ref and HEAD a remote-tracking ref reaches (a package a build checked out); a
    bare one that is a mirror (`remote.origin.mirror`, the cache of a package manager). Commits only a reflog reaches
    and files git ignores there are not looked at. A folder that cannot be read is named as well."""
    found = []
    unread = lambda exc: found.append((os.path.relpath(exc.filename or top, top), f"it could not be read ({exc.strerror})"))
    for here, dirs, files in os.walk(top, onerror=unread):
        why = None
        if ".git" in dirs or ".git" in files:
            why = None if here == top else _own_work(here)
            dirs[:] = [d for d in dirs if d != ".git"]
        elif here != top and looks_bare(here):
            rc, mirror, _ = git(here, "--git-dir", here, "config", "--type=bool", "--get", "remote.origin.mirror")
            why, dirs[:] = None if rc == 0 and mirror == "true" else "a bare repository", []
        if why:
            found.append((os.path.relpath(here, top), why))
        dirs.sort()
    return found


def _own_work(path):
    """Why the repository in the folder `path` may hold something that is nowhere else, or None."""
    gitdir, quiet = os.path.join(path, ".git"), ("-c", "core.fsmonitor=false")
    if os.path.islink(gitdir) or not os.path.isdir(gitdir):
        return "a linked worktree or a submodule of another repository"
    if os.path.lexists(os.path.join(gitdir, CLONE_MARK)):
        return "a clone made with idd-clone.py"
    if os.path.dirname(path).split(os.sep)[-2:] == list(WORKTREES):
        return "a repository of its own in .claude/worktrees"
    rc, top, _ = git(path, "rev-parse", "--show-toplevel")
    if rc != 0 or os.path.realpath(top) != os.path.realpath(path):   # git goes on to the folder above past a broken one
        return "a repository git cannot read"
    try:
        if any(os.path.isdir(d) and os.listdir(d) for d in (os.path.join(gitdir, "worktrees"), os.path.join(gitdir, "modules"))):
            return "a repository with linked worktrees or submodules"
    except OSError as exc:
        return f"a repository that could not be read ({exc.strerror})"
    rc, out, _ = git(path, *quiet, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none")
    rc2, ahead, _ = git(path, "rev-list", "--count", "--all", "--not", "--remotes")
    if rc != 0 or rc2 != 0 or not ahead.isdigit():
        return "a repository git cannot read"
    if out:
        return "a repository with changes or untracked files"
    return None if ahead == "0" else f"a repository with {ahead} commit(s) no remote-tracking ref reaches"


PLACES = "idd-clone-places"   # in the common git directory: where `idd-clone.py create --dir` put the clone of an issue


class PlacesUnreadable(Exception):
    pass


def places_file(main):
    """The record of the given places (git's own config format, `clone.<N>.dir`). It is in the git directory every
    linked worktree shares, so a session that may write only in its worktree can write it (#880)."""
    rc, out, err = git(main, "rev-parse", "--git-common-dir")
    if rc != 0 or not out:
        raise PlacesUnreadable((err.splitlines() or ["git named no git directory"])[-1])
    return os.path.join(os.path.realpath(os.path.join(main, out)), PLACES)


def given_places(main):
    """{issue: path} of the clones `create --dir` made for the main folder `main`. Raises PlacesUnreadable."""
    path = places_file(main)
    if not os.path.lexists(path):
        return {}
    rc, out, err = git(main, "config", "--file", path, "-z", "--get-regexp", r"^clone\.[1-9][0-9]*\.dir$")
    if rc not in (0, 1):   # 1: no such key
        raise PlacesUnreadable((err.splitlines() or [f"git config exited {rc}"])[-1])
    return {int(key.split(".")[1]): value for key, _, value in (e.partition("\n") for e in out.split("\0") if e)}


def forget(main, n):
    """The command that takes the recorded place of #n out, for a person who knows that the clone is gone."""
    return f"git config --file {shlex.quote(places_file(main))} --remove-section clone.{n}"


def own_git_dir(path):
    gitdir = os.path.join(path, ".git")
    return not os.path.islink(path) and not os.path.islink(gitdir) and os.path.isdir(gitdir)


def clones_under(main, given):
    """Standalone clones directly under <main>/.claude/worktrees: [{"path", "name", "kind", "issue"}], by name, then
    those of `given` ({issue: path}, given_places), by issue number. kind is `clone` (clone-<N>, or
    a path of `given`), `rest` (rest-<N>) or `other-clone`. A folder reached through a link, a folder without a `.git`
    directory of its own (a linked worktree has a `.git` file) and a name that starts with a dot are left out."""
    at = {path: issue for issue, path in given.items()}
    found = [c for c in _below(main) if c["path"] not in at]
    return found + [{"path": path, "name": os.path.basename(path), "kind": "clone", "issue": issue}
                    for issue, path in sorted(given.items()) if own_git_dir(path)]


def _below(main):
    parent = main
    for part in WORKTREES:
        parent = os.path.join(parent, part)
        if os.path.islink(parent) or not os.path.isdir(parent):
            return []
    found = []
    for name in sorted(os.listdir(parent)):
        path = os.path.join(parent, name)
        if name.startswith(".") or not own_git_dir(path):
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
    try:
        given = given_places(main)
    except PlacesUnreadable as why:
        given = {}
        notes.append(f"the places given to idd-clone.py create --dir could not be read ({why}); a clone there is not listed")
    for clone in clones_under(main, given):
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
    own-log= (`-` for a clone), and what needs a second look."""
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
    if row.get("own_log"):
        flags.append(f"{row['own_log']} commit(s) only this worktree's own reflog reaches: removing it deletes that reflog")
    if row.get("stashes"):
        flags.append(f"stashes={row['stashes']}")
    if row["locked"]:
        flags.append("locked")
    if row["prunable"]:
        flags.append("prunable")
    return "\t".join([row["kind"], row["path"], where, f"pr={row['pr']}",
                      f"changes={number(row['tracked'])}+{number(row['untracked'])}", last,
                      f"own-log={number(row['own_log']) if 'own_log' in row else '-'}", "; ".join(flags)])


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "nested" or not os.path.isdir(sys.argv[2]):
        print("usage: workdirs.py nested <dir>", file=sys.stderr)
        sys.exit(2)
    for where, reason in nested_repositories(os.path.realpath(sys.argv[2])):
        sys.stdout.buffer.write(os.fsencode(f"{where!r}: {reason}\n" if "\n" in where else f"{where}: {reason}\n"))
