#!/usr/bin/env python3
"""make-cases.py <new folder> <empty repository> (#744) — cases for scripts/port-parity.sh.

They run each subcommand of spec-change. Each repository begins as a copy of the empty one, which the suite makes.
Every case starts from the same text on every machine: repositories have fixed authors and dates. A case that needs
spectra, node or gh has a stand-in in its `bin`, which the test puts first on PATH. No case ends with a traceback of
Python: there the Swift version says the same on one line, so stderr is another one.
"""
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "spec-stage"))
import random_specs

CASES, EMPTY = map(Path, sys.argv[1:])
MARKER = "<!-- idd:comment type=implementation-complete -->\n"
SPEC = """## Purpose

What it is for.

## Requirements

### Requirement: Alpha

It SHALL be so.

#### Scenario: first

- **WHEN** asked

##### Example: one

| a | b |

---
### Requirement: 中文 \x1c

It SHALL be so as well.

No executable check: a reader decides
"""
# In a line with this many blanks a pattern that tries again from each of them would reach the limit of the Swift version.
BLANKS = " " * 6000
TRACE = "<!-- @trace\nsource: idd-7-x\nupdated: 2026-01-01\ncode:\n  - other.py\n-->"


def write(root, files):
    for name, content in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode("utf-8"))


def git(root, *arguments):
    fixed = {f"GIT_{who}_{what}": value for who in ("AUTHOR", "COMMITTER") for what, value in (
        ("NAME", "test"), ("EMAIL", "test@example.test"), ("DATE", "2026-01-01T00:00:00Z"))}
    subprocess.run(["git", "-C", root, *arguments], check=True, stdout=subprocess.DEVNULL, env={**os.environ, **fixed})


def case(name, *arguments, commits=(), files=None, programs=None):
    """A case with these arguments. Each of `commits` is (message, files); `files` come after the last one."""
    root = CASES / name / "files"
    root.mkdir(parents=True)
    (CASES / name / "args").write_bytes(b"".join(os.fsencode(a) + b"\n" for a in arguments))
    if commits:
        shutil.copytree(EMPTY / ".git", root / ".git")
    for message, content in commits:
        write(root, content)
        git(root, "add", "-A")
        git(root, "commit", "-q", "--allow-empty", "-m", message)
    write(root, files or {})
    for program, script in (programs or {}).items():
        write(root / "bin", {program: "#!/bin/sh\n" + script})
        os.chmod(root / "bin" / program, 0o755)
    return root


def comments(*bodies):
    return json.dumps([
        {"id": number, "author_association": "OWNER", "user": {"login": "someone"}, "body": body}
        for number, body in enumerate(bodies, 1)
    ], ensure_ascii=False)


# declared
declared = ("declared", "--file", "ic.md")
case("declared-change", *declared, files={"ic.md": MARKER + "**Spec**: change idd-7-x, idd-7-y\n"})
case("declared-none", *declared, files={"ic.md": MARKER + "a\r\n**Spec**: no behaviour change (b)\r\n"})
case("declared-in-fence", *declared, files={"ic.md": MARKER + "  ```\n**Spec**: change idd-7-x\n"})
case("declared-twice", *declared, files={"ic.md": MARKER + "**Spec**: change a\n**Spec**: no behaviour change\n"})
case("declared-unknown", *declared, files={"ic.md": MARKER + "**Spec**: it's \"new\" \u2028 中\x85\t\x7f\n"})
case("declared-not-utf8", *declared, files={"ic.md": MARKER.encode() + b"**Spec**: change \xff\n"})
case("declared-no-file", *declared)
case("declared-blanks", *declared, files={"ic.md": MARKER + " " * 5_000_000 + "x\n**Spec**: change idd-7-x\n"})
case("declared-surrogate", "declared", "--file", "no\udcff file")

