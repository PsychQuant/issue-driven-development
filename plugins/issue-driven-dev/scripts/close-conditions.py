#!/usr/bin/env python3
"""close-conditions.py — may /idd-close close this issue without asking anybody? (#918)

usage:
  close-conditions.py --repo R --issue N --cwd DIR --summary FILE|none [--scrub-level L] [--accepted 2,7]

R: the repository the issue lives in. DIR: the clone. FILE: the closing summary as it will be posted; `none` before it is
written, and then item 12 says that the text was not checked yet. L: the privacy level it is posted at (enforce, the
default, warn or light). --accepted: the items a person who is there said to go past.

The twelve items are a closed list; nothing is added or left out because it is alike. What cannot be read does not hold.

   1  the issue is open, the newest trusted Diagnosis has a type that reads and is not `meeting`, and the labels and the
      body do not say meeting against it (the `⚠` lines of idd-close)
   2  at least one pull request that declares the issue is merged into the default branch, and the merge is one of
      MERGES: today, one made by the account of a person
   3  the checklist gate of Step 0 passes
   4  a commit references the issue, and the history is whole
   5  the attachments are as the manifest has them; in a cloud session an issue with attachments needs a manifest there
   6  the open pull requests were read whole and none references the issue
   7  what every merged pull request that names the issue brought is on the default branch
   8  the spec archive gate says `pass`
   9  the semantic gate of Step 1.6 ran and has no warning
  10  the newest trusted verify report is PASS without a Blocking finding; the cross-model seat alone may be missing
  11  after the merge nobody else commented on the issue or its pull requests, and the issue was not opened again
  12  the session holds no posts, and the checks of gh-egress.sh find nothing in the summary

stdout: one line for each item, `<n> holds — <why>` or `<n> does not hold — <why>` (`<n> accepted — <why>` for one of
--accepted), then `result: …`. When an item that nobody accepted does not hold, the last line is
`Close stopped: <step> (item <n>) — <why>`, for the first such item.

Exit 0: all hold, or the ones that do not were accepted · 1: not · 2: usage.

--accepted is for what a person could go past before this script, so it does not count for the items in HARD, which always
stopped the close, for a `security` hold, nor in a cloud session that nobody attends (CLAUDE_CODE_SESSION_ATTENDED is not
1). Whether it was a person who said so cannot be seen here: that is up to the skill.

It reads and decides; it writes nothing to GitHub and nothing into the working tree. It fetches the default branch, and a
head of a pull request that the clone does not have, without making a branch or a tag.
"""
import contextlib
import fnmatch
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
LIB = os.path.join(HERE, "lib")
sys.path.insert(0, LIB)
import cloudsession   # noqa: E402
import commentauthor  # noqa: E402
import diagnosis      # noqa: E402
import gh_rest        # noqa: E402
import ghread         # noqa: E402
import issueprs       # noqa: E402
import issuerefs      # noqa: E402
import quotaseat      # noqa: E402
import rendered       # noqa: E402
from verifyhistory import POINTER_RE, REPORT_RE, opening   # noqa: E402

STEPS = {1: "Step 0", 2: "Step 1.55", 3: "Step 0", 4: "Step 1", 5: "Step 1.4", 6: "Step 1.5", 7: "Step 1.55", 8: "Step 1.57",
         9: "Step 1.6", 10: "Step 3.8", 11: "Step 3.8", 12: "Step 4"}
HARD = (3, 6, 8)   # Steps 0, 1.5 and 1.57 refuse whoever asks


class No(Exception):
    """The item does not hold; the message says why."""


class Security(No):
    """… and no person can accept it."""


def shown(text):
    return issueprs.shown(text, 200)


def script(name):
    spec = importlib.util.spec_from_file_location("idd_" + name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def run(*cmd, **more):
    """(exit code, stdout, stderr) of one of the plugin's own helpers."""
    try:
        p = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=600, **more)
    except (OSError, subprocess.SubprocessError) as exc:
        raise No(f"{os.path.basename(str(cmd[1]))} did not run ({exc.__class__.__name__})") from exc
    return p.returncode, p.stdout, p.stderr


