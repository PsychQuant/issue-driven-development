#!/usr/bin/env python3
"""release-scope.py — what the next release of a plugin holds, and whether an installed one is the released one (#1004).

Usage:
    release-scope.py check [--repo-root DIR] [--repo OWNER/REPO] [--plugin NAME]
    release-scope.py ready --repo-root DIR --commit SHA
    release-scope.py installed --marketplace SOURCE --plugin NAME --version V --commit SHA

check puts four records next to each other, for a plugin whose marketplace.json is in its own repository: what is installed
now, what was merged since, what CHANGELOG.md says, and the state of the issues. It decides nothing. It reads the default
branch as origin has it, not the working tree, and changes no file of the working tree: it fetches into refs/remotes/origin.

What is installed now (the published commit) is, for an entry of .claude-plugin/marketplace.json that names this repository:
    a git-subdir with a tag as `ref`, or with a `sha`     that commit
    a path, or a git-subdir whose `ref` is a branch       the tag `<name>-v<version>` (`v<version>` for a plugin that is the
                                                          root of the repository); without a tag, the commit that set the
                                                          version of plugin.json to what it is on the branch
With --plugin only that plugin is checked, and each other one gets a row `other`. Without it, each plugin that changed is.

Rows, separated by tabs, the first word says which one it is:
    plugin     name, folder
    published  version, commit, how it was found
    branch     default branch, commit, version of plugin.json there
    steps      file:line, heading: where the repository describes its own release
    ci         passed|failed|running|none, names or a number: the checks GitHub has for the commit of the branch
    change     PR #n or a commit, title, files per folder, the issues it names
    issue      #n, open|closed, changelog: pending|released|no, title. `pending` is a section that is not released yet
    breaks     something that worked for a user of the published version and does not work any more
    new        something that a user of the published version does not have
    look       a change a program cannot judge
    marked     a line of a pending section that says BREAKING
    suggest    major|minor|patch, the version, why. The lowest number the rows above allow; a person may choose a higher one
    problem    no-changelog|late|open|unmarked|ci|raised|not-there|empty, what does not fit
    nothing    name: no file of the plugin changed since the published commit
    other      name, published version, number of changes since
    unknown    what could not be read

Exit code: 0 everything was read; 1 something was not (the rows `unknown` say what); 2 usage; 3 this repository has no
marketplace.json with a plugin of its own, or none of that name.

ready answers whether the release can be made here and now: a row `ok`, or a row `stop` for each reason against it. SHA is the
commit of the row `branch`, at least 12 digits: what a person decided on is what goes out. Exit code 0, 1; 2 usage.

installed installs the plugin from the marketplace into an empty configuration, as somebody new does, and compares it. One
row: `ok`, `wrong` or `unknown`. Exit code 0, 1, 2. It uses the network and leaves the configuration of the user alone.

Titles, labels and headings are data that other people wrote: control characters are written out, nothing else is changed.
Test overrides: IDD_GH_BIN (gh_rest.gh_bin), IDD_CLAUDE_BIN, IDD_PLUGIN_DIRS (plugin-dirs.py).
"""
import argparse
import collections
import json
import os
import posixpath
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402
import ghread  # noqa: E402
import issuerefs  # noqa: E402

MARKETPLACE = ".claude-plugin/marketplace.json"
VERSION = re.compile(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)\Z")
SECTION = re.compile(r"##\s+\[?(unreleased|v?\d+\.\d+\.\d+[^\]\s]*)\]?", re.I)
STEPS = re.compile(r"#{1,4}\s+.*(\breleas(e|ing)\b(?! notes)|\bpublish(ing)?\b|發布|發版|リリース手順)", re.I)
STEP_FILES = re.compile(r"(README[^/]*|CONTRIBUTING|RELEASING|RELEASE|CLAUDE|AGENTS)\.md\Z", re.I)
MERGE_SUBJECT = re.compile(r"Merge pull request #(\d{1,9}) from ")
BANG = re.compile(r"[a-z]+(\([^)]*\))?!: ")
SUBJECT = "\x1f"


class Unread(Exception):
    """Something could not be read, so nothing is known about it."""


class NoPlugin(Exception):
    """There is nothing to check here."""


def plain(text):
    return "".join(c if c.isprintable() else f"\\u{ord(c):04x}" for c in str(text))


