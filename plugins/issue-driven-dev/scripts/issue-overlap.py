#!/usr/bin/env python3
"""issue-overlap.py — which issues of one batch name the same files in their Diagnoses (#374).

    issue-overlap.py --repo OWNER/REPO --cwd DIR N N [N …]

Asked when several issues are started together: `/idd-all #A #B` and `idd-implement #A #B`. Two issues that change the
same file are cheaper as one cluster pull request (`idd-implement #A #B --pr`) than as two, of which the second must be
rebased. It only suggests. It changes nothing, on GitHub or in the clone, and no caller regroups issues on its answer
alone. It does not look at other open pull requests: that stays a matter of the pull request's review (#374).

What it reads, per issue: the newest Diagnosis by a trusted author (lib/diagnosis.py, the rule of
latest-diagnosis.py), and in it
  - `### Impact`: the files. A file is named by a path between backticks, or by a path with a `/` in plain text; `{a,b}`
    is expanded and a `:line` or `#anchor` after it is dropped. An item of the list whose label speaks of flows, or of
    what is not affected or not changed, is not read (NOT_FILES below).
  - `### Conflict Class`: printed with the issue. A class that is not given, or is none of the five of
    references/parallel-orchestration.md, counts as D_diagnose_first and is marked. Only E_verified_close decides
    anything: such an issue has nothing left to implement and is not compared. The resource a class names is free text
    and is not compared.

When two names are one file. Diagnoses shorten paths, so a name is looked up in the files git tracks in DIR:
  - the tracked file of that path, or the only tracked file whose path ends with `/<name>`: that file.
  - several tracked files end that way (`SKILL.md`): it is not known which one is meant. Not compared, and said.
  - none does: a path with a `/` and an extension stands for itself (a file the issue will add); any other name with an
    extension, and a pattern (`skills/*/SKILL.md`), is not compared, and said. A folder is no file.
Files that nearly every change touches never make a group, a closed list of four, by name in any folder:
CHANGELOG, README (each also with a language or a text extension), plugin.json, marketplace.json.

A group is a chain: #1 and #2 share a file, #2 and #3 share another, so #1 #2 #3 are one group.

Stdout, one line per fact. Text of an issue stands only between backticks, on an indented line, without control
characters; a line that starts in column 0 is this program's own:
    issue #N: files=K class=CLASS [(not given: …)]
    issue #N: not compared: REASON
      not used: `name` (why)
    overlap: #A #B -> idd-implement #A #B --pr
      shared: `path` (#A #B)
    result: G group(s); K of M issues compared
Exit: 0 the answer is printed, also when an issue could not be compared (its line says so) · 1 the files of DIR could
not be listed, so nothing was compared · 2 usage. A caller goes on after any of them: this is advice, not a gate.
"""

import argparse
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
import diagnosis  # noqa: E402
import ghread  # noqa: E402

CLASSES = ("A_parallel_safe", "B_resource_serialize", "C_shared_module_coord", "D_diagnose_first", "E_verified_close")
COMMON = re.compile(r"(?i)(?:(?:CHANGELOG|README)(?:[._-][A-Za-z]{2}(?:[_-][A-Za-z]{2,4})?)?(?:\.(?:md|markdown|txt|rst))?"
                    r"|plugin\.json|marketplace\.json)")
NOT_FILES = re.compile(r"(?i)流程|不影響|不受影響|不改|不動|不變|\bflows?\b|\bunchanged\b|\bunaffected\b"
                       r"|\bnot (?:affected|changed|touched)\b")
FENCE = re.compile(r"^ {0,3}(`{3,}(?=[^`]*$)|~{3,})(.*)$")
URL = re.compile(r"[A-Za-z][A-Za-z0-9+.-]*://[^\s`)>]+")
SPAN = re.compile(r"`([^`]+)`")
PLAIN = re.compile(r"(?<![\w./{},*-])[A-Za-z0-9_.{},*-]+(?:/[A-Za-z0-9_.{},*-]+)+")
BRACES = re.compile(r"\{([^{}]*,[^{}]*)\}")
EXTENSION = re.compile(r"\.[A-Za-z][A-Za-z0-9]{0,9}$")
MAX_NAMES = 64      # what one `{a,b}` name may expand to; a longer one is not compared