def helper(name, *args):
    return run(*(["bash"] if name.endswith(".sh") else [sys.executable, "-I"]), os.path.join(HERE, name), *args)


def last_line(text):
    lines = [ln for ln in text.splitlines() if ln.strip()]
    return shown(lines[-1]) if lines else "no reason given"


# ── who merged a pull request: a closed list, one function for each kind of merge that counts ───────────────────────────

def by_a_person(pr):
    """The account of a person. GitHub does not say whether the person pressed the button or a session that uses the
    account did."""
    who = pr.get("merged_by") or {}
    name = str(who.get("login") or "")
    return f"merged by {shown(name)}" if who.get("type") == "User" and name and not name.lower().endswith("[bot]") else None


MERGES = (by_a_person,)   # a merge the run itself made (#994) is another function here


# ── what the items read, each thing once ────────────────────────────────────────────────────────────────────────────────

class Case:
    def __init__(self, repo, n, cwd, summary, level):
        self.repo, self.n, self.cwd, self.summary, self.level = repo, n, cwd, summary, level
        self.home = gh_rest.split_repo(repo)[1]
        self.scratch = None
        self._kept = {}

    def once(self, name, make):
        if name not in self._kept:
            try:
                self._kept[name] = (make(), None)
            except (No, issueprs.Unread, gh_rest.GhError, ghread.Stop) as exc:
                self._kept[name] = (None, exc)
        value, exc = self._kept[name]
        if exc is not None:
            raise exc
        return value

    def write(self, name, text):
        path = os.path.join(self.scratch, name)
        with open(path, "w", encoding="utf-8") as fh:
            fh.write(text)
        return path

    def git(self, *args):
        try:
            p = subprocess.run(["git", "-C", self.cwd, *args], stdin=subprocess.DEVNULL, capture_output=True, timeout=600,
                               env=dict(os.environ, GIT_TERMINAL_PROMPT="0"))
        except (OSError, subprocess.SubprocessError) as exc:
            raise No(f"git {args[0]} did not run") from exc
        if p.returncode != 0:
            raise No(f"git {args[0]} failed: {last_line(p.stderr.decode('utf-8', 'replace'))}")
        return p.stdout.decode("utf-8", "replace")

    def rest(self, repo, tail, what):
        return issueprs._api(repo, tail, what)

    def listed(self, repo, tail, what):
        host, name = gh_rest.split_repo(repo)
        return gh_rest.pages(f"repos/{name}/{tail}", "", host, what, name)

    def issue(self):
        return self.once("issue", lambda: self.rest(self.repo, f"issues/{self.n}", "the issue"))

    def comments_of(self, repo, n):
        stale = script("ic-stale")
        try:
            return stale.comments_of(repo, n)
        except stale.Unread as exc:
            raise No(str(exc)) from exc

    def comments(self):
        return self.once("comments", lambda: self.comments_of(self.repo, self.n))

    def me(self):
        return self.once("me", ghread.session_login)

    def trusted(self, comment):
        return commentauthor.Rule(self.me).counts(comment)

    def places(self):
        """[(repository, how a pull request there names the issue)]: the issue's own, and origin's when that is another one."""
        def make():
            kind, where = issueprs.place(self.cwd, self.repo)
            if kind not in ("same", "other"):
                raise No("origin of this clone is not a repository on github.com")
            out = [(self.repo, issueprs.reference(self.n))]
            return out + ([(where, issueprs.reference(self.n, self.home))] if kind == "other" else [])
        return self.once("places", make)

    def pulls(self, state):
        """[(repository, pull request)] that name the issue, from lists that were read whole."""
        def make():
            found, since = [], issueprs.issue_created(self.repo, self.n)
            for repo, rx in self.places():
                complete, prs = issueprs.find(repo, state, rx, since)
                if not complete:
                    raise No(f"the {state} pull requests of {issueprs.name_of(repo)} were not read whole")
                found += [(repo, pr) for pr in prs]
            return found
        return self.once(f"pulls-{state}", make)

    def merges(self):
        """How the declaring ones on the default branch were merged, as far as the merge counts."""
        def make():
            found, why = [], []
            for repo, pr in self.pulls("merged"):
                if not pr["declared"]:
                    continue
                name = f"{'' if repo == self.repo else issueprs.name_of(repo)}#{pr['number']}"
                one = self.rest(repo, f"pulls/{pr['number']}", f"pull request {name}")
                default = self.rest(repo, "", "the repository").get("default_branch")
                if one.get("merged_at") is None or not default or (one.get("base") or {}).get("ref") != default:
                    why.append(f"{name} was not merged into the default branch")
                    continue
                how = next((h for h in (kind(one) for kind in MERGES) if h), None)
                if how:
                    found.append(f"{name} was {how}")
                else:
                    why.append(f"{name} was merged by {shown((one.get('merged_by') or {}).get('login') or 'nobody GitHub names')}, "
                               "which is not the account of a person")
            if not found:
                raise No("; ".join(why) or f"no merged pull request declares #{self.n}")
            return "; ".join(found)
        return self.once("merges", make)

    def tip(self):
        """The default branch of origin, as fetched now."""
        def make():
            rc, out, _ = helper("origin-repo.py", "default-branch", "--cwd", self.cwd)
            if rc != 0 or not out.strip():
                raise No("the default branch of origin could not be read")
            self.git("fetch", "-q", "--no-tags", "origin", "--", out.strip())
            return self.git("rev-parse", "-q", "--verify", "FETCH_HEAD^{commit}").strip()
        return self.once("tip", make)

    def whole(self):
        if self.git("rev-parse", "--is-shallow-repository").strip() != "false":
            raise No("the history of this clone is not whole")

    def grep(self):
        """A commit names the issue as `#N`, or as `OWNER/REPO#N` in a separate code repository."""
        own = "".join("\\" + c if c in issuerefs.ERE_SPECIAL else c for c in self.home)
        return f"{issuerefs.git_ere(self.n)}|(^|[^A-Za-z0-9_./-]){own}#{self.n}([^0-9]|$)"

    def commits(self):
        self.whole()
        return self.git("log", "--format=%h", "-E", f"--grep={self.grep()}", "HEAD", self.tip(), "--").split()

    def checklist(self):
        return self.once("checklist", lambda: checklist(self))