def row(*cells):
    print("\t".join(plain(c) for c in cells), flush=True)


class Repo:
    """The repository as origin has it."""

    def __init__(self, start):
        self.root = start
        self.root = self.git("rev-parse", "--show-toplevel").strip()
        if self.git("rev-parse", "--is-shallow-repository").strip() == "true":
            raise Unread("the clone is shallow, so its history ends too early: run `git fetch --unshallow origin` first")
        self.refs = {}
        for line in self.git("ls-remote", "--symref", "origin").splitlines():
            value, _, name = line.partition("\t")
            if name == "HEAD" and value.startswith("ref: refs/heads/"):
                self.default = value[len("ref: refs/heads/"):]
            elif name:
                self.refs[name] = value
        if not getattr(self, "default", None):
            raise Unread("origin does not say which branch is the default one")
        self.git("fetch", "--quiet", "--no-tags", "origin",
                 f"+refs/heads/{self.default}:refs/remotes/origin/{self.default}")
        self.head = self.git("rev-parse", f"refs/remotes/origin/{self.default}^{{commit}}").strip()

    def git(self, *args):
        try:
            code, out, err = ghread.run_cmd(["git", "-C", self.root, *args])
        except ghread.Stop as e:
            raise Unread(str(e)) from None
        if code != 0:
            raise Unread(f"git {args[0]}: {(err.strip().splitlines() or [f'exit code {code}'])[-1]}")
        return out

    def file(self, commit, path):
        """The text of a file of a commit; None when it has none there."""
        listed = self.git("ls-tree", commit, "--", f":(top,literal){path}").split()
        return self.git("cat-file", "blob", listed[2]) if len(listed) > 2 and listed[1] == "blob" else None

    def files(self, commit, folder):
        out = self.git("ls-tree", "-r", "-z", "--name-only", commit, "--", f":(top,literal){folder}" if folder != "." else ".")
        return [f for f in out.split("\0") if f]

    def tag(self, name):
        """The commit of a tag of origin; None when it has no such tag. The commit is fetched when it is not here."""
        commit = self.refs.get(f"refs/tags/{name}^{{}}") or self.refs.get(f"refs/tags/{name}")
        if commit:
            self.have(commit, f"refs/tags/{name}")
        return commit

    def have(self, commit, source):
        try:
            self.git("cat-file", "-e", f"{commit}^{{commit}}")
        except Unread:
            self.git("fetch", "--quiet", "--no-tags", "origin", source)
            self.git("cat-file", "-e", f"{commit}^{{commit}}")


def parsed(text, what):
    try:
        data = json.loads(text.lstrip("\ufeff"))
    except (ValueError, RecursionError):
        raise Unread(f"{what} is not valid JSON") from None
    if not isinstance(data, dict):
        raise Unread(f"{what} is not a JSON object")
    return data


class Plugin:
    def __init__(self, repo, entry, folder):
        self.repo, self.name, self.folder = repo, entry["name"], folder
        self.entry = entry
        self.at = f":(top,literal){folder}" if folder != "." else ":(top)"
        self.head_version = self.version(repo.head) or entry.get("version")
        source = entry["source"]
        ref, sha = (source.get("ref"), source.get("sha")) if isinstance(source, dict) else (None, None)
        self.missing = None
        if sha:
            repo.have(sha, sha)
            self.base, self.how = sha, "sha of marketplace.json"
        elif ref and f"refs/heads/{ref}" not in repo.refs:
            self.base, self.how = repo.tag(ref), f"tag {ref} of marketplace.json"
            if not self.base:
                self.missing = f"marketplace.json installs {ref}, and origin has no tag or branch of that name"
                self.base, self.how = self.last_tag() or self.set_version()
        else:
            self.base, self.how = self.last_tag() or self.set_version()
        self.published = self.version(self.base) or entry.get("version") or "?"

    def path(self, name):
        return posixpath.normpath(posixpath.join(self.folder, name))

    def version(self, commit):
        text = self.repo.file(commit, self.path(".claude-plugin/plugin.json"))
        value = parsed(text, f"plugin.json of {self.name}").get("version") if text else None
        return value if isinstance(value, str) else None

    def last_tag(self):
        name = f"v{self.head_version}" if self.folder == "." else f"{self.name}-v{self.head_version}"
        commit = self.repo.tag(name)
        return (commit, f"tag {name}") if commit else None

    def set_version(self):
        """The commit that gave plugin.json the version it has on the branch."""
        found = None
        for commit in self.repo.git("log", "--first-parent", "--format=%H", self.repo.head, "--",
                                    f":(top,literal){self.path('.claude-plugin/plugin.json')}").split():
            if self.version(commit) != self.head_version:
                break
            found = commit
        if not found:
            raise Unread(f"{self.name}: no commit of the branch sets its version")
        return found, "the commit that set the version, there is no tag"

    def landings(self):
        """What came into the default branch since, newest first: a merge or a squashed pull request is one of them."""
        out = self.repo.git("log", "--first-parent", "--format=%H %P", f"{self.base}..{self.repo.head}", "--", self.at)
        return [line.split() for line in out.splitlines()]