def shown(text, limit=160):
    """Text of an issue, a file name or a tool's message as one printable line without backticks."""
    text = "".join(ch if ch.isprintable() and ch != "`" else "?" for ch in str(text)).strip()
    return text if len(text) <= limit else text[:limit - 3] + "..."


def nums(numbers):
    return " ".join(f"#{n}" for n in numbers)


def section(body, heading):
    """The lines under the first `### <heading>` outside a code block, up to the next heading of level 1 to 3; None
    when there is no such heading. Lines of a code block are left out (a fence is read as CommonMark has it)."""
    start = re.compile(r"^ {0,3}### +" + re.escape(heading) + r"(?!\w)")
    out, fence = None, ""
    for line in body.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        mark = FENCE.match(line)
        if fence:
            if mark and mark.group(1)[0] == fence[0] and len(mark.group(1)) >= len(fence) and not mark.group(2).strip():
                fence = ""
            continue
        if mark:
            fence = mark.group(1)
        elif out is None:
            out = [] if start.match(line) else None
        elif re.match(r"^ {0,3}#{1,3} ", line):
            break
        else:
            out.append(line)
    return out


def conflict_class(body):
    """(class, note): the class a consumer uses, and "" or why it is not the Diagnosis's own word."""
    lines = [ln.strip(" \t*_`-") for ln in section(body, "Conflict Class") or [] if ln.strip()]
    for key in CLASSES:
        if lines and re.match(re.escape(key) + r"(?!\w)", lines[0]):
            return key, ""
    return "D_diagnose_first", " (not given: none of the five classes)" if lines else " (not given)"


def expand(name):
    """The names of `a/{b,c}/d`; None when there are more than MAX_NAMES."""
    names = [name]
    while True:
        for i, one in enumerate(names):
            m = BRACES.search(one)
            if m:
                names[i:i + 1] = [one[:m.start()] + part.strip() + one[m.end():] for part in m.group(1).split(",")]
                break
        else:
            return names
        if len(names) > MAX_NAMES:
            return None


def names_in(lines):
    """Every text of the Impact section that may name a file, in order, once."""
    out, skip = [], False
    for line in lines:
        if line[:1].strip():        # a line that is not indented: its label holds for the indented lines below it
            skip = bool(NOT_FILES.search(re.split(r"[:：`]", line, maxsplit=1)[0]))
        if skip:
            continue
        line = URL.sub(" ", line)
        for text in SPAN.findall(line) + PLAIN.findall(SPAN.sub(" ", line)):
            text = re.split(r"[:#]", text.strip(), maxsplit=1)[0]
            text = re.sub(r"^(?:\.{1,2}/)+", "", text)
            if text and not re.search(r"\s", text) and ("/" in text or "." in text) and text not in out:
                out.append(text)
    return out


class Tree:
    """The files git tracks in the clone, and which one a shortened path means."""

    def __init__(self, cwd):
        paths = [p for p in ghread.git(cwd, "ls-files", "-z", "--full-name", "--", ":/").split("\0") if p]
        if not paths:
            raise ghread.Stop("git tracks no file there")
        self.paths, self.by_name = set(paths), {}
        for p in paths:
            self.by_name.setdefault(p.rsplit("/", 1)[-1], []).append(p)

    def resolve(self, name):
        """(path, ""), or (None, why it is not compared), or (None, None) when the text names no file."""
        if "*" in name or "?" in name:
            return None, "a pattern"
        if "/" in name and name in self.paths:
            return name, ""
        fits = [p for p in self.by_name.get(name.rsplit("/", 1)[-1], []) if p == name or p.endswith("/" + name)]
        if len(fits) == 1:
            return fits[0], ""
        if fits:
            return None, f"{len(fits)} files of the clone fit"
        if not EXTENSION.search(name) or not re.fullmatch(r"[\w./+@~-]+", name):
            return None, None
        return (name, "") if "/" in name else (None, "no file of the clone has this name")