# ── item 3: the checklist gate of Step 0 ────────────────────────────────────────────────────────────────────────────────

HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*?)\s*#*\s*$")
BOX = re.compile(r"^\s*[-*+]\s*\[(.)\]\s*(.*)$")
NOTE = re.compile(r"\s*[（(].*$")
REASON = re.compile(r"(?:—|–|--| - |[:：(（]).*\w")


def boxes_of(body):
    """{section: [(mark, text, has a reason)]} of the sections Step 0 reads, in one body or comment."""
    lines, out, path = list(issuerefs._outside_fences((body or "").replace("\r\n", "\n"))), {}, []
    for i, line in enumerate(lines):
        h = HEADING.match(line)
        if h:
            level = len(h.group(1))
            path = [p for p in path if p[0] < level] + [(level, NOTE.sub("", h.group(2)).strip(" *`:：").lower())]
            continue
        box = BOX.match(line)
        if not box or not path:
            continue
        names = [name for _, name in path]
        section = ("implementation complete" if "implementation complete" in names and names[-1] == "checklist" else
                   "current status" if "current status" in names and names[-1] == "tasks" else
                   names[-1] if names[-1] in ("strategy", "implementation plan") or
                   (names[-1] in ("todo", "tasks", "checklist") and not {"implementation complete", "current status"} & set(names))
                   else next((name for name in names if name in ("strategy", "implementation plan")), None))
        if section is None:
            continue
        following = lines[i + 1] if i + 1 < len(lines) else ""
        reason = bool(REASON.search(box.group(2))) or bool(re.match(r"^\s{2,}[-*+]\s+(?!\[.\])\S", following))
        out.setdefault(section, []).append((box.group(1), box.group(2), reason))
    return out