# archived
archived = ("archived", "--file", "ic.md", "--cwd", ".", "--ref", "HEAD")
of_x = {"ic.md": MARKER + "**Spec**: change idd-7-x\n"}
case("archived-yes", *archived, files=of_x, commits=[("a", {"openspec/changes/archive/2026-01-01-idd-7-x/p.md": "x"})])
case("archived-active", *archived, files=of_x, commits=[("a", {"openspec/changes/idd-7-x/p.md": "x"})])
case("archived-no-ref", "archived", "--file", "ic.md", "--cwd", ".", "--ref", "none", files=of_x, commits=[("a", {})])

# links
links = ("links", "--base", "HEAD~1", "--cwd", ".")
changed = SPEC.replace("be so.", "be so now.")
test = {"tests/é \"t\".sh": "# spec-example: cap / one\n"}
case("links-ok", *links, commits=[("a", {"openspec/specs/cap/spec.md": SPEC}), ("b", {"openspec/specs/cap/spec.md": changed, **test})])
case("links-missing", *links, commits=[("a", {"openspec/specs/cap/spec.md": SPEC}), ("b", {"openspec/specs/cap/spec.md": changed})])
case("links-new-and-gone", *links, commits=[
    ("a", {"openspec/specs/cap/spec.md": SPEC}),
    ("b", {"openspec/specs/cap/spec.md": SPEC.replace("Alpha", "Beta"), "openspec/specs/能力/spec.md": SPEC}),
])
traced = SPEC.replace("| a | b |\n", "| a | b |\n\n\n" + TRACE + "\n")
case("links-only-trace", *links, commits=[
    ("a", {"openspec/specs/cap/spec.md": traced}),
    ("b", {"openspec/specs/cap/spec.md": traced.replace("other.py", "é.py").replace("as well.", "as well. \n\n***\n")}),
])
twice = SPEC.replace("| a | b |\n", "| a | b |\n\n#### Scenario: second\n\n- **WHEN** asked again\n\n##### Example: one\n\n| c | d |\n")
case("links-title-twice", *links, commits=[("a", {}), ("b", {"openspec/specs/cap/spec.md": twice, **test})])
wide = {"openspec/specs/cap/spec.md": SPEC.replace("Alpha", f"Al{BLANKS}pha")}
case("links-blanks", *links, commits=[("a", {}), ("b", {**wide, "a.sh": f"# spec-example: cap / one{BLANKS}x\n"})])
case("links-bad-heading", *links, commits=[("a", {}), ("b", {"openspec/specs/cap/spec.md": SPEC + "\n###Requirement x\n"})])
case("links-not-utf8", *links, commits=[("a", {}), ("b", {"openspec/specs/cap/spec.md": SPEC.encode() + b"\xff\n"})])
case("links-no-base", "links", "--base", "none", "--cwd", ".", commits=[("a", {"openspec/specs/cap/spec.md": SPEC})])
case("links-other-directory", *links, commits=[
    ("a", {".spectra.yaml": "spec_dir: docs\n"}), ("b", {"docs/specs/cap/spec.md": SPEC, "a.sh": "x\n"})])

# ic and plan
case("ic-newest", "ic", "--comments", "c.json", files={"c.json": comments("x", MARKER + "**Spec**: 一", MARKER + "**Spec**: 二", "y")})
case("ic-blanks", "ic", "--comments", "c.json", files={"c.json": comments(" " * 12_000_000 + "x", MARKER + "y")})
case("ic-none", "ic", "--comments", "c.json", files={"c.json": comments("x")})
case("ic-not-json", "ic", "--comments", "c.json", files={"c.json": '[{"body": "a}'})
case("ic-not-comments", "ic", "--comments", "c.json", files={"c.json": '{"a": 1}'})
case("ic-operator", "ic", "--comments", "c.json", "--authors", "writers-or-operator", programs={"gh": "echo Someone\n"},
     files={"c.json": comments(MARKER + "x").replace("OWNER", "NONE")})
plan = "## Implementation Plan (Plan tier)\n\n"
case("plan-approved", "plan", "--comments", "c.json", files={"c.json": comments(plan + "**Spec plan**: proposed (change idd-7-x)\n")})
case("plan-other", "plan", "--comments", "c.json", "--spec-change", "idd-7-y",
     files={"c.json": comments(plan + "**Spec plan**: proposed (change idd-7-x)\n")})