def files_of(lines, tree):
    """(the files an Impact section names, [(name, why it is not compared)], whether it names a file of COMMON)."""
    files, unused, common = [], [], False
    for text in names_in(lines):
        names = expand(text)
        if names is None:
            unused.append((text, "too many names in one"))
            continue
        for name in names:
            if COMMON.fullmatch(name.rsplit("/", 1)[-1]):
                common = True
                continue
            path, why = tree.resolve(name)
            if path and path not in files:
                files.append(path)
            elif why:
                unused.append((name, why))
    return files, unused, common


def read_issue(repo, n, tree):
    """(files, names not used, class, note on the class, None), or the same with the reason the issue is not compared."""
    try:
        comments = ghread.gh_paginated(f"repos/{repo}/issues/{n}/comments",
                                       "[.[] | {body, author_association, login: .user.login}]", f"the comments of #{n}")
    except ghread.Stop as exc:
        return [], [], "", "", shown(exc)
    body, ignored = diagnosis.latest(comments, ghread.operator_login)
    if not body:
        return [], [], "", "", "no Diagnosis by a trusted author" + (f" ({ignored} by others not read)" if ignored else "")
    key, note = conflict_class(body)
    if key == "E_verified_close":
        return [], [], key, note, "class E_verified_close: nothing left to implement"
    impact = section(body, "Impact")
    if impact is None:
        return [], [], key, note, "its Diagnosis has no ### Impact section"
    files, unused, common = files_of(impact, tree)
    why = None if files else ("its Diagnosis names only files that nearly every change touches" if common and not unused
                              else "its Diagnosis names no file that can be compared")
    return files, unused, key, note, why


def groups_of(files):
    """[(issues, [(path, issues that name it)])] for the issues chained by a shared file, in the order given.
    `files` is {issue: [path, …]}."""
    by_path = {}
    for n, paths in files.items():
        for p in paths:
            by_path.setdefault(p, []).append(n)
    shared = [(p, ns) for p, ns in by_path.items() if len(ns) > 1]
    group = {n: {n} for n in files}
    for _, ns in shared:
        joined = set().union(*(group[n] for n in ns))
        for n in joined:
            group[n] = joined
    out, done = [], set()
    for n in files:
        if n not in done and len(group[n]) > 1:
            done |= group[n]
            out.append(([m for m in files if m in group[n]], [(p, ns) for p, ns in shared if ns[0] in group[n]]))
    return out


def main(argv):
    ap = argparse.ArgumentParser(prog="issue-overlap.py", usage="issue-overlap.py --repo OWNER/REPO --cwd DIR N N [N ...]")
    ap.add_argument("--repo", required=True)
    ap.add_argument("--cwd", required=True)
    ap.add_argument("issues", nargs="+")
    a = ap.parse_args(argv)
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]*/[A-Za-z0-9._-]+", a.repo) or a.repo.split("/")[1] in (".", ".."):
        ap.error("--repo is not OWNER/REPO")
    if not all(re.fullmatch(r"[1-9][0-9]{0,9}", n) for n in a.issues):
        ap.error("an issue is given by its number: digits only, no #")
    issues = list(dict.fromkeys(a.issues))
    if len(issues) < 2:
        ap.error("two or more different issues are needed")
    try:
        tree = Tree(a.cwd)
    except ghread.Stop as exc:
        print(f"issue-overlap: nothing was compared: {shown(exc)}", file=sys.stderr)
        return 1
    files = {}
    for n in issues:
        found, unused, key, note, why = read_issue(a.repo, n, tree)
        if why:
            print(f"issue #{n}: not compared: {why}")
        else:
            files[n] = found
            print(f"issue #{n}: files={len(found)} class={key}{note}")
        for name, reason in unused:
            print(f"  not used: `{shown(name)}` ({reason})")
    groups = groups_of(files)
    for members, shared in groups:
        print(f"overlap: {nums(members)} -> idd-implement {nums(members)} --pr")
        for path, ns in shared:
            print(f"  shared: `{shown(path)}` ({nums(ns)})")
    print(f"result: {len(groups)} group(s); {len(files)} of {len(issues)} issues compared")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")
    sys.stderr.reconfigure(errors="backslashreplace")
    sys.exit(main(sys.argv[1:]))