def checklist(case):
    """(the items that count, the open ones)."""
    sources = boxes_of(case.issue().get("body"))
    for c in case.comments():   # oldest first: the newest comment with a section replaces the older ones
        found = boxes_of(c.get("body"))
        if not case.trusted(c):
            found.pop("implementation complete", None)   # a stranger cannot say that the work is done
        sources.update(found)

    def blocks(item):
        mark, _, reason = item
        return mark not in "xX" and not (mark in "~-" and reason)
    done = sources.get("implementation complete")
    if done and not any(map(blocks, done)):
        sources = {k: v for k, v in sources.items() if k not in ("strategy", "implementation plan")}
    items = [(section, item) for section, its in sources.items() for item in its]
    return items, [(section, item) for section, item in items if blocks(item)]


# ── item 9: the semantic gate of Step 1.6 ───────────────────────────────────────────────────────────────────────────────

# the line TEST_FILE_RE of Step 1.6; the suite holds the two to one text
TEST_FILE_RE = r"(^|/)(tests?|__tests__|spec)/|tests?\.[^/]*$|(^|/)test_[^/]*$|[._]spec\.[^/]*$"
SPAN = re.compile(r"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)")
NAMED = re.compile(r"(?![~/-])(?!.*://)[^\s<>{}$\"'()|;=]*[^\s<>{}$\"'()|;=/.]\.[A-Za-z0-9]{1,10}")
BARE = re.compile(r"[^/]+\.(?:py|sh|bash|zsh|md|json|jsonl|ya?ml|toml|tsv|csv|txt|js|mjs|ts|tsx|jsx|swift|rs|go|java|kt|rb|html|css|R|r)")
SPEC_FILE = re.compile(r"openspec/changes/[\w-]+/(?:proposal|design|tasks|spec)\.md")


def paths_in(text):
    """The paths an item names in backticks: with a folder, or a bare file name with the ending of a source or text file."""
    for _, span in SPAN.findall(text):
        span = re.sub(r":\d+(?:[-–]\d+)?$", "", span.strip())
        if NAMED.fullmatch(span) and ("/" in span or BARE.fullmatch(span)):
            yield span


def among(path, files):
    """A path may be written from some folder down; a glob stands for the files it matches."""
    if any(c in path for c in "*?"):
        return any(fnmatch.fnmatchcase(f, path) or fnmatch.fnmatchcase(f, "*/" + path) for f in files)
    return path in files or any(f.endswith("/" + path) for f in files)