case("plan-no-line", "plan", "--comments", "c.json", files={"c.json": comments(plan + "text")})

# archive-ref and link-base: .claude/.idd/local.json is the config of the repository
config = ".claude/.idd/local.json"
split = json.dumps({"spec_archive": {".": {"ref": "local", "branch": "main"}}})
history = [("a", {"a": "1"}), ("b (#14)", {"a": "2"}), ("see o/r#14", {"a": "3"}), ("c", {"a": "4"})]
case("archive-ref-default", "archive-ref", "--cwd", ".", commits=[("a", {})])
case("archive-ref-local", "archive-ref", "--cwd", ".", commits=[("a", {})], files={config: split})
case("archive-ref-key-twice", "archive-ref", "--cwd", ".", commits=[("a", {})],
     files={config: '{"spec_archive": {".": {"ref": "local", "ref": "local", "branch": "main"}}}'})
case("archive-ref-not-json", "archive-ref", "--cwd", ".", commits=[("a", {})], files={config: '{"spec_archive": [1,}'})
case("link-base-local", "link-base", "--cwd", ".", "--issue", "14", commits=history, files={config: split})
case("link-base-none", "link-base", "--cwd", ".", "--issue", "15", commits=history, files={config: split})
case("link-base-bad-issue", "link-base", "--cwd", ".", "--issue", "x", commits=history, files={config: split})

# scrub-authors
meta = "openspec/changes/idd-7-x/.openspec.yaml"
root = case("scrub-authors", "scrub-authors", "--cwd", ".", commits=[("a", {"a": "1"})], files={
    meta: "schema: x\r\ncreated_by: A Name <a@example.test>\r\n", "openspec/changes/é/.openspec.yaml": "archived_by: <a@b>"})
os.chmod(root / meta, 0o640)
case("scrub-authors-blanks", "scrub-authors", "--cwd", ".", commits=[("a", {})], files={
    meta: f"created_by:{BLANKS}A{BLANKS}Name{BLANKS}<a@example.test>{BLANKS}\n"})
case("scrub-authors-not-utf8", "scrub-authors", "--cwd", ".", commits=[("a", {})], files={meta: b"created_by: \xff <a@b>\n"})

# delta-check and archive-settle
delta = "## MODIFIED Requirements\n\n### Requirement: Alpha\n\nIt SHALL be other.\n\n#### Scenario: first\n\n- **WHEN** asked\n"
settle = "## ADDED Requirements\n\n### Requirement: Alpha" + SPEC.split("### Requirement: Alpha")[1].split("---")[0]
validate = {"spectra": 'case "$1" in validate) echo "a line"; exit %d ;; esac\n'}
check = ("delta-check", "--cwd", ".", "--change", "idd-7-x")
for name, text, code in (
    ("ok", delta, 0), ("invalid", delta, 1), ("mismatch", delta.replace("Alpha", "Omega"), 0),
    ("blanks", delta.replace("Alpha", f"Al{BLANKS}pha"), 0),
    ("rename-blanks", f"## RENAMED Requirements{BLANKS}\n\n- FROM: a{BLANKS}b\n- TO:{BLANKS}c{BLANKS}d\n", 0),
    ("rename", "## RENAMED Requirements\n\n- FROM: `### Requirement: Alpha`\n- TO: `### Requirement: Beta`\n", 0),
    ("examples", "## ADDED Requirements\n\n### Requirement: New\n\nIt SHALL.\n\n##### Example:\n\n## Other\n", 0),
):
    case(f"delta-check-{name}", *check, commits=[("a", {"openspec/specs/cap/spec.md": SPEC})],
         files={"openspec/changes/idd-7-x/specs/cap/spec.md": text}, programs={"spectra": validate["spectra"] % code})
