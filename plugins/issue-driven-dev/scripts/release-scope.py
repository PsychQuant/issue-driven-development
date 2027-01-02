#!/usr/bin/env python3
"""release-scope.py — what the next release of a plugin holds, and whether an installed one is the released one (#1004).

Usage:
    release-scope.py check [--repo-root DIR] [--repo OWNER/REPO] [--plugin NAME]
    release-scope.py ready --repo-root DIR --plugin NAME --commit SHA [--prepared]
    release-scope.py installed --repo-root DIR --marketplace SOURCE --plugin NAME --version V --commit SHA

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
    binary     file, version or ?: a sign that the plugin downloads an executable, whose release has a number of its own
    steps      file:line, heading: where the repository describes its own release, each heading of that kind
    ci         passed|failed|running|none, names or a number: the checks GitHub has for the commit of the branch
    change     PR #n or a commit, title, files per folder, the issues and merged pull requests it names
    issue      #n, open|closed, changelog: pending|released|no, title. `pending` is a section that is not released yet
    breaks     something that worked for a user of the published version and does not work any more
    new        something that a user of the published version does not have
    look       a change a program cannot judge
    marked     a line of a pending section that is marked BREAKING, such as `**BREAKING**`. Whether it is about each of the rows
               `breaks` is for the reader to see
    suggest    major|minor|patch, the version, why. The lowest number the rows above allow; a person may choose a higher one
    problem    no-changelog|late|open|unmarked|ci|raised|not-there|empty, what does not fit
    nothing    name: no file of the plugin changed since the published commit
    other      name, published version, number of changes since
    unknown    what could not be read

Exit code: 0 everything was read; 1 something was not (the rows `unknown` say what); 2 usage; 3 this repository has no
marketplace.json with a plugin of its own, or none of that name.

ready answers whether the release can be made here and now: a row `ok`, or a row `stop` for each reason against it. SHA is the
commit of the row `branch`, at least 12 digits: what a person decided on is what goes out. With --prepared the commits of the
release are there already: a commit of the branch that origin does not have is then no reason, and each has a row `local`: the
commit, its title, its files. So have the changes that are not committed, which plugin-deploy commits when they are in the
folder of the plugin. All of it goes out with the release, so somebody has to know each row. Exit code 0, 1; 2 usage.

installed installs the plugin from the marketplace into an empty configuration, as somebody new does, and compares it. One
row: `ok`, `wrong` or `unknown`, and before it a row `warning` for each warning of Claude Code, such as a dependency of another
marketplace, which an empty configuration does not know, and for each error that it has when it loads the plugin. For a source that is a path Claude Code records the tip of the default branch: a later commit
with the same files of the plugin is `ok` too. Exit code 0, 1, 2. It uses the network and leaves the configuration of the user
alone.

Titles, labels and headings are data that other people wrote: characters that do not show, such as a tab or a change of
direction, are written out; spaces and the joiners inside emoji stay. A row `marked` ends after 200 characters.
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
import unicodedata

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import gh_rest  # noqa: E402
import ghread  # noqa: E402
import issuerefs  # noqa: E402

MARKETPLACE = ".claude-plugin/marketplace.json"
MANIFEST = ".claude-plugin/plugin.json"
VERSION = re.compile(r"(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\.(0|[1-9]\d{0,8})\Z")
COMMIT = re.compile(r"[0-9a-f]{40}(?:[0-9a-f]{24})?\Z")
GIT = ("-c", "log.showSignature=false", "-c", "i18n.logOutputEncoding=UTF-8")    # settings of a user that change what git log prints
SECTION = re.compile(r"##\s+\[?(unreleased|v?\d+\.\d+\.\d+[^\]\s]*)\]?", re.I)
STEPS = re.compile(r"#{1,4}\s+.*(\breleas(e|ing)\b(?! notes)|\bpublish(ing)?\b|發布|發版|リリース手順)", re.I)
STEP_FILES = re.compile(r"(README[^/]*|CONTRIBUTING|RELEASING|RELEASE|CLAUDE|AGENTS)\.md\Z", re.I)
MERGE_SUBJECT = re.compile(r"Merge pull request #(\d{1,9}) from ")
BANG = re.compile(r"[a-z]+(\([^)]*\))?!: ")
# the word as a mark: bold, in brackets, in a heading or at the start of an entry; a sentence about the word is none, and nor is
# code. In small letters it is one at the start of an entry or a heading and in brackets, when it is not about breaking something
MARK = re.compile(r"\*\*\W{0,9}BREAKING\b|[(\[（【]BREAKING\b|^#+\s.*\bBREAKING\b|^[-*+]\s+\W*BREAKING\b"
                  r"|(?<!\b[Nn]o )(?<!\b[Nn]on-)\bBREAKING[ -]CHANGES?\s*:"
                  r"|(?i:(?:^(?:#+|[-*+])\s+\W*|[(\[（【])breaking(?:[ -]changes?\b|\s+for\b|\s*[^\w\s]|\s*$))")
# a span of code, which ends with its paragraph, its entry of a list or its heading
CODE = re.compile(r"(?<!`)(`+)(?!`)(?:[^\n]|\n(?!\s*(?:\n|\Z|[-*+]\s|#{1,6}\s)))*?(?<!`)\1(?!`)")
ADDED = re.compile(r"###\s+(added|新增)", re.I)
HEADING = re.compile(r"(#{1,6})\s")
ENTRY = re.compile(r"[-*+] ")
SUBJECT = "\x1f"
LINK, SUBMODULE = "120000", "160000"     # modes of git


class Unread(Exception):
    """Something could not be read, so nothing is known about it."""


class NoPlugin(Exception):
    """There is nothing to check here."""


def plain(text):
    return "".join(c if c.isprintable() or c in "\u200c\u200d" or unicodedata.category(c) == "Zs" else f"\\u{ord(c):04x}" for c in str(text))


def row(*cells):
    print("\t".join(plain(c) for c in cells), flush=True)


def without_code(text):
    """The lines of a Markdown text, as many as before, without what is code in them."""
    outside = dict(issuerefs._numbered_outside_fences(text))
    lines = [outside.get(i, "") for i in range(text.count("\n") + 1)]
    return CODE.sub(lambda m: "x" + "\n" * m.group().count("\n"), "\n".join(lines)).split("\n")


def without_comments(text):
    """A Markdown text without its HTML comments, such as the hints of a template."""
    kept = []
    while "<!--" in text:
        before, _, rest = text.partition("<!--")
        _, end, after = rest.partition("-->")
        if not end:
            break
        kept.append(before)
        text = after
    return "".join(kept) + text


class Repo:
    """The repository as origin has it."""

    def __init__(self, start):
        self.root, self.names = start, set()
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
            code, out, err = ghread.run_cmd(["git", "-C", self.root, *GIT, *args])
        except (ghread.Stop, ValueError) as e:      # ValueError: a name that no command can be given, such as one with a NUL
            raise Unread(f"git {args[0]}: {e}") from None
        if code != 0:
            lines = err.strip().splitlines() or [f"exit code {code}"]
            raise Unread(f"git {args[0]}: {next((x for x in lines if x.startswith(('fatal:', 'error:'))), lines[-1])}")
        return out

    def known_as(self, names):
        """The names of this repository on GitHub, in lower case."""
        self.names = names
        own = "|".join(map(re.escape, sorted(names, key=len, reverse=True)))
        self.own = re.compile(rf"(?<![\w./-])(?:https?://github\.com/(?:{own})/(?:issues|pull)/|(?:{own})#)(?=\d)", re.I)

    def named(self, text):
        """Every issue number that a text holds, also as `OWNER/REPO#N` or as the address of an issue of this repository."""
        return set(issuerefs.numbers(self.own.sub("#", text))[1])

    def said(self, text, rx=issuerefs.DECL):
        """The issue numbers that a text says it is about. Code is an example and says nothing."""
        text = without_comments("\n".join(without_code(self.own.sub("#", text))))
        return set(issuerefs.numbers(text, rx)[0]) | set(issuerefs.behind(text))

    def file(self, commit, path, links=5):
        """The text of a file of a commit; None when it has none there. A link to another file of the commit is followed."""
        listed = self.git("ls-tree", commit, "--", f":(top,literal){path}").split()
        if len(listed) < 3 or listed[1] != "blob":
            return None
        text = self.git("cat-file", "blob", listed[2])
        if listed[0] != LINK:
            return text
        to = posixpath.normpath(posixpath.join(posixpath.dirname(path), text))
        return self.file(commit, to, links - 1) if links and not to.startswith(("/", "..")) else None

    def tree(self, commit, folder):
        """{path: mode} of every file, link and submodule below a folder."""
        out = self.git("ls-tree", "-r", "-z", commit, "--", f":(top,literal){folder}" if folder != "." else ".")
        return {line.split("\t", 1)[1]: line[:6] for line in out.split("\0") if line}

    def files(self, commit, folder):
        return list(self.tree(commit, folder))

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
            self.git("fetch", "--quiet", "--no-tags", "--end-of-options", "origin", source)
            self.git("cat-file", "-e", f"{commit}^{{commit}}")


def below(folder, name):
    return posixpath.normpath(posixpath.join(folder, name))


def parsed(text, what):
    try:
        data = json.loads(text.lstrip("\ufeff"))
    except (ValueError, RecursionError):
        raise Unread(f"{what} is not valid JSON") from None
    if not isinstance(data, dict):
        raise Unread(f"{what} is not a JSON object")
    return data


class Plugin:
    """An entry of marketplace.json. `folder` is where the plugin is on the branch, `old` where it was in the published commit."""

    def __init__(self, repo, entry, folder):
        self.repo, self.name, self.folder, self.entry = repo, entry["name"], folder, entry
        said = entry.get("version") if isinstance(entry.get("version"), str) else None
        self.head_version = self.version(repo.head, folder) or said
        source = entry["source"]
        ref, sha = (source.get("ref"), source.get("sha")) if isinstance(source, dict) else (None, None)
        self.missing = None
        if sha:
            if not (isinstance(sha, str) and COMMIT.match(sha)):
                raise Unread(f"the sha of marketplace.json is no commit: {short(str(sha), 60)}")
            repo.have(sha, sha)
            self.base, self.how = sha, "sha of marketplace.json"
        elif ref and f"refs/heads/{ref}" not in repo.refs:
            self.base, self.how = repo.tag(ref), f"tag {ref} of marketplace.json"
            if not self.base:
                self.missing = f"marketplace.json installs {self.name} from {ref}, and origin has no tag or branch of that name"
                self.base, self.how = self.last_tag() or self.set_version()
        else:
            if not self.head_version:
                raise Unread("it has no version: Claude Code takes each commit of the branch for a new one, so there is no release to prepare")
            self.base, self.how = self.last_tag() or self.set_version()
        self.old = self.folder_at(self.base)
        if not self.old:
            raise Unread(f"the published commit {self.base[:12]} has no folder of it")
        self.published = self.version(self.base, self.old) or said or "?"
        self.paths = sorted({f":(top,literal){f}" if f != "." else ":(top)" for f in (folder, self.old)})

    def folder_at(self, commit):
        """The folder the plugin had in an earlier commit: marketplace.json of then knows it, also when it was renamed since."""
        if self.repo.file(commit, MARKETPLACE) is not None:
            try:
                then = listed(self.repo, commit)
            except Unread:      # it was broken then: what is known is the folder of today
                then = []
            for entry, places in then:
                here = isinstance(entry.get("source"), str) or repository_of(entry.get("source")) in self.repo.names
                if entry["name"] == self.name and here and standing(self.repo, places, commit):
                    return standing(self.repo, places, commit)
        return self.folder if self.folder == "." or self.repo.files(commit, self.folder) else None

    def version(self, commit, folder):
        text = self.repo.file(commit, below(folder, MANIFEST))
        value = parsed(text, f"plugin.json of {self.name}").get("version") if text else None
        return value if isinstance(value, str) else None

    def last_tag(self):
        name = f"v{self.head_version}" if self.folder == "." else f"{self.name}-v{self.head_version}"
        commit = self.repo.tag(name)
        return (commit, f"tag {name}") if commit else None

    def set_version(self):
        """The commit that gave plugin.json the version it has on the branch."""
        found, folder, start = None, self.folder, self.repo.head
        while folder:
            for commit in self.repo.git("log", "--first-parent", "--format=%H", start, "--", f":(top,literal){below(folder, MANIFEST)}").split():
                then = self.version(commit, folder)
                if then != self.head_version:
                    folder = folder if then is None else None       # None: the folder was not there, so it had another name
                    break
                found = commit
            before = self.repo.git("rev-list", "--first-parent", "--max-count=2", found).split()[1:] if folder and found else []
            earlier = self.folder_at(before[0]) if before else None     # the oldest commit may only have moved the folder
            folder, start = (earlier if earlier != folder else None), before[0] if before else None
        if not found:
            raise Unread("no commit of the branch sets its version")
        return found, "the commit that set the version, there is no tag"

    def landings(self):
        """What came into the default branch since, newest first: a merge or a squashed pull request is one of them."""
        out = self.repo.git("log", "--first-parent", "--format=%H %P", f"{self.base}..{self.repo.head}", "--", *self.paths)
        return [line.split() for line in out.splitlines()]

    def history(self):
        """{commit: (time, number of parents)} of everything that came into the default branch since."""
        out = self.repo.git("log", "--first-parent", "--format=%H %ct %P", f"{self.base}..{self.repo.head}")
        return {c: (int(time), len(parents)) for c, time, *parents in map(str.split, out.splitlines())}


def listed(repo, commit=None):
    """[(entry, the folders its source may mean)] of marketplace.json of a commit, or of the default branch."""
    text = repo.file(commit or repo.head, MARKETPLACE)
    if text is None:
        raise NoPlugin(f"{MARKETPLACE} is not on the default branch: /idd-release is for a repository that is a plugin marketplace")
    data = parsed(text, MARKETPLACE)
    meta, found = data.get("metadata"), []
    base = meta.get("pluginRoot") if isinstance(meta, dict) and isinstance(meta.get("pluginRoot"), str) else ""
    for entry in data.get("plugins") if isinstance(data.get("plugins"), list) else []:
        if isinstance(entry, dict) and isinstance(entry.get("name"), str):
            source = entry.get("source")
            if isinstance(source, str):
                places = ([posixpath.join(base, source)] if base and "/" not in source else []) + [source]
            else:
                places = [source.get("path") if isinstance(source, dict) and isinstance(source.get("path"), str) else "."]
            found.append((entry, [posixpath.normpath(p) for p in places]))
    return found


def standing(repo, places, commit=None):
    """The first of these folders that a commit has, or the default branch; or None."""
    return next((p for p in places if not p.startswith(("/", "..")) and (p == "." or repo.files(commit or repo.head, p))), None)


def own_plugins(repo, here):
    """([(entry, folder)], [(name, why)]): the entries of marketplace.json that install a folder of this repository, and those
    of which this is not known. `here` holds the names of the repository in lower case."""
    entries = [(entry, places, repository_of(entry.get("source"))) for entry, places in listed(repo)]

    def same(name):
        """Is this an earlier name of the repository? GitHub answers for one with the name of today."""
        try:
            now = api(f"repos/{name}", f"the repository {name}")
        except Unread as e:
            return False if "HTTP 404" in str(e) else e     # the repository itself could be read, under each of its names
        return isinstance(now, dict) and str(now.get("full_name")).lower() in here
    others = sorted({name for _, _, name in entries if name} - here)
    known = {**dict(zip(others, gh_rest.each(same, others))), **{n: True for n in here}}
    found, unread = [], []
    for entry, places, name in entries:
        try:
            if isinstance(known.get(name), Unread):
                raise known[name]
            if isinstance(entry.get("source"), str) or known.get(name):
                folder = standing(repo, places)
                if not folder:
                    raise Unread(f"marketplace.json installs it from {places[-1]}, which is not on {repo.default}")
                found.append((entry, folder))
        except Unread as e:
            unread.append((entry["name"], str(e)))
    return found, unread


def repository_of(source):
    """owner/name in lower case of a source that is a repository of github.com, else None."""
    kind = source.get("source") if isinstance(source, dict) else None
    url = source.get({"git-subdir": "url", "url": "url", "github": "repo"}[kind]) if kind in ("git-subdir", "url", "github") else None
    try:
        host, name = gh_rest.split_repo(url) if isinstance(url, str) else ("", "")
    except gh_rest.UsageError:
        return None
    return name.lower() if name and (host or "github.com") == "github.com" else None


def api(path, what):
    try:
        return gh_rest.api(path, "github.com", what)
    except gh_rest.GhError as e:
        raise Unread(str(e)) from None


# ── CHANGELOG.md ────────────────────────────────────────────────────────────

def sections(text):
    """[(heading in lower case, the lines below it)] of a changelog. A heading inside a fenced block is no heading."""
    found, lines = [], None
    outside = {i for i, _ in issuerefs._numbered_outside_fences(text or "")}
    for i, line in enumerate((text or "").split("\n")):
        if line.startswith("## ") and i in outside:
            m = SECTION.match(line)
            lines = [] if m else None
            if m:
                found.append((m.group(1).lower().lstrip("v"), lines))
        elif lines is not None:
            lines.append(line)
    return found


def number(version):
    m = VERSION.match(version or "")
    return tuple(map(int, m.groups())) if m else None


class Changelog:
    def __init__(self, plugin):
        repo = plugin.repo
        self.path, before = None, ""
        for path, old in ((below(plugin.folder, "CHANGELOG.md"), below(plugin.old, "CHANGELOG.md")), ("CHANGELOG.md", "CHANGELOG.md")):
            text = repo.file(repo.head, path)
            if text is not None:
                self.path, before = path, repo.file(plugin.base, old) or ""
                break
        now = sections(text) if self.path else []
        self.marks = {line for line, bare in zip(text.split("\n"), without_code(text)) if MARK.search(bare)} if self.path else set()
        then, known, last = {}, set(before.split("\n")), number(plugin.published)
        for h, lines in sections(before):
            then.setdefault(h, []).extend(lines)
        self.pending, self.late, released = [], [], []
        for h, lines in now:
            if h in then and h != "unreleased" or number(h) and last and number(h) <= last:
                released += lines
                if h in then:
                    self.late += [(h, x) for x in self.came_late(repo, lines, known, then[h], set(text.split("\n")))]
            else:
                # A line that the published commit has is installed already, whatever heading it stands under
                self.pending += [x for x in lines if x.startswith("#") or x not in known]
        self.pending_numbers, self.released_numbers = repo.named("\n".join(self.pending)), repo.named("\n".join(released))

    @staticmethod
    def came_late(repo, lines, known, then, today):
        """The entries that a released version got after its release. One that only reads differently now, or names one more issue,
        is none: for each entry of then that is nowhere in the changelog of today, one of the new ones is taken for it."""
        before = repo.named("\n".join(then))
        new = sorted((x for x in lines if ENTRY.match(x) and x not in known), key=lambda x: bool(repo.named(x) & before))    # the likely edits last
        gone = sum(bool(ENTRY.match(x)) and x not in today for x in then)
        return [short(x[2:].strip(), 120) for x in new][:max(len(new) - gone, 0)]

    def below(self, fits):
        """[(line, has it text below it)] of the headings of the pending sections that fit. A deeper heading ends none."""
        found, depth = [], None
        for line in self.pending:
            m = HEADING.match(line)
            if m and (depth is None or len(m.group(1)) <= depth):
                depth = None
                if fits(line):
                    depth = len(m.group(1))
                    found.append([line, False])
            elif not m and line.strip() and depth is not None:
                found[-1][1] = True
        return found

    def added(self):
        """Is there an entry under a heading Added?"""
        return any(text for _, text in self.below(ADDED.match))


    def marked(self):
        """The lines that are marked BREAKING. A heading with nothing below it is none."""
        full = {line for line, text in self.below(self.marks.__contains__) if text}
        return [x for x in self.pending if x in self.marks and (x in full or not HEADING.match(x))]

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


def flag(keys, name):
    """A value of a frontmatter that is true or false, without its quotes and without a comment behind it."""
    return re.sub(r"\s+#.*", "", keys.get(name, "")).strip("\"' ").lower()


def links(plugin, commit, folder):
    """The folders of a plugin that are a link or a submodule: git lists no file below them, so they cannot be compared."""
    found = {posixpath.relpath(path, folder) for path, mode in plugin.repo.tree(commit, folder).items() if mode in (LINK, SUBMODULE)}
    return {rel for rel in found if re.match(r"(\.|skills|commands|agents|skills/[^/]+|commands/.*(?<!\.md))\Z", rel)}


def surface(plugin, commit, folder):
    """What a user can type, what Claude can run, the options of both, and what the plugin brings along."""
    repo, typed, run, options, parts = plugin.repo, set(), set(), {}, {}
    for path in repo.files(commit, folder):
        rel = posixpath.relpath(path, folder)
        m = re.match(r"skills/([^/]+)/SKILL\.md\Z|commands/(.+)\.md\Z", rel)
        if m:
            name, keys = m.group(1) or m.group(2), frontmatter(repo.file(commit, path))
            if flag(keys, "user-invocable") != "false":
                typed.add(name)
            if flag(keys, "disable-model-invocation") != "true":
                run.add(name)
            options[name] = set(re.findall(r"(?<![\w-])--[a-z][a-z0-9-]*", keys.get("argument-hint", "")))
        elif re.match(r"agents/[^/]+\.md\Z", rel):
            parts.setdefault("agent", set()).add(posixpath.basename(rel)[:-3])
    manifest = parsed(repo.file(commit, below(folder, MANIFEST)) or "{}", f"plugin.json of {plugin.name}")
    for key, rel, word in (("mcpServers", ".mcp.json", "MCP server"), ("hooks", "hooks/hooks.json", "hook on")):
        text, names = repo.file(commit, below(folder, rel)), set()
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
    then, now = (plugin.base, plugin.old), (plugin.repo.head, plugin.folder)
    typed, run, options, parts, own = surface(plugin, *then)
    typed2, run2, options2, parts2, own2 = surface(plugin, *now)
    breaks, new, look = [], [], []
    hidden, hidden2 = links(plugin, *then), links(plugin, *now)

    def seen(names, hidden, *folders):
        """The names that are not below one of the links, where they may still be."""
        return set() if hidden & {".", *folders} else {n for n in names if f"{folders[0]}/{n}" not in hidden}

    def add(rows, text, names):
        if names:
            rows.append(f"{text}: {', '.join(sorted(names))}")

    def slash(names):
        return {f"/{n}" for n in names}
    stay = options.keys() & options2.keys()
    add(breaks, "gone", slash(seen(options.keys() - options2.keys(), hidden2, "skills", "commands")))
    add(breaks, "can no longer be typed", slash((typed - typed2) & stay))
    add(breaks, "can no longer be run by Claude", slash((run - run2) & stay))
    add(new, "skill or command", slash(seen(options2.keys() - options.keys(), hidden, "skills", "commands")))
    for name in sorted(stay):
        add(look, f"/{name}, its argument-hint does not name any more", options[name] - options2[name])
        add(new, f"/{name}, option", options2[name] - options[name])
    for word in sorted(parts.keys() | parts2.keys()):
        had, has = parts.get(word, set()), parts2.get(word, set())
        if word == "agent" and (hidden | hidden2) & {".", "agents"}:
            continue
        add(breaks if word in ("agent", "MCP server") else look, f"{word}, gone", had - has)
        add(look if word == "dependency" else new, f"{word}, added", has - had)
    add(look, "plugin.json names places of its own, which were not compared", own | own2)
    add(look, "a link or a submodule, which was not compared", {plugin.folder if n == "." else n for n in hidden | hidden2})
    return breaks, new, look


def binaries(plugin):
    """[(file, version or ?)]: signs that the plugin downloads an executable. plugin-deploy decides what that means."""
    repo, where = plugin.repo, below(plugin.folder, MANIFEST)
    manifest, found = parsed(repo.file(repo.head, where) or "{}", f"plugin.json of {plugin.name}"), []
    own = manifest.get("binaries")
    for name, value in (own.items() if isinstance(own, dict) else ()):
        found.append((f"{name} in plugin.json", str(value.get("version") or "?") if isinstance(value, dict) else "?"))
    for key in ("binary_version", "binaryVersion"):
        if key in manifest:
            found.append((f"{key} in plugin.json", str(manifest[key])))
    for folder in ("bin", "hooks"):
        for path in repo.files(repo.head, below(plugin.folder, folder)):
            if re.search(r"/releases/|\bgh release download\b", repo.file(repo.head, path) or ""):
                found.append((posixpath.relpath(path, plugin.folder), "?"))
    return found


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
        """{merge commit: number} of the merged pull requests that GitHub names for a commit, or Unread when that is not known."""
        try:
            got = api(f"repos/{self.repo}/commits/{commit}/pulls", f"the pull request of {commit[:8]}")
        except Unread as e:
            return e
        return {p.get("merge_commit_sha"): p["number"] for p in (got if isinstance(got, list) else ())
                if isinstance(p, dict) and isinstance(p.get("number"), int) and p.get("merged_at")}

    def checks(self, commit):
        """{name: passed|failed|running} of a commit: check runs and commit statuses."""
        found, page, order = {}, 1, ("passed", "running", "failed")

        def add(name, state):       # two workflows may have a job of the same name: the worst one counts
            found[name] = max(found.get(name, "passed"), state, key=order.index)
        while True:
            got = api(f"repos/{self.repo}/commits/{commit}/check-runs?per_page=100&page={page}", "the checks of the branch")
            runs = got.get("check_runs") or []
            for r in runs:
                add(str(r.get("name")), "running" if r.get("status") != "completed" else
                    "passed" if r.get("conclusion") in ("success", "neutral", "skipped") else "failed")
            if len(runs) < 100:
                break
            page += 1
        for s in api(f"repos/{self.repo}/commits/{commit}/status?per_page=100", "the statuses of the branch").get("statuses") or []:
            add(str(s.get("context")), {"success": "passed", "pending": "running"}.get(s.get("state"), "failed"))
        return found


class Landing:
    """One merge or commit of the default branch: its pull request, its files, the issues it names."""

    def __init__(self, plugin, commit, parents):
        repo = plugin.repo
        self.commit, self.parents = commit, parents
        first = [f"{parents[0]}..{commit}"] if parents else [commit]
        out = repo.git("log", f"--format=%x00%P{SUBJECT}%s{SUBJECT}%b", *first, "--", *plugin.paths)
        at, self.title, text = repo.git("log", "-1", f"--format=%ct{SUBJECT}%s{SUBJECT}%b", commit).split(SUBJECT, 2)
        self.time, self.refs, self.bang = int(at), set(), False
        for before, subject, body in [("", self.title, text)] + [m.split(SUBJECT, 2) for m in out.split("\0") if m]:
            brought = before.split()[1:]
            if brought and not repo.git("rev-list", "-1", *brought, f"^{parents[0]}").strip():
                subject = ""        # `Merge main (#7)` on the way: what it brought was on the default branch already
            self.refs |= repo.named(subject) | repo.said(body, issuerefs.COMMIT_REFS)
            self.bang = self.bang or bool(BANG.match(subject) or re.search(r"^BREAKING[ -]CHANGE: ", f"{subject}\n{body}", re.M))
        m = MERGE_SUBJECT.match(self.title)
        self.maybe = int(m.group(1)) if m and len(parents) > 1 else None      # a title is no proof: GitHub is asked about the others
        names = repo.git("diff-tree", "-r", "-z", "--no-commit-id", "--no-renames", "--name-only",
                         *([parents[0], commit] if parents else ["--root", commit]), "--", *plugin.paths)
        self.folders = collections.Counter()
        for name in filter(None, names.split("\0")):
            folder = next(f for f in (plugin.folder, plugin.old) if f == "." or name == f or name.startswith(f + "/"))
            inside = posixpath.relpath(name, folder)
            self.folders["tests" if "/tests/" in f"/{inside}" else inside.split("/")[0] if "/" in inside else inside] += 1
        self.pull, self.issues, self.unread = None, [], []

    def files(self):
        return ", ".join(f"{k} {n}" if n > 1 else k for k, n in sorted(self.folders.items()))

    def same_rebase(self, last):
        """Did GitHub write this commit together with the merge commit of a pull request, given as (time, number of parents)?
        `Rebase and merge` writes all its commits at once, and the pull request names only the last one."""
        return bool(last) and len(self.parents) == last[1] == 1 and 0 <= last[0] - self.time <= 10

    def take(self, other):
        self.refs |= other.refs
        self.folders += other.folders
        self.bang = self.bang or other.bang


def short(text, most=200):
    return text if len(text) <= most else text[:most - 1] + "…"


def some(names):
    names = [n for n in names if n]
    return ", ".join(names[:20]) + (f" and {len(names) - 20} more" if len(names) > 20 else "")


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
    for where, version in binaries(plugin):
        row("binary", where, version)
    landings = [Landing(plugin, line[0], line[1:]) for line in plugin.landings()]
    if plugin.missing:
        row("problem", "not-there", plugin.missing)
    if not landings:
        row("nothing", plugin.name)
        return True
    github.load(set().union(*(x.refs for x in landings)) | {x.maybe for x in landings if x.maybe})
    complete, others = True, []
    for x in landings:
        item = github.items.get(x.maybe)
        if item and item.pull and item.merged:
            x.pull = x.maybe
        else:
            others.append(x)    # also one whose title ends with a number: somebody may have written that
    history = plugin.history()      # also what did not change this plugin: the last commit of a pull request may be one of those
    for x, pulls in zip(others, gh_rest.each(lambda x: github.pull_of(x.commit), others)):
        if isinstance(pulls, Unread):
            complete = bool(row("unknown", pulls))
        else:       # its own pull request; or one whose last commit is here and that brought this one too
            x.pull = pulls.get(x.commit) or next((n for c, n in pulls.items() if x.same_rebase(history.get(c))), None)
    first = {}
    for x in list(landings):
        if x.pull and first.setdefault(x.pull, x) is not x:
            first[x.pull].take(x)       # one row for all commits of a pull request
            landings.remove(x)
    github.load({x.pull for x in landings if x.pull})
    for x in landings:
        if github.items.get(x.pull):
            x.refs |= repo.said(github.items[x.pull].body) | repo.named(github.items[x.pull].title)
    github.load(set().union(*(x.refs for x in landings)))
    changelog, issues = Changelog(plugin), {}
    for x in landings:
        known = {n: github.items[n] for n in x.refs if github.items.get(n)}
        x.issues = sorted(n for n, i in known.items() if not i.pull)
        inner = sorted(n for n, i in known.items() if i.pull and i.merged and n != x.pull)
        x.unread = sorted(n for n in x.refs if github.items[n] is None and n != x.pull)
        pull = github.items.get(x.pull)
        names = [told(x.issues), f"{told(x.unread)} (not read)" if x.unread else "", f"PR {told(inner)}" if inner else ""]
        row("change", f"PR #{x.pull}" if x.pull else x.commit[:12], pull.title if pull else x.title, x.files(),
            "; ".join(filter(None, names if x.issues or x.unread else ["names no issue", *names])))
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
    silent = [x for x in landings if not x.issues and not x.unread and not ({x.pull} & changelog.pending_numbers)]
    breaks, new, look = [], [], []
    try:
        breaks, new, look = compared(plugin)
    except Unread as e:
        complete = bool(row("unknown", f"{plugin.name}: what stops working and what is new: {e}"))
    breaks += [f"{x.commit[:12]} is marked as a breaking change: {x.title}" for x in landings if x.bang]
    marked = changelog.marked()
    for word, lines in (("breaks", breaks), ("new", new), ("look", look), ("marked", marked)):
        for line in lines:
            row(word, short(line.strip()) if word == "marked" else line)
    row("suggest", *suggestion(plugin.published, breaks, marked, new, changelog.added()))
    if not any(line.strip() and not line.startswith("#") for line in changelog.pending):
        row("problem", "empty", f"{changelog.path} has no entry that is not released yet" if changelog.path else "there is no CHANGELOG.md")
    if missing:
        row("problem", "no-changelog", f"no entry under a version that is not released yet names {told(missing)}")
    if silent:
        row("problem", "no-changelog", "these changes name no issue, and no entry names their pull request: "
            + ", ".join(f"PR #{x.pull}" if x.pull else x.commit[:12] for x in silent))
    for h, what in changelog.late:
        row("problem", "late", f"[{h}] was released before it got this entry: {what}")
    if still_open:
        row("problem", "open", f"merged, and the issue is still open: {told(still_open)}")
    if breaks and not marked:
        row("problem", "unmarked", "something stops working for users, and no entry that is not released yet says BREAKING")
    if number(plugin.head_version) and plugin.head_version != plugin.published:
        row("problem", "raised", f"plugin.json on the branch already says {plugin.head_version}, and {plugin.published} is what is installed")
    if checks is not None and (not checks or set(checks.values()) != {"passed"}):
        row("problem", "ci", "not every check of the branch has passed" if checks else "GitHub has no check for this commit"
            + (", and there are workflows: it may be too early" if repo.files(repo.head, ".github/workflows") else ", and there are no workflows"))
    return complete


def steps(repo):
    for path in repo.files(repo.head, "."):
        if "/" in path or not STEP_FILES.match(path):
            continue
        text = repo.file(repo.head, path) or ""
        for i, line in issuerefs._numbered_outside_fences(text):
            if STEPS.match(line):
                row("steps", f"{path}:{i + 1}", line.strip("# ").strip())


def check(args):
    repo = Repo(args.repo_root)
    given = args.repo or repo.git("remote", "get-url", "origin").strip()
    try:
        host, name = gh_rest.split_repo(given)
    except gh_rest.UsageError:
        raise Unread("origin is no repository of GitHub: give it with --repo OWNER/REPO") from None
    if (host or "github.com") != "github.com":
        raise Unread(f"origin is on {host}, not on github.com")
    current, readable = name, True
    try:
        now = api(f"repos/{name}", f"the repository {name}")
        current = now["full_name"] if isinstance(now, dict) and isinstance(now.get("full_name"), str) else name
    except Unread as e:
        readable = bool(row("unknown", e))
    repo.known_as({name.lower(), current.lower()})
    entries, unread = own_plugins(repo, repo.names)
    for line in unread:
        row("unknown", ": ".join(line))
    names = [e["name"] for e, _ in entries]
    if args.plugin and args.plugin in {name for name, _ in unread}:
        return 1
    if args.plugin and args.plugin not in names:
        raise NoPlugin(f"{args.plugin} is not one of the plugins of this repository: {', '.join(names) or 'there is none'}")
    if not entries and not unread:
        raise NoPlugin(f"no entry of {MARKETPLACE} installs a folder of this repository")
    github, complete, checks, full, rest = GitHub(current), readable and not unread, None, [], []
    for entry, folder in entries:
        try:
            plugin = Plugin(repo, entry, folder)
            plugin.changes = len(plugin.landings())
        except Unread as e:
            complete = bool(row("unknown", f"{entry['name']}: {e}"))
            continue
        (full if plugin.name == args.plugin or (not args.plugin and (plugin.changes or plugin.missing)) else rest).append(plugin)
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
        if plugin.missing:
            row("problem", "not-there", plugin.missing)
        row(*(("other", plugin.name, plugin.published, plugin.changes) if args.plugin else ("nothing", plugin.name)))
    for line in github.unread:
        complete = bool(row("unknown", line))
    return 0 if complete else 1


# ── ready ───────────────────────────────────────────────────────────────────

DEPLOY = ("harness-devtools", "che-plugin-devtools", "3.5.0")   # what publishes: its skill plugin-deploy, and since when it fits


def since(repo, commit):
    """What the checkout has on top of the commit that was checked. Nothing when the history does not hold that one any more."""
    try:
        repo.git("merge-base", "--is-ancestor", commit, "HEAD")
        return repo.git("log", "--format=%h %s", f"{commit}..HEAD").splitlines()
    except Unread:
        return []


def ready(args):
    repo, reasons = Repo(args.repo_root), []
    tip, there = f"origin/{repo.default}", f"plugins/{args.plugin}"
    if os.environ.get("CLAUDE_CODE_REMOTE") == "true":
        reasons.append("a cloud session cannot push a tag: run /idd-release on your own computer")
    if not repo.files(repo.head, f"{there}/.claude-plugin/plugin.json"):
        reasons.append(f"{there} is not on {repo.default}, and plugin-deploy publishes only plugins of that folder")
    moved = not repo.head.startswith(args.commit)
    branch = repo.git("branch", "--show-current").strip()
    own = repo.git("log", "--format=%h %s", f"{repo.head}..HEAD").splitlines()
    sent = since(repo, args.commit) if moved and args.prepared and not own else []
    if sent:        # also when somebody pushed on top of it
        reasons.append(f"{tip} has the commits of this checkout already: {short('; '.join(sent))}. When the release is one of them, it is out, and `installed` is next")
    elif moved:
        reasons.append(f"{repo.default} moved to {repo.head[:12]} after the check: start again, so that what goes out was checked")
    if branch != repo.default:
        reasons.append(f"the checkout is on {branch or 'no branch'}, and a release is made on {repo.default}")
    elif own and (moved or not args.prepared):
        reasons.append(f"{repo.default} here has commits that origin does not have: {short('; '.join(own))}. "
                       f"When a release that did not go out left them, `git reset --keep {tip}` drops them; keep work of your own on a branch first")
    elif not sent and repo.git("rev-list", "-1", f"HEAD..{repo.head}").strip():
        reasons.append(f"{repo.default} here is behind origin: `git merge --ff-only {tip}`")
    changed = [x[3:] for x in repo.git("status", "--porcelain", "-z", "--no-renames", "--untracked-files=all").split("\0") if x]
    if changed and not args.prepared:
        reasons.append("the working tree has changes that are not committed")
    name, market, least = DEPLOY
    code, out, _ = ghread.run_cmd([sys.executable, "-I", os.path.join(os.path.dirname(os.path.realpath(__file__)), "plugin-dirs.py"),
                                   "locate", "--plugin", name, "--marketplace", market, "--min", least])
    found = parsed(out, "the answer of plugin-dirs.py") if code == 0 else {"reason": "plugin-dirs.py failed"}
    if found.get("status") != "ok":
        reasons.append(f"{found.get('reason')}: {name} {least} or later publishes. Install it with `claude plugin marketplace add "
                       f"PsychQuantAgent/{market}` and `claude plugin install {name}@{market}`, or update it with `claude plugin update "
                       f"{name}@{market}`; then restart Claude Code, because a running session keeps the old one, and run /idd-release again")
    for commit in repo.git("rev-list", f"{repo.head}..HEAD").split() if args.prepared else ():
        row("local", commit[:12], repo.git("log", "-1", "--format=%s", commit).strip(),
            some(repo.git("diff-tree", "-r", "-z", "--name-only", f"{commit}^", commit).split("\0")))
    if changed and args.prepared:
        row("local", "not committed", "", some(changed))
    for reason in reasons:
        row("stop", reason)
    if not reasons:
        row("ok", repo.default, repo.head[:12])
    return 1 if reasons else 0


# ── installed ───────────────────────────────────────────────────────────────

def same_files(args, commit):
    """Is this a later commit of the default branch, with the same files of the plugin as the released one?"""
    repo = Repo(args.repo_root)
    folder = next((standing(repo, places) for entry, places in listed(repo) if entry["name"] == args.plugin), None)
    if not folder or commit not in repo.git("rev-list", f"{args.commit}..{repo.head}").split():
        return False
    then, now = (repo.git("rev-parse", f"{c}:{'' if folder == '.' else folder}") for c in (args.commit, commit))
    return then == now


def absent(found, installed, full, known):
    """The dependencies of the installed plugin that are not there, and that the install did not name. `claude plugin list` names
    only the first one."""
    try:
        with open(os.path.join(found["installPath"], MANIFEST), encoding="utf-8") as f:
            needs = json.load(f).get("dependencies")
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return []       # a plugin needs no plugin.json, and a broken one is an error of the list
    names = []
    for n in needs if isinstance(needs, list) else []:
        if isinstance(n, dict):
            name, market = n.get("name"), n.get("marketplace")
        else:       # name, name@marketplace, and a range of versions behind either, such as `name@^1.0.0`
            name, _, market = re.sub(r"@[\^~<>=*][^@]*\Z", "", str(n)).partition("@")
        names.append(f"{name}@{market or full.partition('@')[2]}")
    return [f'dependency "{n}" is not installed, and the install did not say so: does allowCrossMarketplaceDependenciesOn of '
            "marketplace.json name its marketplace?" for n in names if n not in installed and n not in known]


def broken(text, full, known):
    """What `claude plugin list --json` says against the installed plugin. A dependency that is named already is left out."""
    try:
        errors = next(p for p in json.loads(text) if p["id"] == full).get("errors") or []
    except (ValueError, KeyError, TypeError, AttributeError, StopIteration):
        return ["`claude plugin list --json` did not answer, so it is not known whether the plugin loads"]
    return [e for e in map(str, errors if isinstance(errors, list) else [errors])
            if not any(name in known for name in re.findall(r'"([^"\s]+@[^"\s]+)"', e))]


def installed(args):
    claude = os.environ.get("IDD_CLAUDE_BIN", "claude")
    with tempfile.TemporaryDirectory() as home:
        env = {k: v for k, v in ghread.child_env().items() if not re.match(r"CLAUDE_CODE_(PLUGIN_|USE_COWORK_PLUGINS)", k)}
        env["CLAUDE_CONFIG_DIR"] = home

        def run(*words):
            try:
                done = subprocess.run([claude, "plugin", *words], env=env, cwd=home, stdin=subprocess.DEVNULL, capture_output=True,
                                      text=True, encoding="utf-8", errors="replace", timeout=600)
            except (OSError, subprocess.SubprocessError) as e:
                raise Unread(f"claude plugin {words[0]}: {e}") from None
            if words[0] == "list":
                return done.stdout
            if done.returncode != 0:
                said = done.stderr.strip() or done.stdout.strip()       # the progress is on stdout, the reason on stderr
                raise Unread(f"claude plugin {words[0]}: {(said.splitlines() or ['no message'])[-1]}")
            return [x.strip() for x in (done.stdout + "\n" + done.stderr).splitlines() if "Warning:" in x]

        def read(name):
            try:
                with open(os.path.join(home, "plugins", name), encoding="utf-8") as f:
                    return json.load(f)
            except (OSError, ValueError) as e:
                raise Unread(f"{name}: {e}") from None
        try:
            run("marketplace", "add", args.marketplace)
            full = f"{args.plugin}@{list(read('known_marketplaces.json'))[0]}"   # the configuration was empty
            warnings = run("install", full)
            found = read("installed_plugins.json")["plugins"][full][0]
            version, commit = found.get("version"), found.get("gitCommitSha") or ""
            warnings = [x[x.index("Warning:") + 8:].strip() for x in warnings]
            warnings += absent(found, read("installed_plugins.json")["plugins"], full, " ".join(warnings))
            warnings += broken(run("list", "--json"), full, " ".join(warnings))
        except (Unread, KeyError, IndexError, TypeError, AttributeError) as e:
            row("unknown", args.plugin, e if isinstance(e, Unread) else "the records of Claude Code could not be read")
            return 2
    note = []
    if version == args.version and commit != args.commit:
        try:
            note = ["a later commit, with the same files of the plugin"] if same_files(args, commit) else []
        except (Unread, NoPlugin) as e:
            row("unknown", args.plugin, f"{version} {commit} is installed, and it was not compared with {args.commit}: {e}")
            return 2
    same = version == args.version and (commit == args.commit or bool(note))
    for line in warnings:
        row("warning", args.plugin, line)
    row("ok" if same else "wrong", args.plugin, version, commit, *(note if same else (f"expected {args.version} {args.commit}",)))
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
    now.add_argument("--plugin", required=True)
    now.add_argument("--commit", required=True)
    now.add_argument("--prepared", action="store_true")
    two = subs.add_parser("installed", allow_abbrev=False, add_help=False)
    for name in ("repo-root", "marketplace", "plugin", "version", "commit"):
        two.add_argument(f"--{name}", required=True)
    args = parser.parse_args(argv)
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace")
    if args.command == "ready" and not re.fullmatch(r"[0-9a-f]{12,40}", args.commit):
        parser.error("--commit is the commit of the row `branch`, 12 digits or more")
    if args.command == "installed" and not COMMIT.match(args.commit):
        parser.error("--commit is the whole commit, 40 digits")
    if args.command == "installed":
        return installed(args)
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