def semantic(case):
    """(how many items a check fitted, how many none fitted, the warnings)."""
    case.whole()
    tip, grep, claims = case.tip(), case.grep(), script("test-claims").claims
    if not case.commits():
        raise No(f"the semantic gate did not run: no commit references #{case.n}")
    log = case.git("-c", "core.quotepath=off", "log", "--diff-merges=first-parent", "--no-renames", "--name-only", "-E",
                   f"--grep={grep}", "--pretty=format:", "HEAD", tip, "--")
    changed = {f for f in log.split("\n") if f}
    rc, out, err = helper("close-final-state.py", "--cwd", case.cwd, "--grep", grep, "--also", tip)
    if rc != 0:
        raise No(f"the semantic gate did not run: {last_line(err)}")
    gone = {row.split("\t")[1] for row in out.splitlines() if row.count("\t") >= 1}
    tree = set(case.git("-c", "core.quotepath=off", "ls-tree", "-r", "--name-only", "--full-tree", tip).split("\n"))
    is_test = re.compile(TEST_FILE_RE, re.I).search
    tests = {f for f in changed if is_test(f)}
    only_run = {f for f in tree if f and is_test(f)} - changed
    warnings, passed, unchecked = [], 0, 0
    quoted = sorted(f for f in changed if f.startswith('"'))
    if quoted:
        warnings.append(f"file names that git quotes were not checked: {shown(quoted[0])}")
    for _, (mark, text, _) in case.checklist()[0]:
        if mark not in "xX":
            continue
        before, claim, paths = len(warnings), claims(text), list(paths_in(text))
        for p in paths:
            if among(p, gone) and not among(p, changed - gone):
                warnings.append(f"`{shown(p)}` was added for the issue and deleted again")
        spec = SPEC_FILE.search(text)
        missing = [p for p in paths if not among(p, changed) and p != "README.md" and not p.endswith("/README.md")
                   and not (p.startswith("docs/") and p.endswith(".md")) and not (is_test(p) if claim else among(p, only_run))]
        if claim and not tests - gone:
            warnings.append(f"an item claims test work and no test file of the issue is there: {shown(text)}")
        elif not claim and spec:
            if spec.group(0) not in tree:
                warnings.append(f"`{spec.group(0)}` does not exist on the default branch")
        else:
            warnings += [f"`{shown(p)}` is named and no commit of the issue changed it" for p in missing]
        if len(warnings) == before:
            if claim or spec or any(among(p, changed) for p in paths):
                passed += 1
            else:
                unchecked += 1
    return passed, unchecked, warnings


# ── item 10: the newest verify report ───────────────────────────────────────────────────────────────────────────────────

CROSS = re.compile(r"(?:codex\b|cross-model)", re.I)
OTHER_SEATS = re.compile(r"requirements|logic|security|regression|devil", re.I)


def only_cross_model_missing(html, gate):
    """Whether everything the report says is missing in the round is the cross-model seat. What cannot be told is no."""
    lines = [(block, rendered.line_text(run)) for block, run, _ in rendered.lines(rendered.parse(html))]
    gaps, on, headings = [], False, 0
    for block, text in lines:
        if rendered.heading_level(block) is not None or block.tag in rendered.HEADINGS:
            on = text.lower().startswith("process gaps")
            headings += on
        elif on:
            gaps.append(text)
    if sum("process gaps" in text.lower() for _, text in lines) != headings or (headings and not gaps):
        return False
    if any(not CROSS.match(g) or OTHER_SEATS.search(g) or quotaseat.stand_in(g) for g in gaps):
        return False
    counts = [m for m in (re.match(r"^(\d+) / (\d+) reviewers completed\b", text) for _, text in lines) if m]
    if len(counts) != 1:
        return False
    absent = bool(gaps) or gate.get("cross_model") in ("not run", "not completed")
    return int(counts[0].group(2)) - int(counts[0].group(1)) in ((0, 1) if absent else (0,))


def reports(case):
    """The trusted verify reports of the issue, on it and on the pull requests its pointers name, oldest first."""
    mine, pointed = case.comments(), []
    for c in mine:
        m = POINTER_RE.match(opening(c.get("body") or ""))
        if m and case.trusted(c) and m.group(1) not in pointed:
            pointed.append(m.group(1))
    pool = list(mine)
    for pr in pointed:
        pool += case.comments_of(case.repo, pr)
    found = {}
    for c in pool:
        line = opening(c.get("body") or "")
        other = re.match(r"^## Verify: #([0-9]+)", line)
        if REPORT_RE.match(line) and not (other and int(other.group(1)) != case.n) and case.trusted(c):
            found[c.get("id")] = c
    return sorted(found.values(), key=lambda c: str(c.get("created_at")))


# ── the twelve items ────────────────────────────────────────────────────────────────────────────────────────────────────

