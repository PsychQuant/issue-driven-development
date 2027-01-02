#!/usr/bin/env python3
"""marketplace-members.py — is this repository a plugin of some marketplace, and under which name (#549, #574).

The marketplace half of idd-close Step 6.5 (references/distribution-detection.md). It was a jq filter written
out in four places that kept only entries whose `source` is a string: an entry with an object source was dropped
before it was looked at, and the closing comment then said `not a distribution repo` about a repository the check
had not judged. This is the one implementation; the skill, the reference and scripts/lib call it.

Usage:
    marketplace-members.py scan --repo-root DIR [--cwd DIR] [--issue N [--github-repo R]]

Walks from DIR up to HOME (or `/`) and reads each `.claude-plugin/marketplace.json` on the way. It stops at the
first one that lists this repository; one that does not list it does not end the walk.

An entry is judged by its `source`. Only these forms are judged, and no other form is judged by its likeness to
one of them:
    a string                             a directory of the marketplace, read by two rules and no third (#815):
                                         a bare name (no `/`, not `.` or `..`) under metadata.pluginRoot when the
                                         marketplace sets one; every other string, and a bare name that is no
                                         directory there, as a path from the marketplace root. A member when the
                                         directory is the repository root or lies inside it; a directory elsewhere
                                         is judged and is not a member.
    {"source": "github", "repo": R}      R is OWNER/REPO, on github.com.
    {"source": "url", "url": U}          U is a git URL (https, http, ssh, or git@host:owner/repo).
    {"source": "git-subdir", "url": U}   U is a git URL or the OWNER/REPO shorthand, on github.com.
An object entry is a member when its repository is the one `git remote get-url origin` names in DIR (same host,
same OWNER/REPO, letter case and a trailing `.git` aside). A `git-subdir` member whose `path` is a directory in DIR with
files that git tracks has that directory, as a path entry has (#998); otherwise its directory is not known. When it names
another repository the entry is judged and is not a member. Every other entry is NOT JUDGED, which is not the same as "not a member": the source types
`npm`, `archive` and `command` (they name no repository), a type outside this list, a `repo` or `url` that cannot
be read as a repository, an origin that cannot be read, a `source` that is neither a string nor an object, a
string that names no existing directory by either rule (or is empty), a bare name when metadata.pluginRoot is set
but is not a relative path inside the marketplace (or `metadata` is not an object), and a marketplace.json that is
not valid JSON or whose `plugins` is not a list.

A marketplace host (#574, #816). With --issue N, in a repository that holds its own marketplace.json, the candidates
are narrowed to the plugins the issue's change touched, and to none when it touched no plugin. This turns a sync
offer into a silent skip, so it happens only on positive evidence. ALL of these hold, or nothing is narrowed and
the answer is the one without --issue (the list is closed):
    1. N is a number;
    2. the marketplace.json that lists the candidates is DIR's own (DIR/.claude-plugin/marketplace.json), and the
       directory of every candidate in DIR is known: a path entry, or a `git-subdir` of this repository whose `path`
       is a directory in it with files that git tracks;
    3. DIR is the top of a git working tree;
    4. the issue's change was found: a merged pull request that declares the issue and whose file list was read
       whole (only with --github-repo R, below), or `git log -E --grep` with the bounded pattern of
       scripts/issue-ref.py (the lookup of idd-close Step 1.6, #348: `#31` does not find `#310`) finds at least one
       commit;
    5. what was found changed at least one file;
    6. when no candidate was touched: every entry of that marketplace.json is accounted for — none was left
       not judged, and every path entry is a directory in the repository. Otherwise the change may be about
       the entry that is not accounted for, and the candidates stay as they were.
The files read are those of the pull requests and of the local commits together: more files can only add a touched
plugin. A plugin is touched when a changed file is inside its source directory. Every changed path is read: a moved
file counts at its old and its new path (--no-renames; `previous_filename` of a pull request), and a merge commit
counts with what it changed against its first parent (--diff-merges=first-parent; a git too old for it fails, which
is "no commit found"). When `.claude-plugin/marketplace.json` itself was changed, every candidate is kept: the file
does not say which plugin the change is about.

The merged pull request (#816). The local history can lack the issue's commits (a squash merge on GitHub, a default
branch that was not updated), and an older commit that only mentions the number then stood for the issue. With
--github-repo R (the repository the issue lives in) the merged pull requests that DECLARE the issue are looked up
first (lib/issueprs.py: in R by #N or R#N when origin of DIR is R, in origin's repository by R#N only when origin is
another repository on github.com), and the files of each are read from GitHub. Only these outcomes, no other:
    a declaring pull request, files read whole     its files count, with the local commits' files
    a declaring pull request, files or list cut    nothing is narrowed; a `Commits read` note says so
    the lookup ran whole and found none            the local history alone (the direct-commit path); the note says so
    the lookup failed, or origin is no github.com  the local history alone, as before #816; the note says so
    repository
A local commit cites the number when its message holds `#N` not after a repository-reference character and not
before a digit, or, with --github-repo R, R's own `R#N` (the guards of references/pr-issue-matching.md; `#31` does not
find `#310`, and `#31` with another repository in front is another issue).
Without --github-repo nothing is asked of GitHub. A --github-repo that names no repository, the empty one included,
narrows nothing, and a `Commits read` note says so.

stdout — tab-separated rows, exit 0:
    verdict    member | none | undetermined | untouched     exactly one row, first
                 member        at least one candidate
                 none          no marketplace.json on the way up, or every entry was judged and none is this one
                 undetermined  no candidate, and at least one entry was not judged
                 untouched     a host where the change of issue N touched no plugin (no candidate)
    candidate  NAME                                  the plugin names, most specific to --cwd first, then in
                                                     manifest order
    unjudged   NAME  REASON                          one row for each entry that was not judged
    detected   TEXT                                  the text of the `- **Detected**:` audit line for the case
                                                     that nothing is distributed (absent when the verdict is member)
                                                     — untouched: `no plugin touched (skipped)`
    note       TEXT                                  further audit bullets, for any verdict
A URL is never printed: it can hold a credential.

Exit 2 on a usage error (no --repo-root, or one that is not a directory), with nothing on stdout.
"""
import argparse
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402
import issueprs  # noqa: E402
import issuerefs  # noqa: E402  (#348: the bounded pattern of a commit lookup)