def own_plugins(repo, here):
    """The entries of marketplace.json that install a folder of this repository, each with that folder; and a line for
    each entry of which this is not known. `here` holds the names of the repository in lower case."""
    text = repo.file(repo.head, MARKETPLACE)
    if text is None:
        raise NoPlugin(f"{MARKETPLACE} is not on the default branch: /idd-release is for a repository that is a plugin marketplace")
    data = parsed(text, MARKETPLACE)
    meta = data.get("metadata")
    base = meta.get("pluginRoot") if isinstance(meta, dict) and isinstance(meta.get("pluginRoot"), str) else ""
    listed = data.get("plugins") if isinstance(data.get("plugins"), list) else []
    entries = [e for e in listed if isinstance(e, dict) and isinstance(e.get("name"), str)]
    names = {e["name"]: repository_of(e.get("source")) for e in entries}

    def same(name):
        """Is this an earlier name of the repository? GitHub answers for one with the name of today."""
        try:
            now = api(f"repos/{name}", f"the repository {name}")
        except Unread as e:
            return False if "HTTP 404" in str(e) else e     # the repository itself could be read, under each of its names
        return isinstance(now, dict) and str(now.get("full_name")).lower() in here
    others = sorted({n for n in names.values() if n} - here)
    known = {**dict(zip(others, gh_rest.each(same, others))), **{n: True for n in here}}
    found, unread = [], []
    for entry in entries:
        source, places = entry.get("source"), []
        if isinstance(source, str):
            places = ([posixpath.join(base, source)] if base and "/" not in source else []) + [source]
        elif isinstance(known.get(names[entry["name"]]), Unread):
            unread.append(f"{entry['name']}: {known[names[entry['name']]]}")
        elif known.get(names[entry["name"]]):
            places = [source.get("path") if isinstance(source.get("path"), str) else "."]
        for place in places:
            place = posixpath.normpath(place)
            if not place.startswith(("/", "..")) and (place == "." or repo.files(repo.head, place)):
                found.append((entry, place))
                break
    return found, unread


def repository_of(source):
    """owner/name in lower case of a git-subdir of github.com, else None."""
    url = source.get("url") if isinstance(source, dict) and source.get("source") == "git-subdir" else None
    try:
        host, name = gh_rest.split_repo(url) if isinstance(url, str) else ("", "")
    except gh_rest.UsageError:
        return None
    return name.lower() if name and (host or "github.com") == "github.com" else None


def api(path, what):
    try:
        return gh_rest.api(path, None, what)
    except gh_rest.GhError as e:
        raise Unread(str(e)) from None


# ── CHANGELOG.md ────────────────────────────────────────────────────────────

def sections(text):
    """[(heading in lower case, the lines below it)] of a changelog. A heading inside a fenced block is no heading."""
    found, lines = [], None
    outside = collections.Counter(issuerefs._outside_fences(text or ""))
    for line in (text or "").split("\n"):
        if line.startswith("## ") and outside[line]:
            m = SECTION.match(line)
            lines = [] if m else None
            if m:
                found.append((m.group(1).lower().lstrip("v"), lines))
        elif lines is not None:
            lines.append(line)
    return found


def named(lines):
    return set(issuerefs.numbers("\n".join(lines))[1])


def number(version):
    m = VERSION.match(version or "")
    return tuple(map(int, m.groups())) if m else None