def item_1(case):
    if case.issue().get("state") != "open":
        raise No("the issue is not open")
    body, _ = diagnosis.latest(case.comments(), case.me)
    rc, out, _ = run("bash", "-c", '. "$0" && idd_diagnosis_type "$1"', os.path.join(LIB, "actionability.sh"), body)
    kind = out.strip() if rc == 0 else "unknown"
    if kind in ("none", "unknown"):
        raise No("the type of the issue cannot be read from a trusted Diagnosis")
    if kind == "meeting":
        raise No("the issue is a meeting, and a person settles its decisions")
    rc, out, _ = helper("issue-labels.py", "type-signals", "--repo", case.repo, "--issue", str(case.n))
    if rc != 0 or " DECLARES_MEETING=no " not in f" {' '.join(out.split())} ":
        raise No(f"the Diagnosis says {kind}, and a label or the body says meeting or could not be read")
    return f"type {kind}"


def item_2(case):
    return case.merges()


def item_3(case):
    items, left = case.checklist()
    if left:
        section, (mark, text, _) = left[0]
        raise No(f"{len(left)} item(s) are open or have no reason, the first under {section}: [{mark}] {shown(text)}")
    return f"{len(items)} item(s), none open" if items else "there is no checklist (an older issue)"


def item_4(case):
    found = case.commits()
    if not found:
        raise No(f"no commit references #{case.n}")
    return f"{len(found)} commit(s) reference #{case.n}"


def item_5(case):
    rc, out, err = helper("process-attachments.sh", "verify", str(case.n), "--cwd", case.cwd, "--repo", case.repo)
    if rc != 0:
        raise No(last_line(err))
    if "No manifest" not in out:
        return "as the manifest has them"
    if cloudsession.is_cloud():
        texts = "\n".join(str(t.get("body") or "") for t in [case.issue()] + case.comments())
        p = subprocess.run([sys.executable, "-I", os.path.join(LIB, "attachment_links.py"), "github.com"], input=texts,
                           capture_output=True, text=True)
        if p.returncode != 0 or p.stdout.strip():
            raise No("the issue has attachments, and this container has no manifest of them")
    return "no manifest here: no attachment was handled"


def item_6(case):
    rc, out, err = helper("check-existing-work.sh", "--cwd", case.cwd, "--skip-branches", case.repo, str(case.n))
    try:
        got = json.loads(out)
        errors, evidence = got["errors"], got["issues"][str(case.n)]["evidence"]
    except (ValueError, KeyError, TypeError):
        raise No(f"the open pull requests could not be read: {last_line(err)}") from None
    if any(re.search("--state open|open PR list|gh issue view", e) for e in errors):
        raise No("the open pull requests were not read whole")
    names = [f"#{e.get('pr')}" for e in evidence if e.get("kind") in ("E1", "E2")]
    names += [f"{issueprs.name_of(repo)}#{pr['number']}" for repo, pr in case.pulls("open")]
    if names:
        raise No(f"an open pull request references the issue: {', '.join(dict.fromkeys(names))}")
    return "none references the issue"


def item_7(case):
    found = case.pulls("merged")
    if not found:
        return "no merged pull request names the issue, so there is no content to look for (item 2)"
    case.whole()
    tip, origin = case.tip(), case.places()[-1][0]
    for repo, pr in found:
        name = f"{issueprs.name_of(repo)}#{pr['number']}"
        try:
            case.git("cat-file", "-e", pr["sha"] + "^{commit}")
        except No:
            if repo != origin:   # the same number is another pull request there
                raise No(f"the head of {name} is not in this clone") from None
            with contextlib.suppress(No):
                case.git("fetch", "-q", "--no-tags", "origin", "--", f"refs/pull/{pr['number']}/head")
        rc, out, err = helper("check-merge-completeness.sh", "--repo", case.cwd, "--branch", pr["sha"], "--baseline", tip)
        if rc == 3:
            raise No(f"commits of {name} are not on the default branch: {last_line(out)}")
        if rc != 0:
            raise No(f"whether {name} landed could not be told: {last_line(err)}")
    return f"what {len(found)} merged pull request(s) brought is on the default branch"


