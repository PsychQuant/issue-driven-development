#!/usr/bin/env python3
"""issue-overlap.py — which issues of one batch name the same files in their Diagnoses (#374).

    issue-overlap.py --repo OWNER/REPO --cwd DIR N N [N …]

Asked when several issues are started together: `/idd-all #A #B` and `idd-implement #A #B`. Two issues that change the
same file are cheaper as one cluster pull request (`idd-implement #A #B --pr`) than as two, of which the second must be
rebased. It only suggests. It changes nothing, on GitHub or in the clone, and no caller regroups issues on its answer
alone. It does not look at other open pull requests: that stays a matter of the pull request's review (#374).

What it reads, per issue: the newest Diagnosis by a trusted author (lib/diagnosis.py, the rule of
latest-diagnosis.py), and in it
  - `### Impact`: the files. A file is named by a path between backticks, or by a path of ASCII letters with a `/` in
    plain text; `{a,b}` is expanded and a `:line` or `#anchor` after it is dropped. What the Diagnosis itself says is
    not changed does not count, and is said: a file struck out, a remark at the file (`x`：不變), and what stands below
    a label that as a whole says "user flow" or "not changed" (LABELS). A sentence that only has such a word is read.
  - `### Conflict Class`: printed with the issue. A class that is not given, or is none of the five of
    references/parallel-orchestration.md, counts as D_diagnose_first and is marked. Only E_verified_close decides
    anything: such an issue has nothing left to implement and is not compared. The resource a class names is free text
    and is not compared.

When two names are one file. Diagnoses shorten paths, so a name is looked up in the files git tracks in DIR:
  - the tracked file of that path, or the only tracked file whose path ends with `/<name>`: that file.
  - several tracked files end that way (`SKILL.md`): it is not known which one is meant. Not compared, and said.
  - none does (a file the issue will add, or one that is gone): said. A name that is the end of exactly one longer such
    name in the batch is that one; else a path with a `/` stands for itself, and a bare name is not compared.
  - a pattern (`skills/*/SKILL.md`) is not compared, and said. `a.py/b.py` is two files when git tracks both, else it is
    not compared, and said. A folder is no file.
Files that nearly every change touches never make a group, a closed list of four, by name in any folder:
CHANGELOG, README (each also with a language or a text extension), plugin.json, marketplace.json.

A group is a chain: #1 and #2 share a file, #2 and #3 share another, so #1 #2 #3 are one group.

Stdout, one line per fact. Text of an issue stands only between backticks, on an indented line, without control
characters; a line that starts in column 0 is this program's own:
    issue #N: files=K class=CLASS [(not given: …)]
    issue #N: not compared: REASON
      no tracked file fits: `name` (compared as written | read as `path`)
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
SAID = ("listed as not changed", "listed under the user flows", "struck out")    # the Diagnosis itself says so
# What a label or a remark says. Each is matched as a whole, never as a word of a sentence.
UNCHANGED = (r"(?:完全|都|皆|均)?(?:不受?影響|不(?:會|用|必|需要?)?(?:修改|改動|改|動|變|碰)|未(?:修改|改動|改|動))到?"
             r"|unchanged|unaffected|not (?:affected|changed|touched|modified)|(?:do(?:es)? not|don't) (?:change|touch|modify)")
NOTE = r"(?:\s*[(（][^()（）]*[)）])?"      # one remark in parentheses
LABELS = [(re.compile(r"(?i)(?:" + words + r")" + NOTE), why) for words, why in (
    (r"(?:" + UNCHANGED + r")(?:的?(?:檔案|東西|部分|範圍|項目|地方))?|(?:unchanged|unaffected|untouched) files?"
     r"|files? (?:unchanged|unaffected|untouched|not (?:affected|changed|touched|modified))", SAID[0]),
    (r"(?:受?影響)?的?\s*(?:使用者|user|工作)?\s*流程(?:的?(?:影響|衝擊))?|影響的?\s*(?:user )?flows?"
     r"|(?:affected )?(?:user )?(?:work)?flows?(?: (?:affected|impact))?", SAID[1]),
    (r"(?:(?:受?影響|要改|修改|改動|新增|刪除|更新)(?:到?的)?)?\s*檔案|(?:要改|修改|改動|新增|刪除|更新|影響)的?(?:部分|範圍)?"
     r"|(?:(?:affected|changed|modified|new|added|deleted) )?files?(?: (?:affected|changed|modified|touched|added|deleted))?"
     r"|changed|modified|added|deleted", ""))]
ITEM = re.compile(r"(?:[-*+]|[0-9]{1,9}[.)]) +(?:\[[ xX]\] +)?")
STRUCK = re.compile(r"~~(?=\S)(.+?)~~")
NEW = "no tracked file fits"
FENCE = re.compile(r"^ {0,3}(`{3,}(?=[^`]*$)|~{3,})(.*)$")
URL = re.compile(r"[A-Za-z][A-Za-z0-9+.-]{0,30}://[^\s`)>]+")
SPAN = re.compile(r"`([^`]+)`")
PART = r"(?:[A-Za-z0-9_.*-]|\{[A-Za-z0-9_.*/,-]+\})+"      # one folder or file of a path in plain text
PLAIN = re.compile(r"(?<![A-Za-z0-9_./{}*-])" + PART + r"(?:/" + PART + r")+")
NAME = r"(?:`[^`]+`|" + PLAIN.pattern + r")"
NAMES = NAME + NOTE + r"(?:\s*(?:[、,，]|和|與|及|and\b)\s*" + NAME + NOTE + r"){0,40}"
# A remark at the file itself: `x`：不變 · `x`（不改） · 不改 `x`，. Not 不改 `x` 的介面: that one is changed.
REMARK = re.compile(r"(?i)" + NAMES + r"\s*(?:[:：|]|[-–—]+)?\s*(?:" + UNCHANGED + r")(?=\s*(?:[、,，;；。.|]|$))"
                    r"|" + NAME + r"\s*[(（]\s*(?:" + UNCHANGED + r")\s*[)）]"
                    r"|(?:" + UNCHANGED + r")\s*" + NAMES + r"(?=\s*(?:[,，;；。.|]|$))")
BRACES = re.compile(r"\{([^{}]*,[^{}]*)\}")
EXTENSION = re.compile(r"\.[A-Za-z][A-Za-z0-9]{0,9}$")
FILE_PART = re.compile(r"[\w@+~-]\.[A-Za-z][A-Za-z0-9]{0,9}$")     # `.github` is a folder, `a.py` is not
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


def label_of(line):
    """(the short text a line begins with, as far as a colon, the edge of a table cell or its end; what follows it),
    without the marker of a list and without emphasis; ("", line) when it begins with no such text."""
    m = re.match(r"([^:：|`]{1,40}?)\s*(?:[:：|](.*))?$", re.sub(r"\*+|__", "", line).strip(" \t|"))
    return (m.group(1).strip(), (m.group(2) or "").strip()) if m else ("", line)


def says(label):
    """Why the files under this label are not read, "" when it announces files that change, None for any other text."""
    return next((why for words, why in LABELS if words.fullmatch(label)), None)


def names_of(line):
    """The texts of one line that may name a file."""
    line = re.sub(r"\{[^{}`]*,[^{}`]*\}", lambda m: re.sub(r"\s+", "", m.group()), line)
    out = []
    for text in SPAN.findall(line) + PLAIN.findall(SPAN.sub(" ", line)):
        several = [t.strip() for t in re.split(r"[,，、;](?![^{}]*\})", text)]
        for one in several if not any(re.search(r"\s", t) for t in several) else ():
            one = re.sub(r"^(?:\.{1,2}/)+", "", re.split(r"[:#]", one, maxsplit=1)[0]).rstrip(".,")
            if one and ("/" in one or "." in one):
                out.append(one)
    return out


def names_in(lines):
    """[(text that may name a file, "" or why the Diagnosis itself says that it is not changed)], in order, once.

    A label holds as Markdown has it: one in an item of a list for the lines indented below that item, one on a line of
    its own (a heading, bold text, text that ends in a colon) for everything up to the next such label or heading."""
    out, why, hold = [], "", None     # hold: the indent of the item whose label holds; -1 a label on a line of its own
    for line in lines:
        line = URL.sub(" ", line.expandtabs(4)).rstrip()
        if not line:
            continue
        out += [(text, SAID[2]) for struck in STRUCK.findall(line) for text in names_of(struck)]
        indent, text = len(line) - len(line.lstrip()), STRUCK.sub(" ", line).strip()
        heading, item, row = re.match(r"#{4,6} ", text), ITEM.match(text), text.startswith("|")
        label, rest = label_of(text[item.end():] if item else text.lstrip("# ") if heading else text)
        told = says(label)
        alone = not item and not row and not rest and label
        here = why if hold is not None and (hold == -1 or indent > hold) else ""
        if row or item and here and told:       # a row speaks for itself; an item below a held label stays below it
            here = here or told or ""
        elif told is not None or heading or (indent == 0 and not item and (
                re.match(r".{1,60}[:：]|(\*\*|__).+\1$", text) if alone else label and rest)):
            here = told or ""
            hold = -1 if heading or alone else indent
            why = here
        elif not here:
            why, hold = "", None
        text = re.sub(r"(?<![/*])\*\*(?![/*])", "", text)     # emphasis, not `p/**/x`
        for remark in ([] if here else REMARK.finditer(text)):
            out += [(name, SAID[0]) for name in names_of(remark.group())]
        out += [(name, here) for name in names_of(text if here else REMARK.sub(" ", text))]
    return list(dict.fromkeys(out))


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
        """(path, ""), or (None, why it is not compared), or (None, None) when the text names no file. NEW as the reason:
        it reads as a file, and no tracked file fits."""
        if "*" in name or "?" in name:
            return None, "a pattern"
        if "/" in name and name in self.paths:
            return name, ""
        fits = [p for p in self.by_name.get(name.rsplit("/", 1)[-1], []) if p == name or p.endswith("/" + name)]
        if len(fits) == 1:
            return fits[0], ""
        if fits:
            return None, f"{len(fits)} files of the clone fit"
        return None, NEW if EXTENSION.search(name) and re.fullmatch(r"[\w./+@~-]+", name) else None

    def several(self, name):
        """`a.py/b.py`, two files in one name: the tracked files it means, or None when it does not read as that."""
        parts = [""]
        for part in name.split("/"):
            parts[-1] += part
            parts += [""] if FILE_PART.search(part) else []
            parts[-1] += "/" if parts[-1] else ""
        if len(parts) < 3 or parts.pop() or self.resolve(name)[1] != NEW:
            return None
        out, folder = [], ""
        for part in parts:
            path = self.resolve(folder + part)[0] or self.resolve(part)[0]
            folder = (path or part).rpartition("/")[0] + "/"
            out.append(path)
        return out


def files_of(lines, tree):
    """(the tracked files an Impact section names, the files it names that git does not track, [(name, why it is not
    compared)], whether it names a file of COMMON)."""
    files, new, unused, common = [], [], [], False
    for text, said in sorted(names_in(lines), key=lambda found: bool(found[1])):    # what does count comes first
        names = expand(text)
        if names is None:
            unused.append((text, said or "too many names in one"))
            continue
        for name in names:
            if COMMON.fullmatch(name.rsplit("/", 1)[-1]):
                common = common or not said
                continue
            parts = tree.several(name)
            if parts and None in parts:
                unused.append((name, said or "reads as several files in one name"))
                continue
            for path, why in [(p, "") for p in parts] if parts else [tree.resolve(name)]:
                if said:
                    if (path or why) and path not in files and name not in new:
                        unused.append((name, said))
                elif path:
                    files.append(path)
                elif why == NEW:
                    new.append(name)
                elif why:
                    unused.append((name, why))
    return list(dict.fromkeys(files)), list(dict.fromkeys(new)), list(dict.fromkeys(unused)), common


def meant(names):
    """{name: path} for the names of a batch that no tracked file fits: a name that is the end of exactly one longer
    one is that one. A name without a folder that is the end of none, or of several, is no path: None."""
    longest = [n for n in names if not any(other.endswith("/" + n) for other in names)]
    out = {}
    for n in names:
        fits = [other for other in longest if other.endswith("/" + n)]
        out[n] = fits[0] if len(fits) == 1 else n if "/" in n else None
    return out


def read_issue(repo, n, tree):
    """(class, note on the class, what files_of returns, None), or with the reason the issue is not compared."""
    nothing = [], [], [], False
    try:
        comments = ghread.gh_paginated(f"repos/{repo}/issues/{n}/comments",
                                       "[.[] | {body, author_association, login: .user.login}]", f"the comments of #{n}")
        body, ignored = diagnosis.latest(comments, ghread.operator_login, ghread.writes_in(repo))
    except ghread.Stop as exc:
        return "", "", nothing, shown(exc)
    if not body:
        return "", "", nothing, "no Diagnosis by a trusted author" + (f" ({ignored} by others not read)" if ignored else "")
    key, note = conflict_class(body)
    if key == "E_verified_close":
        return key, note, nothing, "class E_verified_close: nothing left to implement"
    impact = section(body, "Impact")
    if impact is None:
        return key, note, nothing, "its Diagnosis has no ### Impact section"
    return key, note, files_of(impact, tree), None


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
    read = {n: read_issue(a.repo, n, tree) for n in issues}
    path_of = meant(list(dict.fromkeys(name for _, _, found, _ in read.values() for name in found[1])))
    files = {}
    for n, (key, note, (tracked, new, unused, common), why) in read.items():
        paths = list(dict.fromkeys(tracked + [path_of[name] for name in new if path_of[name]]))
        if paths:
            files[n] = paths
            print(f"issue #{n}: files={len(paths)} class={key}{note}")
        else:
            why = why or ("its Diagnosis names only files that nearly every change touches"
                          if common and not new and all(reason in SAID for _, reason in unused)
                          else "its Diagnosis names no file that can be compared")
            print(f"issue #{n}: not compared: {why}")
        for name in new:
            if path_of[name]:
                read_as = f"read as `{shown(path_of[name])}`" if path_of[name] != name else "compared as written"
                print(f"  {NEW}: `{shown(name)}` ({read_as})")
            else:
                print(f"  not used: `{shown(name)}` (no file of the clone has this name)")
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