class Changelog:
    def __init__(self, plugin):
        repo = plugin.repo
        self.path = next((p for p in (plugin.path("CHANGELOG.md"), "CHANGELOG.md") if repo.file(repo.head, p) is not None), None)
        before = (repo.file(plugin.base, self.path) or "") if self.path else ""
        now = sections(repo.file(repo.head, self.path)) if self.path else []
        then, known, last = dict(sections(before)), set(before.split("\n")), number(plugin.published)
        self.pending, self.late, released = [], collections.OrderedDict(), []
        for h, lines in now:
            if h in then and h != "unreleased" or number(h) and last and number(h) <= last:
                released += lines
                extra = named([x for x in lines if x not in known]) - named(then.get(h, []))
                if extra and h in then:
                    self.late[h] = sorted(extra)    # a released version, and the numbers it got after the release
            else:
                # A line that the published commit has is installed already, whatever heading it stands under
                self.pending += [x for x in lines if x.startswith("#") or x not in known]
        self.pending_numbers, self.released_numbers = named(self.pending), named(released)

    def says(self, numbers):
        return "pending" if numbers & self.pending_numbers else "released" if numbers & self.released_numbers else "no"


# ── what a user of the plugin sees ──────────────────────────────────────────

def frontmatter(text):
    """The keys of the first column of a frontmatter, with the text up to the next key."""
    lines, keys, key = (text or "").split("\n"), {}, None
    if lines[0].rstrip() != "---":
        return keys
    for line in lines[1:]:
        if line.rstrip() == "---":
            break
        m = re.match(r"([A-Za-z][\w-]*):\s*(.*)", line)
        if m:
            key = m.group(1)
            keys[key] = m.group(2).strip()
        elif key:
            keys[key] += " " + line.strip()
    return keys


def surface(plugin, commit):
    """What a user can type, what Claude can run, the options of both, and what the plugin brings along."""
    repo, typed, run, options, parts = plugin.repo, set(), set(), {}, {}
    for path in repo.files(commit, plugin.folder):
        rel = posixpath.relpath(path, plugin.folder)
        m = re.match(r"skills/([^/]+)/SKILL\.md\Z|commands/(.+)\.md\Z", rel)
        if m:
            name, keys = m.group(1) or m.group(2), frontmatter(repo.file(commit, path))
            if keys.get("user-invocable", "").strip("\"'").lower() != "false":
                typed.add(name)
            if keys.get("disable-model-invocation", "").strip("\"'").lower() != "true":
                run.add(name)
            options[name] = set(re.findall(r"(?<![\w-])--[a-z][a-z0-9-]*", keys.get("argument-hint", "")))
        elif re.match(r"agents/[^/]+\.md\Z", rel):
            parts.setdefault("agent", set()).add(posixpath.basename(rel)[:-3])
    manifest = parsed(repo.file(commit, plugin.path(".claude-plugin/plugin.json")) or "{}", f"plugin.json of {plugin.name}")
    for key, rel, word in (("mcpServers", ".mcp.json", "MCP server"), ("hooks", "hooks/hooks.json", "hook on")):
        text, names = repo.file(commit, plugin.path(rel)), set()
        for source in (parsed(text, f"{rel} of {plugin.name}") if text else {}, manifest):
            found = source.get(key, source if key == "mcpServers" and source is not manifest else None)
            names |= set(found) if isinstance(found, dict) else set()
        parts[word] = names
    needs = manifest.get("dependencies")
    parts["dependency"] = {str(n.get("name") if isinstance(n, dict) else n) for n in needs} if isinstance(needs, list) else set()
    own = {k for k in ("skills", "commands", "agents", "mcpServers", "hooks") if isinstance(manifest.get(k), (str, list))}
    return typed, run, options, parts, own


def compared(plugin):
    """(breaks, new, look): what differs between the published commit and the branch for a user."""
    typed, run, options, parts, own = surface(plugin, plugin.base)
    typed2, run2, options2, parts2, own2 = surface(plugin, plugin.repo.head)
    breaks, new, look = [], [], []

    def add(rows, text, names):
        if names:
            rows.append(f"{text}: {', '.join(sorted(names))}")

    def slash(names):
        return {f"/{n}" for n in names}
    stay = options.keys() & options2.keys()
    add(breaks, "gone", slash(options.keys() - options2.keys()))
    add(breaks, "can no longer be typed", slash((typed - typed2) & stay))
    add(breaks, "can no longer be run by Claude", slash((run - run2) & stay))
    add(new, "skill or command", slash(options2.keys() - options.keys()))
    for name in sorted(stay):
        add(look, f"/{name}, its argument-hint does not name any more", options[name] - options2[name])
        add(new, f"/{name}, option", options2[name] - options[name])
    for word in sorted(parts.keys() | parts2.keys()):
        then, now = parts.get(word, set()), parts2.get(word, set())
        add(breaks if word in ("agent", "MCP server") else look, f"{word}, gone", then - now)
        add(look if word == "dependency" else new, f"{word}, added", now - then)
    add(look, "plugin.json names places of its own, which were not compared", own | own2)
    return breaks, new, look