case("delta-check-no-spectra", *check, commits=[("a", {})], files={"openspec/changes/idd-7-x/specs/cap/spec.md": delta})
settled = ("archive-settle", "--cwd", ".", "--change", "idd-7-x", "--issue", "7")
archive = "openspec/changes/archive/2026-01-01-idd-7-x/"
start = ("a", {"openspec/specs/cap/spec.md": SPEC, ".gitignore": "x\nopenspec/.vector-search.db*\n"})
case("archive-settle-ok", *settled, commits=[start, ("b (#7)", {"é.py": "1", "a.py": "1"})], files={
    ".gitignore": "x\n", archive + "specs/cap/spec.md": settle, archive + "proposal.md": "x",
    "openspec/specs/cap/spec.md": SPEC + "\n" + TRACE + "\n"})
# HEAD has a trace block of an earlier change on both requirements; the archive left none
earlier = TRACE.replace("idd-7-x", "idd-1-x")
before = SPEC.replace("| a | b |\n", f"| a | b |\n\n\n{earlier}\n") + f"\n{earlier}\n"
beta = "### Requirement: Beta\n\nIt SHALL be new.\n"
three = f"{delta}\n## ADDED Requirements\n\n{beta}\n## RENAMED Requirements\n\n- FROM: ### Requirement: 中文 \x1c\n  TO: ### Requirement: 改名\n"
after = SPEC.split("### Requirement: Alpha")[0] + delta.split("\n\n", 1)[1] + "\n---\n" + SPEC.split("---\n")[1].replace("中文 \x1c", "改名")
case("archive-settle-traces", *settled, commits=[("a", {"openspec/specs/cap/spec.md": before}), ("b (#7)", {"a.py": "1"})],
     files={archive + "specs/cap/spec.md": three, "openspec/specs/cap/spec.md": f"{after}\n---\n{beta}"})
case("archive-settle-no-commit", *settled, commits=[start, ("b", {"a.py": "1"})], files={
    archive + "specs/cap/spec.md": settle, "openspec/specs/cap/spec.md": SPEC + "\n" + TRACE + "\n"})
# an added requirement whose code fence never closes
open_end = f"{beta}\n```\n{TRACE}\n"
case("archive-settle-open-fence", *settled, commits=[start, ("b (#7)", {"a.py": "1"})], files={
    archive + "specs/cap/spec.md": f"## ADDED Requirements\n\n{open_end}", "openspec/specs/cap/spec.md": f"{SPEC}\n---\n{open_end}"})
# a `###` heading in the text; a fence that was open at HEAD; names of files that do and do not break the block (#912, #913)
part, fence = "\n### Part\n\nWhy.\n", "\n```\nx\n"
renamed = "## RENAMED Requirements\n\n- FROM: ### Requirement: Beta\n  TO: ### Requirement: New\n"
changed, old = beta.replace("new", "newer"), f"{SPEC}\n---\n{beta}"
for name, text, head, left in (
    ("heading", f"## MODIFIED Requirements\n\n{changed}{part}", f"{part}\n\n{earlier}\n", f"{changed}{part}"),
    ("heading-own", f"## ADDED Requirements\n\n{beta}{part}", None, f"{beta}{part}\n\n{TRACE}\n"),
    ("fence-closed", f"## MODIFIED Requirements\n\n{beta}{fence}```\n", f"{fence}\n{earlier}\n", f"{beta}{fence}```\n"),
    ("odd-name", renamed, "", f"{beta.replace('Beta', 'New')}\n{TRACE.replace('other.py', 'x\ry.md')}\n"),
    ("broken-name", renamed, "", f"{beta.replace('Beta', 'New')}\n{TRACE.replace('other.py', 'x --> y.md')}\n"),
):
    case(f"archive-settle-{name}", *settled, files={
        archive + "specs/cap/spec.md": text, "openspec/specs/cap/spec.md": f"{SPEC}\n---\n{left}"},
         commits=[("a", {"openspec/specs/cap/spec.md": SPEC if head is None else old + head}), ("b (#7)", {"a.py": "1"})])
case("archive-settle-mismatch", *settled, commits=[start], files={archive + "specs/cap/spec.md": delta})
case("archive-settle-none", *settled, commits=[start])