def item_8(case):
    def asked(*args):
        _, out, _ = helper("spec-change.py", *args)
        try:
            return json.loads(out)
        except ValueError:
            return {}
    rc, body, _ = helper("spec-change.py", "ic", "--comments", case.write("comments.json", json.dumps(case.comments())))
    if rc != 0:
        raise No("the Implementation Complete could not be looked up")
    path, ref = case.write("ic.md", body), "HEAD"
    if asked("declared", "--file", path).get("form") == "change":
        where = asked("archive-ref", "--cwd", case.cwd)
        if where.get("status") not in ("local", "remote"):
            raise No(f"archive-ref: {shown(where.get('reason') or 'no answer')}")
        ref = where["ref"] if where["status"] == "local" else case.tip()
    got = asked("archived", "--file", path, "--cwd", case.cwd, "--ref", ref)
    if got.get("status") != "pass":
        raise No(shown(got.get("reason") or "spec-change.py gave no answer"))
    return shown(got.get("reason"))


def item_9(case):
    passed, unchecked, warnings = semantic(case)
    if warnings:
        raise No(f"{len(warnings)} warning(s): " + "; ".join(warnings[:3]))
    return f"{passed} passed, 0 warnings, {unchecked} unchecked"


def item_10(case):
    found = reports(case)
    if not found:
        raise No("there is no verify report by a trusted author")
    newest = found[-1]
    html = newest.get("body_html") or ""
    rc, out, _ = helper("verify-gate.py", "--html-file", case.write("report.html", html))
    try:
        gate = json.loads(out)
    except ValueError:
        gate = {"status": "unparseable", "reason": "verify-gate.py gave no answer"}
    where = shown(newest.get("html_url"))
    if gate.get("status") == "unparseable":
        raise No(f"{where} cannot be read: {shown(gate.get('reason'))}")
    if gate.get("verdict") != "PASS" or gate.get("blocking") != 0:
        raise No(f"{where}: {shown(gate.get('reason'))}")
    if gate.get("process_gaps") is not False:
        if not only_cross_model_missing(html, gate):
            raise No(f"{where}: a reviewer other than the cross-model seat is missing, or that cannot be told")
        return f"{where}: PASS; the cross-model seat did not review — write that into ### Verification"
    return f"{where}: PASS"


def item_11(case):
    named, me = case.pulls("merged"), case.me().lower()
    merged = [m for m in named if m[1]["declared"]] or named
    if not merged:
        raise No("no merged pull request names the issue, so there is no merge to look after")
    since = max(pr["merged_at"] for _, pr in merged)

    def others(entries, at, key="created_at"):
        for e in entries:
            when = e.get(key)
            if not isinstance(when, str):
                raise No("a comment has no time")
            if when > at and str((e.get("user") or {}).get("login") or "").lower() != me:
                return shown((e.get("user") or {}).get("login") or "a deleted account")
        return None
    who = others(case.comments(), since)
    if who:
        raise No(f"{who} commented on the issue after the merge")
    for repo, pr in merged:
        n, at = pr["number"], pr["merged_at"]
        what = f"pull request {n}"
        reviews = [r for r in case.listed(repo, f"pulls/{n}/reviews", what) if r.get("submitted_at")]
        who = (others(case.comments_of(repo, n), at) or others(case.listed(repo, f"pulls/{n}/comments", what), at)
               or others(reviews, at, "submitted_at"))
        if who:
            raise No(f"{who} commented on {what} after the merge")
    for e in case.listed(case.repo, f"issues/{case.n}/events", "the events of the issue"):
        if e.get("event") == "reopened" and not str(e.get("created_at") or "9") <= since:
            raise No("the issue was opened again after the merge")
    return f"nothing by anybody else since {since}"