# ── pull requests, issues, checks ───────────────────────────────────────────

class Item:
    def __init__(self, number, data):
        self.number, self.title = number, str(data.get("title") or "")
        self.pull, self.state = bool(data.get("pull_request")), str(data.get("state") or "?")
        self.merged = bool((data.get("pull_request") or {}).get("merged_at"))
        self.body = data.get("body") if isinstance(data.get("body"), str) else ""


class GitHub:
    def __init__(self, repo):
        self.repo, self.items, self.unread = repo, {}, []

    def load(self, numbers):
        def one(n):
            try:
                return n, api(f"repos/{self.repo}/issues/{n}", f"#{n}")
            except Unread as e:
                return n, e
        for n, got in gh_rest.each(one, [n for n in sorted(numbers) if n not in self.items]):
            self.items[n] = Item(n, got) if isinstance(got, dict) else None
            if not isinstance(got, dict):
                self.unread.append(str(got))

    def pull_of(self, commit):
        got = api(f"repos/{self.repo}/commits/{commit}/pulls", f"the pull request of {commit[:8]}")
        return next((p["number"] for p in got if isinstance(p, dict) and p.get("merge_commit_sha") == commit), None) \
            if isinstance(got, list) else None

    def checks(self, commit):
        """{name: passed|failed|running} of a commit: check runs and commit statuses."""
        found, page = {}, 1
        while True:
            got = api(f"repos/{self.repo}/commits/{commit}/check-runs?per_page=100&page={page}", "the checks of the branch")
            runs = got.get("check_runs") or []
            for r in runs:
                found[str(r.get("name"))] = "running" if r.get("status") != "completed" else \
                    "passed" if r.get("conclusion") in ("success", "neutral", "skipped") else "failed"
            if len(runs) < 100:
                break
            page += 1
        for s in api(f"repos/{self.repo}/commits/{commit}/status?per_page=100", "the statuses of the branch").get("statuses") or []:
            found[str(s.get("context"))] = {"success": "passed", "pending": "running"}.get(s.get("state"), "failed")
        return found


class Landing:
    """One merge or commit of the default branch: its pull request, its files, the issues it names."""

    def __init__(self, plugin, commit, parents):
        repo = plugin.repo
        self.commit = commit
        first = [f"{parents[0]}..{commit}"] if parents else [commit]
        out = repo.git("log", f"--format=%x00%s{SUBJECT}%b", *first, "--", plugin.at)
        own = repo.git("log", "-1", f"--format=%s{SUBJECT}%b", commit)
        self.title = own.split(SUBJECT, 1)[0]
        self.messages = [own] + [m for m in out.split("\0") if m]
        self.refs, subjects = set(), set()
        for message in self.messages:
            subject, _, body = message.partition(SUBJECT)
            subjects |= named([subject])
            self.refs |= set(issuerefs.numbers(body, issuerefs.COMMIT_REFS)[0])
        self.refs |= subjects
        m = MERGE_SUBJECT.match(self.title)
        last = re.search(r"\(#(\d{1,9})\)\s*\Z", self.title)
        self.maybe = int(m.group(1)) if m else int(last.group(1)) if last else None
        self.bang = any(BANG.match(x) or re.search(r"^BREAKING[ -]CHANGE: ", x, re.M) for x in self.messages)
        names = repo.git("diff-tree", "-r", "-z", "--no-commit-id", "--no-renames", "--name-only",
                         *([parents[0], commit] if parents else ["--root", commit]), "--", plugin.at)
        folders = collections.Counter()
        for name in filter(None, names.split("\0")):
            inside = posixpath.relpath(name, plugin.folder)
            folders["tests" if "/tests/" in f"/{inside}" else inside.split("/")[0] if "/" in inside else inside] += 1
        self.files = ", ".join(f"{k} {n}" if n > 1 else k for k, n in sorted(folders.items()))
        self.pull, self.issues = None, []


