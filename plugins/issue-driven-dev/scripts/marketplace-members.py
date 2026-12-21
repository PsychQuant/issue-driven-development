#!/usr/bin/env python3
"""marketplace-members.py — is this repository a plugin of some marketplace, and under which name (#549, #574).

The marketplace half of idd-close Step 6.5 (references/distribution-detection.md). It was a jq filter written
out in four places that kept only entries whose `source` is a string: an entry with an object source was dropped
before it was looked at, and the closing comment then said `not a distribution repo` about a repository the check
had not judged. This is the one implementation; the skill, the reference and scripts/lib call it.

Usage:
    marketplace-members.py scan --repo-root DIR [--cwd DIR] [--issue N]

Walks from DIR up to HOME (or `/`) and reads each `.claude-plugin/marketplace.json` on the way. It stops at the
first one that lists this repository; one that does not list it does not end the walk.

An entry is judged by its `source`. Only these forms are judged, and no other form is judged by its likeness to
one of them:
    a string                             a path from the marketplace root. A member when it is a directory that is
                                         the repository root or lies inside it.
    {"source": "github", "repo": R}      R is OWNER/REPO, on github.com.
    {"source": "url", "url": U}          U is a git URL (https, http, ssh, or git@host:owner/repo).
    {"source": "git-subdir", "url": U}   U is a git URL or the OWNER/REPO shorthand, on github.com.
An object entry is a member when its repository is the one `git remote get-url origin` names in DIR (same host,
same OWNER/REPO, letter case and a trailing `.git` aside). When it names another repository the entry is judged
and is not a member. Every other entry is NOT JUDGED, which is not the same as "not a member": the source types
`npm`, `archive` and `command` (they name no repository), a type outside this list, a `repo` or `url` that cannot
be read as a repository, an origin that cannot be read, a `source` that is neither a string nor an object, and a
marketplace.json that is not valid JSON or whose `plugins` is not a list.

A marketplace host (#574). With --issue N, in a repository that holds its own marketplace.json, the candidates are
narrowed to the plugins the issue's commits touched, and to none when they touched no plugin. This turns a sync
offer into a silent skip, so it happens only on positive evidence. ALL of these hold, or nothing is narrowed and
the answer is the one without --issue (the list is closed):
    1. N is a number;
    2. the marketplace.json that lists the candidates is DIR's own (DIR/.claude-plugin/marketplace.json), and every
       candidate is a path entry;
    3. DIR is the top of a git working tree;
    4. `git log -E --grep` with the bounded pattern of scripts/issue-ref.py (the lookup of idd-close Step 1.6,
       #348: `#31` does not find `#310`) runs and finds at least one commit;
    5. those commits changed at least one file;
    6. when no candidate was touched: every entry of that marketplace.json is accounted for — none was left
       not judged, and every path entry is a directory in the repository. Otherwise the commits may be about
       the entry that is not accounted for, and the candidates stay as they were.
A plugin is touched when a changed file is inside its source directory. Every changed path of every commit is
read: a moved file counts at its old and its new path (--no-renames), and a merge commit counts with what it
changed against its first parent (--diff-merges=first-parent; a git too old for it fails, which is condition 4).
When `.claude-plugin/marketplace.json` itself was changed, every candidate is kept: the file does not say which
plugin the change is about.

stdout — tab-separated rows, exit 0:
    verdict    member | none | undetermined | untouched     exactly one row, first
                 member        at least one candidate
                 none          no marketplace.json on the way up, or every entry was judged and none is this one
                 undetermined  no candidate, and at least one entry was not judged
                 untouched     a host whose commits citing #N touched no plugin (no candidate)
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

    def touched(self, issue, found):
        """(commits, the candidates the commits citing #issue touched), or None when nothing is narrowed: the
        six conditions of the docstring."""
        if not re.fullmatch(r"[1-9][0-9]{0,8}", issue or ""):   # an issue number, as scripts/issue-ref.py takes it
            return None
        if self.market != self.root or any(row[3] is None for row in found):
            return None
        top = git_lines(self.root, ["rev-parse", "--show-toplevel"])
        if not top or os.path.realpath(top[0]) != self.root:
            return None
        grep = "--grep=" + issuerefs.git_ere(int(issue))   # bounded (#348): #31 does not find #310
        commits = git_lines(self.root, ["log", "-E", grep, "--format=%h"])
        files = git_lines(self.root, ["log", "-E", grep, "--name-only", "--format=", "-z", "--no-renames",
                                      "--diff-merges=first-parent"], separator="\0")
        if not commits or not files:
            return None
        if OWN in files:
            return commits, found
        kept = []
        for row in found:
            inside = {os.path.relpath(row[3], self.root), row[4]}
            if "." in inside or any(name == d or name.startswith(d + "/") for name in files for d in inside):
                kept.append(row)
        if not kept and (self.unjudged or self.unresolved):
            return None
        return commits, kept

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

    def manifest(self, path):
        """The candidates of one marketplace.json:
        [(specificity, position, name, plugin directory or None, the same as written in the entry)]."""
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
                directory = os.path.realpath(os.path.join(market, source))
                written = os.path.normpath(source)
                if not source or not os.path.isdir(directory) or not self.inside_root(directory):
                    self.unresolved += 1
                    continue
            elif isinstance(source, dict):
                answer = self.object_entry(source)
                if answer == "other":
                    continue
                if answer != "member":
                    self.unjudged.append((label, answer))
                    continue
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
    narrowed = state.touched(args.issue, found) if found else None
    if narrowed and not narrowed[1]:
        commits = narrowed[0]
        shown = ", ".join(commits[:5]) + (f" and {len(commits) - 5} more" if len(commits) > 5 else "")
        verdict, found = "untouched", []
        detected = "no plugin touched (skipped)"
        notes.append(f"**Commits read**: the {len(commits)} commit{'' if len(commits) == 1 else 's'} citing "
                     f"#{args.issue} ({shown}) changed no plugin source directory and not {OWN}")
    elif found:
        verdict = "member"
        if narrowed and len(narrowed[1]) < len(found):
            notes.append(f"**Plugins touched by the commits citing #{args.issue}**: "
                         + ", ".join(row[2] for row in narrowed[1]) + f" (of {len(found)} in this marketplace)")
            found = narrowed[1]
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
    args = parser.parse_args(argv)
    if args.command != "scan":
        raise SystemExit(usage("expected: scan --repo-root DIR [--cwd DIR] [--issue N]"))
    return scan(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
