#!/usr/bin/env python3
"""marketplace-members.py — is this repository a plugin of some marketplace, and under which name (#549).

The marketplace half of idd-close Step 6.5 (references/distribution-detection.md). It was a jq filter written
out in four places that kept only entries whose `source` is a string: an entry with an object source was dropped
before it was looked at, and the closing comment then said `not a distribution repo` about a repository the check
had not judged. This is the one implementation; the skill, the reference and scripts/lib call it.

Usage:
    marketplace-members.py scan --repo-root DIR [--cwd DIR]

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

stdout — tab-separated rows, exit 0:
    verdict    member | none | undetermined          exactly one row, first
                 member        at least one candidate
                 none          no marketplace.json on the way up, or every entry was judged and none is this one
                 undetermined  no candidate, and at least one entry was not judged
    candidate  NAME                                  the plugin names, most specific to --cwd first, then in
                                                     manifest order
    unjudged   NAME  REASON                          one row for each entry that was not judged
    detected   TEXT                                  the text of the `- **Detected**:` audit line for the case
                                                     that nothing is distributed (absent when the verdict is member)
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


class Scan:
    def __init__(self, root, cwd):
        self.root = os.path.realpath(root)
        self.cwd = os.path.realpath(cwd)
        self.unjudged = []      # (name, reason)
        self._origin = False    # False: not read yet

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
        """The candidates of one marketplace.json: [(specificity, position, name, plugin directory or None)]."""
        try:
            with open(path, encoding="utf-8") as handle:
                data = json.load(handle)
        except ValueError:
            self.unjudged.append(("marketplace.json", "not valid JSON"))
            return []
        except OSError:
            self.unjudged.append(("marketplace.json", "could not be read"))
            return []
        plugins = data.get("plugins") if isinstance(data, dict) else None
        if plugins is None and isinstance(data, dict):
            return []
        if not isinstance(plugins, list):
            self.unjudged.append(("marketplace.json", "plugins is not a list"))
            return []
        market = os.path.dirname(os.path.dirname(path))
        found = []
        for position, entry in enumerate(plugins, 1):
            if not isinstance(entry, dict):
                self.unjudged.append((f"entry {position}", "the entry is not an object"))
                continue
            name = entry.get("name")
            label = name if isinstance(name, str) and name and not _CONTROL.search(name) else f"entry {position}"
            source = entry.get("source")
            directory = None
            if isinstance(source, str):
                directory = os.path.realpath(os.path.join(market, source))
                if not source or not os.path.isdir(directory) or not self.inside_root(directory):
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
            found.append((len(directory) if inside else 0, position, name, directory))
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
    if found:
        verdict = "member"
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
    args = parser.parse_args(argv)
    if args.command != "scan":
        raise SystemExit(usage("expected: scan --repo-root DIR [--cwd DIR]"))
    return scan(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