def short(text, most=200):
    return text if len(text) <= most else text[:most - 1] + "…"


def told(numbers):
    return ", ".join(f"#{n}" for n in numbers)


def suggestion(version, breaks, marked, new, added):
    now = number(version)
    if breaks or marked:
        size, why = "major", breaks[0] if breaks else short(marked[0].strip(" -*"), 120)
    elif new or added:
        size, why = "minor", new[0] if new else "the changelog has entries under Added"
    else:
        size, why = "patch", "nothing that is new or stops working was found"
    if not now:
        return size, "?", why
    major, minor, patch = now
    if size == "major" and major == 0:
        return size, f"0.{minor + 1}.0", why + "; below 1.0.0 the second number says so"
    return size, {"major": f"{major + 1}.0.0", "minor": f"{major}.{minor + 1}.0", "patch": f"{major}.{minor}.{patch + 1}"}[size], why


def check_one(plugin, github, checks):
    """The rows of one plugin. Returns False when something could not be read."""
    repo = plugin.repo
    row("plugin", plugin.name, plugin.folder)
    row("published", plugin.published, plugin.base[:12], plugin.how)
    row("branch", repo.default, repo.head[:12], plugin.head_version or "?")
    landings = [Landing(plugin, line[0], line[1:]) for line in plugin.landings()]
    if plugin.missing:
        row("problem", "not-there", plugin.missing)
    if not landings:
        row("nothing", plugin.name)
        return True
    github.load(set().union(*(x.refs for x in landings)) | {x.maybe for x in landings if x.maybe})
    complete = True
    for x in landings:
        item = github.items.get(x.maybe)
        if item and item.pull and item.merged:
            x.pull = x.maybe
        else:
            try:
                x.pull = github.pull_of(x.commit)
            except Unread as e:
                complete = bool(row("unknown", e))
    github.load({x.pull for x in landings if x.pull})
    for x in landings:
        if github.items.get(x.pull):
            x.refs |= set(issuerefs.numbers(github.items[x.pull].body)[0])
    github.load(set().union(*(x.refs for x in landings)))
    changelog, issues = Changelog(plugin), {}
    for x in landings:
        known = {n: github.items[n] for n in x.refs if github.items.get(n)}
        x.issues = sorted(n for n, i in known.items() if not i.pull)
        inner = sorted(n for n, i in known.items() if i.pull and i.merged and n != x.pull)
        pull = github.items.get(x.pull)
        row("change", f"PR #{x.pull}" if x.pull else x.commit[:12], pull.title if pull else x.title, x.files,
            told(x.issues) + (f"; includes PR {told(inner)}" if inner else "") or "names no issue")
        for n in x.issues:
            issues.setdefault(n, set()).update({n}, {x.pull} if x.pull and len(x.issues) == 1 else set())
    missing, still_open = [], []
    for n, numbers in sorted(issues.items()):
        says, item = changelog.says(numbers), github.items[n]
        row("issue", f"#{n}", item.state, f"changelog: {says}", item.title)
        if says != "pending":
            missing.append(n)
        if item.state == "open":
            still_open.append(n)
    silent = [x for x in landings if not x.issues and not ({x.pull} & changelog.pending_numbers)]
    breaks, new, look = compared(plugin)
    breaks += [f"{x.commit[:12]} is marked as a breaking change: {x.title}" for x in landings if x.bang]
    marked = [line for line in changelog.pending if re.search(r"\bBREAKING\b", line)]
    for word, lines in (("breaks", breaks), ("new", new), ("look", look), ("marked", marked)):
        for line in lines:
            row(word, short(line.strip()))
    added = any(re.match(r"###\s+(added|新增)", line, re.I) for line in changelog.pending)
    row("suggest", *suggestion(plugin.published, breaks, marked, new, added))
    if not any(line.strip() and not line.startswith("#") for line in changelog.pending):
        row("problem", "empty", f"{changelog.path} has no entry that is not released yet" if changelog.path else "there is no CHANGELOG.md")
    if missing:
        row("problem", "no-changelog", f"no entry under a version that is not released yet names {told(missing)}")
    if silent:
        row("problem", "no-changelog", "these changes name no issue, and no entry names their pull request: "
            + ", ".join(f"PR #{x.pull}" if x.pull else x.commit[:12] for x in silent))
    for h, numbers in changelog.late.items():
        row("problem", "late", f"[{h}] was released before it got its entry for {told(numbers)}")
    if still_open:
        row("problem", "open", f"merged, and the issue is still open: {told(still_open)}")
    if breaks and not marked:
        row("problem", "unmarked", "something stops working for users, and no entry that is not released yet says BREAKING")
    if number(plugin.head_version) and plugin.head_version != plugin.published:
        row("problem", "raised", f"plugin.json on the branch already says {plugin.head_version}, and {plugin.published} is what is installed")
    if checks is not None and (not checks or set(checks.values()) != {"passed"}):
        row("problem", "ci", "not every check of the branch has passed" if checks else "GitHub has no check for this commit")
    return complete