def item_12(case):
    if cloudsession.is_cloud():
        rc, kind, _ = run("bash", "-c", '. "$0"; idd_cloud_hold_kind; idd_cloud_hold_reason', os.path.join(LIB, "cloud-session.sh"))
        kind, _, why = kind.partition("\n")
        if kind != "none":
            raise (No if kind == "show-first" else Security)(f"this session holds its posts ({shown(kind) or 'unreadable'}): {shown(why)}")
    if case.summary is None:
        return "no hold; the summary is not written yet, so its text was not checked"
    rc, _, err = helper("gh-egress.sh", "check", "--body-file", case.summary, "--scrub-attested", case.level)
    if rc != 0:
        first = next((ln for ln in err.splitlines() if "gh-egress" in ln), "")
        raise No(f"gh-egress.sh refuses the summary (exit {rc}): {shown(first)}")
    return "no hold, and the checks find nothing in the summary"


ITEMS = {n: globals()[f"item_{n}"] for n in range(1, 13)}


def main(argv):
    allowed, opts, i = {"--repo", "--issue", "--cwd", "--summary", "--scrub-level", "--accepted"}, {}, 0
    while i < len(argv) and argv[i] in allowed and argv[i] not in opts and i + 1 < len(argv):
        opts[argv[i]] = argv[i + 1]
        i += 2
    accepted, summary = opts.get("--accepted", ""), opts.get("--summary", "")
    ok = (i == len(argv) and {"--repo", "--issue", "--cwd", "--summary"} <= set(opts) and os.path.isdir(opts["--cwd"])
          and re.fullmatch(r"[1-9][0-9]{0,8}", opts["--issue"]) and (summary == "none" or os.path.isfile(summary))
          and opts.get("--scrub-level", "enforce") in ("enforce", "warn", "light")
          and re.fullmatch(r"(?:(?:[1-9]|1[0-2])(?:,(?:[1-9]|1[0-2]))*)?", accepted))
    if ok:
        try:
            gh_rest.split_repo(opts["--repo"])
        except gh_rest.UsageError:
            ok = False
    if not ok:
        print("close-conditions: usage: close-conditions.py --repo R --issue N --cwd DIR --summary FILE|none "
              "[--scrub-level enforce|warn|light] [--accepted 2,7]", file=sys.stderr)
        return 2
    if cloudsession.is_cloud() and os.environ.get("CLAUDE_CODE_SESSION_ATTENDED") != "1" and accepted:
        print("note: nobody attends this cloud session, so --accepted does not count")
        accepted = ""
    accepted = {int(n) for n in accepted.split(",") if n} - set(HARD)
    case = Case(opts["--repo"], int(opts["--issue"]), os.path.abspath(opts["--cwd"]),
                None if summary == "none" else os.path.abspath(summary), opts.get("--scrub-level", "enforce"))
    left, first = [], ""
    with tempfile.TemporaryDirectory(prefix="idd-close-conditions-") as case.scratch:
        for n, item in ITEMS.items():
            may_accept = True
            try:
                word, why = "holds", item(case)
            except Exception as exc:   # whatever could not be read does not hold
                may_accept = not isinstance(exc, Security)
                known = isinstance(exc, (No, issueprs.Unread, gh_rest.GhError, ghread.Stop))
                word, why = "does not hold", " ".join((str(exc) if known else f"it could not be read ({exc.__class__.__name__})").split())
            if word != "holds" and n in accepted and may_accept:
                word = "accepted"
            elif word != "holds":
                left.append(n)
                first = first or f"Close stopped: {STEPS[n]} (item {n}) — {why}"
            print(f"{n} {word} — {why}", flush=True)
    if left:
        print(f"result: {len(left)} of {len(ITEMS)} do not hold: {', '.join(map(str, left))}")
        print(first)
        return 1
    print("result: nothing is left to ask a person" + ("; run it again with the summary before it is posted" if summary == "none" else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