OWN = ".claude-plugin/marketplace.json"   # the host's own manifest, as git names it

MANIFEST = os.path.join(".claude-plugin", "marketplace.json")
NO_REPOSITORY = ("npm", "archive", "command")       # source types that name no repository
SHORTHAND = {"github": True, "url": False, "git-subdir": True}   # type → is OWNER/REPO accepted
FIELD = {"github": "repo", "url": "url", "git-subdir": "url"}
_TYPE = re.compile(r"[A-Za-z0-9_-]{1,40}")
_CONTROL = re.compile(r"[\x00-\x1f\x7f]")


def repository_of(spec, shorthand, url):
    """(host, 'owner/repo' in lower case) of a repository named by `spec`, else None."""
    if not isinstance(spec, str) or not spec:
        return None
    is_url = bool(re.match(r"(https?|ssh)://|git@", spec))
    if is_url and not url:
        return None
    if not is_url and not (shorthand and len(spec.split("/")) == 2):
        return None
    try:
        host, repo = gh_rest.split_repo(spec)
    except gh_rest.UsageError:
        return None
    return (host or "github.com"), repo.lower()


def origin_of(root):
    """The repository `origin` names in `root`, else None."""
    try:
        proc = subprocess.run(["git", "-C", root, "remote", "get-url", "origin"], capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    return repository_of(proc.stdout.strip(), shorthand=False, url=True)


def git_lines(root, args, separator="\n"):
    """The non-empty output items of `git -C root …`, or None when git cannot be run or fails."""
    try:
        proc = subprocess.run(["git", "-C", root] + args, capture_output=True, text=True, encoding="utf-8",
                              errors="replace", timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if proc.returncode != 0:
        return None
    return [item for item in re.split(f"[{separator}\n]", proc.stdout) if item.strip()]


class Scan:
    def __init__(self, root, cwd):
        self.root = os.path.realpath(root)
        self.cwd = os.path.realpath(cwd)
        self.unjudged = []      # (name, reason)
        self.market = None      # the directory of the marketplace.json that lists the candidates
        self.unresolved = 0     # path entries of that marketplace.json that are no directory in the repository
        self._origin = False    # False: not read yet
        self.refused = None     # why the candidates were not narrowed although the issue has a merged pull request

    def touched(self, issue, found, github_repo=None):
        """What the issue's change touched, or None when nothing is narrowed (the six conditions of the docstring):
        {"kept": the candidates it touched, "subject": what was read, "read": the same with the commit ids,
        "tail": why only the local history was read, or ""}."""
        if self.market != self.root or any(row[3] is None for row in found):
            return None
        top = git_lines(self.root, ["rev-parse", "--show-toplevel"])
        if not top or os.path.realpath(top[0]) != self.root:
            return None
        own = None   # the repository the issue lives in, whose R#N counts in the local history too (#993)
        if github_repo is not None:
            try:
                own = issueprs.name_of(github_repo) if github_repo else None   # "" would be the repository of the cwd
            except gh_rest.UsageError:
                pass
            if own is None:   # with #N alone some of the issue's commits would be left out without a word
                self.refused = "the repository of the issue is not known; the candidates were not narrowed"
                return None
        # an issue number, as scripts/issue-ref.py takes it; after the repository, because a new shell loses both values
        if not re.fullmatch(r"[1-9][0-9]{0,8}", issue or ""):
            return None
        # the merged pull requests that declare the issue, read from GitHub (#816)
        pulls, pull_files, why = "", set(), ""
        if own is not None:
            why = "the merged pull requests could not be read"
            try:
                got = issueprs.lookup(self.root, github_repo, issue, "merged")
                declared = sorted((p for p in got["prs"] or [] if p["declared"]), key=lambda p: p["number"])
                where = issueprs.name_of(got["repo"]) if got["repo"] else ""
                if declared and not got["complete"]:
                    self.refused = (f"the list of merged pull requests of {where} was not read whole; "
                                    "the candidates were not narrowed")
                    return None
                for p in declared:
                    try:
                        pull_files.update(issueprs.files(got["repo"], p["number"]))
                    except issueprs.Unread:
                        self.refused = (f"the files of merged PR #{p['number']} of {where} could not be read whole; "
                                        "the candidates were not narrowed")
                        return None
                if declared:
                    pulls = f"merged PR {', '.join('#%d' % p['number'] for p in declared)} of {where}"
                    why = ""
                elif got["prs"] is None:
                    why = "origin is not a repository on github.com, its pull requests were not read"
                elif got["complete"]:
                    why = f"no merged pull request declares #{issue}"
            except (issueprs.Unread, gh_rest.UsageError, gh_rest.GhError, OSError):
                pass
        # the local history: the commits that cite the number, bounded (#348): #31 does not find #310; R#31 does (#993)
        grep = "--grep=" + issuerefs.git_ere(int(issue), repo=own)
        commits = git_lines(self.root, ["log", "-E", grep, "--format=%h"])
        files = git_lines(self.root, ["log", "-E", grep, "--name-only", "--format=", "-z", "--no-renames",
                                      "--diff-merges=first-parent"], separator="\0")
        if pulls and (commits is None or files is None):   # not read is not "no local commit" (review of PR #860)
            self.refused = "the local history could not be read; the candidates were not narrowed"
            return None
        if not pulls and (not commits or not files):
            return None
        commits, files = commits or [], set(files or []) | pull_files
        if not files:
            return None
        count = f"the {len(commits)} commit{'' if len(commits) == 1 else 's'} citing #{issue}"
        ids = ", ".join(commits[:5]) + (f" and {len(commits) - 5} more" if len(commits) > 5 else "")
        if pulls:
            size = f"{len(pull_files)} file{'' if len(pull_files) == 1 else 's'}"
            if commits:
                subject = f"{pulls} ({size}) and {count} in the local history"
                read = f"{subject} ({ids})"
            else:
                subject = read = f"{pulls} ({size}; no commit citing #{issue} in the local history)"
        else:
            subject, read = f"the commits citing #{issue}", f"{count} ({ids})"
        tail = f"; read from the local history ({why})" if why else ""
        if OWN in files:
            return {"kept": found, "subject": subject, "read": read, "tail": tail}
        kept = []
        for row in found:
            inside = {os.path.relpath(row[3], self.root), row[4]}
            if "." in inside or any(name == d or name.startswith(d + "/") for name in files for d in inside):
                kept.append(row)
        if not kept and (self.unjudged or self.unresolved):
            return None
        return {"kept": kept, "subject": subject, "read": read, "tail": tail}

    def origin(self):
        if self._origin is False:
            self._origin = origin_of(self.root)
        return self._origin

    def inside_root(self, path):
        return path == self.root or path.startswith(self.root.rstrip("/") + "/")

    def object_entry(self, source):
        """'member', 'other', or the reason the entry is not judged."""
        kind = source.get("source")
        if not isinstance(kind, str) or not _TYPE.fullmatch(kind):
            return "source has no type"
        if kind in NO_REPOSITORY:
            return f"source type {kind} names no repository to compare"
        if kind not in FIELD:
            return f"source type {kind} is not a known type"
        named = repository_of(source.get(FIELD[kind]), shorthand=SHORTHAND[kind], url=kind != "github")
        if named is None:
            return f"its {FIELD[kind]} could not be read as a repository"
        if self.origin() is None:
            return "the origin of this repository could not be read"
        return "member" if named == self.origin() else "other"

    def subdir(self, path):
        """(directory, the path as written) of a `git-subdir` of this repository, which its `path` names from the
        repository root; (None, None) when that is no directory in the repository as it is checked out (#998), or
        git tracks nothing in it: then it is left from a plugin that was renamed, or it is build output."""
        if not isinstance(path, str) or not path or os.path.isabs(path) or _CONTROL.search(path):
            return None, None
        directory = os.path.realpath(os.path.join(self.root, path))
        if not os.path.isdir(directory) or not self.inside_root(directory):
            return None, None
        if not git_lines(self.root, ["ls-files", "-z", "--", ":(literal)" + os.path.relpath(directory, self.root)], separator="\0"):
            return None, None
        return directory, os.path.normpath(path)

    @staticmethod
    def plugin_root(data, market):
        """metadata.pluginRoot of one marketplace.json: None when it sets none, the path as written when it is a
        relative path that stays inside the marketplace, False when it is set and is anything else."""
        if not isinstance(data, dict) or "metadata" not in data:
            return None
        metadata = data["metadata"]
        if not isinstance(metadata, dict):
            return False
        if "pluginRoot" not in metadata:
            return None
        value = metadata["pluginRoot"]
        if not isinstance(value, str) or not value or os.path.isabs(value) or _CONTROL.search(value):
            return False
        top = os.path.realpath(market)
        real = os.path.realpath(os.path.join(market, value))
        return value if real == top or real.startswith(top.rstrip("/") + "/") else False

    @staticmethod
    def path_entry(market, plugin_root, source):
        """(directory, the path as written from the marketplace root) of a string source, or the reason it is not
        judged. Two rules, as Claude Code reads them (plugins/marketplace-reference, "Bare names under pluginRoot"):
        a bare name (no `/`, not `.` or `..`) is read under metadata.pluginRoot when the marketplace sets one; every
        other string, and a bare name that is no directory there, is a path from the marketplace root."""
        if not source:
            return "its path is empty"
        bare = "/" not in source and source not in (".", "..")
        if bare and plugin_root is False:
            return "metadata.pluginRoot is not a directory path inside the marketplace"
        tried = ([os.path.join(plugin_root, source)] if bare and plugin_root else []) + [source]
        for written in tried:
            directory = os.path.realpath(os.path.join(market, written))
            if os.path.isdir(directory):
                return directory, os.path.normpath(written)
        return "its path names no directory in the marketplace"

    def manifest(self, path):
        """The candidates of one marketplace.json:
        [(specificity, position, name, plugin directory or None when it is not known, the same as written)]."""
        try:
            with open(path, encoding="utf-8") as handle:
                data = json.load(handle)
        except ValueError:
            self.unjudged.append(("marketplace.json", "not valid JSON"))
            return []
        except OSError:
            self.unjudged.append(("marketplace.json", "could not be read"))
            return []
        if isinstance(data, dict) and "plugins" not in data:
            return []
        # `"plugins": null` is a value that is not a list, as any other: not judged, never "lists nothing".
        plugins = data.get("plugins") if isinstance(data, dict) else None
        if not isinstance(plugins, list):
            self.unjudged.append(("marketplace.json", "plugins is not a list"))
            return []
        market = os.path.dirname(os.path.dirname(path))
        plugin_root = self.plugin_root(data, market)
        found = []
        self.unresolved = 0
        for position, entry in enumerate(plugins, 1):
            if not isinstance(entry, dict):
                self.unjudged.append((f"entry {position}", "the entry is not an object"))
                continue
            name = entry.get("name")
            label = name if isinstance(name, str) and name and not _CONTROL.search(name) else f"entry {position}"
            source = entry.get("source")
            directory = written = None
            if isinstance(source, str):
                at = self.path_entry(market, plugin_root, source)
                if isinstance(at, str):     # the reason it names no directory: not judged (#815)
                    self.unjudged.append((label, at))
                    continue
                directory, written = at
                if not self.inside_root(directory):
                    self.unresolved += 1
                    continue
            elif isinstance(source, dict):
                answer = self.object_entry(source)
                if answer == "other":
                    continue
                if answer != "member":
                    self.unjudged.append((label, answer))
                    continue
                if source["source"] == "git-subdir":
                    directory, written = self.subdir(source.get("path"))
            else:
                self.unjudged.append((label, "source is neither a path nor an object"))
                continue
            if label != name:
                reason = "its name has a control character" if isinstance(name, str) and name else "it has no name"
                self.unjudged.append((label, reason))
                continue
            inside = directory is not None and (self.cwd == directory or self.cwd.startswith(directory.rstrip("/") + "/"))
            found.append((len(directory) if inside else 0, position, name, directory, written))
        return sorted(found, key=lambda row: (-row[0], row[1]))

    def walk(self):
        """The candidates of the first marketplace.json, going up, that lists this repository."""
        stops = {"/"}
        home = os.environ.get("HOME")
        if home:
            stops.update((home, os.path.realpath(home)))
        current = self.root
        while True:
            path = os.path.join(current, MANIFEST)
            if os.path.isfile(path):
                found = self.manifest(path)
                if found:
                    self.market = current
                    return found
            if current in stops or os.path.dirname(current) == current:
                return []
            current = os.path.dirname(current)


def scan(args):
    if not os.path.isdir(args.repo_root):
        raise SystemExit(usage("--repo-root is not a directory"))
    state = Scan(args.repo_root, args.cwd or os.getcwd())
    found = state.walk()
    rows, notes, detected = [], [], None
    narrowed = state.touched(args.issue, found, args.github_repo) if found else None
    if state.refused:
        notes.append(f"**Commits read**: {state.refused}")
    if narrowed and not narrowed["kept"]:
        verdict, found = "untouched", []
        detected = "no plugin touched (skipped)"
        notes.append(f"**Commits read**: {narrowed['read']} changed no plugin source directory and not {OWN}"
                     + narrowed["tail"])
    elif found:
        verdict = "member"
        if narrowed and len(narrowed["kept"]) < len(found):
            notes.append(f"**Plugins touched by {narrowed['subject']}**: "
                         + ", ".join(row[2] for row in narrowed["kept"]) + f" (of {len(found)} in this marketplace)"
                         + narrowed["tail"])
            found = narrowed["kept"]
    elif state.unjudged:
        verdict = "undetermined"
        count = len(state.unjudged)
        detected = (f"not determined: {count} marketplace {'entry' if count == 1 else 'entries'} could not be judged "
                    f"(skipped)")
    else:
        verdict = "none"
        detected = "not a distribution repo (skipped)"
    if state.unjudged:
        notes.append("**Marketplace entries not judged**: "
                     + "; ".join(f"{name} ({reason})" for name, reason in state.unjudged))
    rows.append(("verdict", verdict))
    rows += [("candidate", row[2]) for row in found]
    rows += [("unjudged", name, reason) for name, reason in state.unjudged]
    if detected:
        rows.append(("detected", detected))
    rows += [("note", note) for note in notes]
    sys.stdout.write("".join("\t".join(row) + "\n" for row in rows))
    return 0


def usage(message):
    print(f"marketplace-members.py: {message}", file=sys.stderr)
    return 2


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise SystemExit(usage(message))


def main(argv):
    parser = _Parser(prog="marketplace-members.py", add_help=False)
    sub = parser.add_subparsers(dest="command")
    one = sub.add_parser("scan", add_help=False)
    one.add_argument("--repo-root", required=True)
    one.add_argument("--cwd")
    one.add_argument("--issue")
    one.add_argument("--github-repo")
    args = parser.parse_args(argv)
    if args.command != "scan":
        raise SystemExit(usage("expected: scan --repo-root DIR [--cwd DIR] [--issue N [--github-repo R]]"))
    return scan(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