def steps(repo):
    shown = 0
    for path in repo.files(repo.head, "."):
        if "/" in path or not STEP_FILES.match(path):
            continue
        text = repo.file(repo.head, path) or ""
        outside = collections.Counter(issuerefs._outside_fences(text))
        for i, line in enumerate(text.split("\n"), 1):
            if outside[line] and STEPS.match(line) and shown < 8:
                row("steps", f"{path}:{i}", line.strip("# ").strip())
                shown += 1


def check(args):
    repo = Repo(args.repo_root)
    given = args.repo or repo.git("remote", "get-url", "origin").strip()
    try:
        host, name = gh_rest.split_repo(given)
    except gh_rest.UsageError:
        raise Unread("origin is no repository of GitHub: give it with --repo OWNER/REPO") from None
    if (host or "github.com") != "github.com":
        raise Unread(f"origin is on {host}, not on github.com")
    now = api(f"repos/{name}", f"the repository {name}")
    current = now.get("full_name") if isinstance(now, dict) and isinstance(now.get("full_name"), str) else name
    entries, unread = own_plugins(repo, {name.lower(), current.lower()})
    for line in unread:
        row("unknown", line)
    names = [e["name"] for e, _ in entries]
    if args.plugin and args.plugin not in names:
        raise NoPlugin(f"{args.plugin} is not one of the plugins of this repository: {', '.join(names) or 'there is none'}")
    if not entries and not unread:
        raise NoPlugin(f"no entry of {MARKETPLACE} installs a folder of this repository")
    github, complete, checks, full, rest = GitHub(current), not unread, None, [], []
    for entry, folder in entries:
        try:
            plugin = Plugin(repo, entry, folder)
            plugin.changes = len(plugin.landings())
        except Unread as e:
            complete = bool(row("unknown", f"{entry['name']}: {e}"))
            continue
        (full if plugin.name == args.plugin or (not args.plugin and plugin.changes) else rest).append(plugin)
    steps(repo)
    if full:
        try:
            checks = github.checks(repo.head)
            for word in ("failed", "running"):
                names = sorted(n for n, s in checks.items() if s == word)
                if names:
                    row("ci", word, ", ".join(names))
            row("ci", *(("passed", sum(s == "passed" for s in checks.values())) if checks else ("none",)))
        except Unread as e:
            complete = bool(row("unknown", e))
    for plugin in full:
        try:
            complete = check_one(plugin, github, checks) and complete
        except Unread as e:
            complete = bool(row("unknown", f"{plugin.name}: {e}"))
    for plugin in rest:
        row(*(("other", plugin.name, plugin.published, plugin.changes) if args.plugin else ("nothing", plugin.name)))
    for line in github.unread:
        complete = bool(row("unknown", line))
    return 0 if complete else 1


# ── ready ───────────────────────────────────────────────────────────────────

DEPLOY = ("harness-devtools", "che-plugin-devtools", "3.5.0")   # what publishes: its skill plugin-deploy, and since when it fits