# specs made at random, with texts that only begin a trace block (#912, #913)
for seed in (1, 2, 3):
    old, new = random_specs.links(seed)
    case(f"links-random-{seed}", *links, commits=[("a", old), ("b", new)])
    old, new = random_specs.settle(seed)
    case(f"archive-settle-random-{seed}", *settled, commits=[("a (#7)", old)], files=new)
    old, new = random_specs.names(seed)
    case(f"archive-settle-names-{seed}", *settled, commits=[("a (#7)", old)], files=new)

# init and preflight
made = (
    'case "$1" in init) mkdir -p openspec/specs .claude/skills/spectra-a; : > openspec/specs/.gitkeep\n'
    'echo x > .claude/skills/spectra-a/SKILL.md; echo "a: 1" > .spectra.yaml; echo guide >> CLAUDE.md ;;\n'
    "instructions) echo text ;; esac\n")
node = {"node": "echo v22.14.0\n", "npm": ":\n"}
case("init", "init", "--cwd", ".", "--issue", "7", commits=[("a", {"CLAUDE.md": "# é\n"})], programs={"spectra": made})
case("init-fails", "init", "--cwd", ".", "--issue", "7", commits=[("a", {})], programs={"spectra": "echo no >&2; exit 3\n"})
ready = {"openspec/specs/.gitkeep": "", ".spectra.yaml": "a: 1\n"}
for name, platform, programs, content in (
    ("ready", "darwin-arm64", {"spectra": made}, ready), ("install", "darwin-arm64", {}, ready),
    ("install-linux", "linux-x64", node, ready), ("old-node", "linux-x64", {**node, "node": "echo v20.1.0\n"}, ready),
    ("platform", "freebsd-x64", node, ready), ("windows", "windows-x64", node, ready),
    ("no-openspec", "darwin-arm64", {"spectra": made}, {}),
):
    case(f"preflight-{name}", "preflight", "--cwd", ".", "--can-write", "yes", "--platform", platform, "--appdir", "it's an app",
         commits=[("a", content)], programs={"spectra": "exit 1\n", **programs} if name == "ready" else programs)

# open-change and tasks
lists = 'case "$1 $2" in "list --json") echo \'{"changes": [%s]}\' ;; "list --parked") echo \'{"parked": [%s]}\' ;; *) exit 5 ;; esac\n'
one, other = '{"name": "idd-7-x"}', '{"name": "idd-70-x"}'
for name, active, parked in (("active", one, other), ("parked", other, one), ("none", other, ""), ("not-json", "}", "")):
    case(f"open-change-{name}", "open-change", "--cwd", ".", "--issue", "7", commits=[("a", {})],
         programs={"spectra": lists % (active, parked)})
tasks = "- [ ] 1.1 do\n- [x] é \n* [~] c\n\n- [ ]\n"
case("tasks", "tasks", "--cwd", ".", "--change", "idd-7-x", commits=[("a", {})],
     files={"openspec/changes/idd-7-x/tasks.md": tasks}, programs={"spectra": lists % (one, "")})
case("tasks-blanks", "tasks", "--cwd", ".", "--change", "idd-7-x", commits=[("a", {})],
     files={"openspec/changes/idd-7-x/tasks.md": f"- [ ] a{BLANKS}x\n- [ ]{BLANKS}\n"}, programs={"spectra": lists % (one, "")})
case("tasks-cannot-unpark", "tasks", "--cwd", ".", "--change", "idd-7-x", commits=[("a", {})],
     programs={"spectra": lists % ("", one)})

# called in a wrong way
case("usage-nothing")
case("usage-unknown", "nope")
case("usage-help", "--help")
case("usage-empty", "")
for command in ("declared", "archived", "links", "ic", "plan", "preflight", "init", "archive-ref", "link-base",
                "scrub-authors", "open-change", "tasks", "delta-check", "archive-settle"):
    case(f"usage-{command}-no-option", command)
    case(f"usage-{command}-unknown", command, "--no\udcff", "é")
    case(f"usage-{command}-no-value", command, "--cwd")