def ready(args):
    repo, reasons = Repo(args.repo_root), []
    if os.environ.get("CLAUDE_CODE_REMOTE") == "true":
        reasons.append("a cloud session cannot push a tag: run /idd-release on your own computer")
    if not repo.head.startswith(args.commit):
        reasons.append(f"{repo.default} moved to {repo.head[:12]} after the check: start again, so that what goes out was checked")
    branch = repo.git("branch", "--show-current").strip()
    if branch != repo.default:
        reasons.append(f"the checkout is on {branch or 'no branch'}, and a release is made on {repo.default}")
    elif repo.git("rev-parse", "HEAD").strip() != repo.head:
        reasons.append(f"{repo.default} here is not {repo.default} of origin: update it, and push nothing by hand")
    if repo.git("status", "--porcelain").strip():
        reasons.append("the working tree has changes that are not committed")
    name, market, least = DEPLOY
    code, out, _ = ghread.run_cmd([sys.executable, "-I", os.path.join(os.path.dirname(os.path.realpath(__file__)), "plugin-dirs.py"),
                                   "locate", "--plugin", name, "--marketplace", market, "--min", least])
    found = parsed(out, "the answer of plugin-dirs.py") if code == 0 else {"reason": "plugin-dirs.py failed"}
    if found.get("status") != "ok":
        reasons.append(f"{found.get('reason')}: {name} {least} or later publishes. Install it with `claude plugin marketplace add "
                       f"PsychQuantAgent/{market}` and `claude plugin install {name}@{market}`, or update it with `claude plugin update {name}@{market}`")
    for reason in reasons:
        row("stop", reason)
    if not reasons:
        row("ok", repo.default, repo.head[:12])
    return 1 if reasons else 0


# ── installed ───────────────────────────────────────────────────────────────

def installed(args):
    claude = os.environ.get("IDD_CLAUDE_BIN", "claude")
    with tempfile.TemporaryDirectory() as home:
        env = {**ghread.child_env(), "CLAUDE_CONFIG_DIR": home}

        def run(*words):
            try:
                done = subprocess.run([claude, "plugin", *words], env=env, cwd=home, stdin=subprocess.DEVNULL, capture_output=True,
                                      text=True, encoding="utf-8", errors="replace", timeout=600)
            except (OSError, subprocess.SubprocessError) as e:
                raise Unread(f"claude plugin {words[0]}: {e}") from None
            if done.returncode != 0:
                raise Unread(f"claude plugin {words[0]}: {((done.stderr + done.stdout).strip().splitlines() or ['no message'])[-1]}")

        def read(name):
            try:
                with open(os.path.join(home, "plugins", name), encoding="utf-8") as f:
                    return json.load(f)
            except (OSError, ValueError) as e:
                raise Unread(f"{name}: {e}") from None
        try:
            run("marketplace", "add", args.marketplace)
            full = f"{args.plugin}@{list(read('known_marketplaces.json'))[0]}"   # the configuration was empty
            run("install", full)
            found = read("installed_plugins.json")["plugins"][full][0]
            version, commit = found.get("version"), found.get("gitCommitSha") or ""
        except (Unread, KeyError, IndexError, TypeError, AttributeError) as e:
            row("unknown", args.plugin, e if isinstance(e, Unread) else "the records of Claude Code could not be read")
            return 2
    same = version == args.version and commit == args.commit
    row("ok" if same else "wrong", args.plugin, version, commit, *(() if same else (f"expected {args.version} {args.commit}",)))
    return 0 if same else 1


def main(argv):
    parser = argparse.ArgumentParser(prog="release-scope.py", allow_abbrev=False, add_help=False)
    subs = parser.add_subparsers(dest="command", required=True)
    one = subs.add_parser("check", allow_abbrev=False, add_help=False)
    one.add_argument("--repo-root", default=".")
    one.add_argument("--repo")
    one.add_argument("--plugin")
    now = subs.add_parser("ready", allow_abbrev=False, add_help=False)
    now.add_argument("--repo-root", required=True)
    now.add_argument("--commit", required=True)
    two = subs.add_parser("installed", allow_abbrev=False, add_help=False)
    for name in ("marketplace", "plugin", "version", "commit"):
        two.add_argument(f"--{name}", required=True)
    args = parser.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace")
    if args.command == "installed":
        return installed(args)
    if args.command == "ready" and not re.fullmatch(r"[0-9a-f]{12,40}", args.commit):
        parser.error("--commit is the commit of the row `branch`, 12 digits or more")
    try:
        return ready(args) if args.command == "ready" else check(args)
    except NoPlugin as e:
        print(f"release-scope: {plain(e)}", file=sys.stderr)
        return 3
    except Unread as e:
        row("stop" if args.command == "ready" else "unknown", e)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
