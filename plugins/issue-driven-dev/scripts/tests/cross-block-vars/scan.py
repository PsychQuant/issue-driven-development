#!/usr/bin/env python3
"""Find bash blocks in a SKILL.md that read a variable the block did not set (#414).

Each Bash tool call is a new shell: only the working directory survives. A fenced
bash block that reads `$NUMBER` set by an earlier block therefore reads an empty
string when the block is run as written. This scan reports every such read.

A read counts when, inside ONE fenced block labelled bash (`sh` and `shell` are the
same), the name is read before the block assigns it (or the block never assigns it).
Counted the same way:
- a function that only another block defines, as `name()`;
- an argument of the shell (`$@`, `$1`, …) outside a function;
- the reads of a fence without a language that holds shell, and one more for the
  label that is missing;
- a tool call in a bash block (`Skill(`, `AskUserQuestion(`, …), as one: Bash cannot
  run the block, label it `text`.
The lexer, what it takes for an assignment, and its limits: scripts/lib/skillblocks.py.

Usage:
  scan.py scan  <skills-dir>             JSON report, every skill
  scan.py check <skills-dir> <limits>    table + verdict; exit 1 when a skill is over its limit
  scan.py file  <SKILL.md>               JSON report for one file
Exit 2: a file or directory could not be read (never reported as "no reads").
"""
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "lib"))
import skillblocks  # noqa: E402


def scan_text(text, plugin):
    """plugin: the folder `${CLAUDE_PLUGIN_ROOT}` stands for, to read the files a block sources."""
    rep = {"blocks": 0, "pseudo": [], "unlabelled": [], "violations": [], "pairs": 0}
    found = [(line, lang, body) for line, lang, body in skillblocks.fences(text)
             if skillblocks.is_bash(lang) or (not lang and skillblocks.shell_like(body))]
    calls = skillblocks.lost_calls([body for _, _, body in found], plugin)
    for (line, lang, body), lost in zip(found, calls):
        names = skillblocks.unset_reads(body) + [name + "()" for name in lost]
        rep["pairs"] += len(names)
        if lang:
            rep["blocks"] += 1
        else:
            rep["unlabelled"].append(line)
            rep["pairs"] += 1
        if lang and skillblocks.tool_call(body):
            rep["pseudo"].append({"line": line, "vars": names})
            rep["pairs"] += 1
        elif names:
            rep["violations"].append({"line": line, "vars": names})
    return rep


def read_file(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except (OSError, UnicodeDecodeError) as e:
        sys.stderr.write("scan: cannot read %s: %s\n" % (path, e))
        sys.exit(2)


def scan_file(path):
    # <plugin>/skills/<name>/SKILL.md
    return scan_text(read_file(path), os.path.join(os.path.dirname(os.path.abspath(path)), "..", ".."))


def scan_dir(skills_dir):
    try:
        names = sorted(d for d in os.listdir(skills_dir)
                       if os.path.isfile(os.path.join(skills_dir, d, "SKILL.md")))
    except OSError as e:
        sys.stderr.write("scan: cannot read %s: %s\n" % (skills_dir, e))
        sys.exit(2)
    if not names:
        sys.stderr.write("scan: no SKILL.md under %s\n" % skills_dir)
        sys.exit(2)
    out = {}
    for name in names:
        out[name] = scan_file(os.path.join(skills_dir, name, "SKILL.md"))
    return out


def read_limits(path):
    limits = {}
    for raw in read_file(path).split("\n"):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) != 2 or not parts[1].isdigit():
            sys.stderr.write("scan: bad line in %s: %r\n" % (path, raw))
            sys.exit(2)
        limits[parts[0]] = int(parts[1])
    return limits


def check(skills_dir, limits_path):
    rep, limits = scan_dir(skills_dir), read_limits(limits_path)
    bad = []
    for name, r in rep.items():
        if name not in limits:
            bad.append(name)
            print("FAIL    %-16s has no line in the limits file (a new skill starts at 0)" % name)
            continue
        lim = limits[name]
        if r["pairs"] > lim:
            bad.append(name)
            print("FAIL    %-16s blocks=%d reads=%d limit=%d" % (name, r["blocks"], r["pairs"], lim))
            for v in r["violations"]:
                print("          line %d: %s" % (v["line"], " ".join(v["vars"])))
        elif r["pairs"] < lim:
            print("LOWER   %-16s blocks=%d reads=%d limit=%d (lower the limit to %d)"
                  % (name, r["blocks"], r["pairs"], lim, r["pairs"]))
        else:
            print("OK      %-16s blocks=%d reads=%d limit=%d" % (name, r["blocks"], r["pairs"], lim))
        for p in r["pseudo"]:
            print("          line %d: a tool call in a bash block: label it text (reads: %s)"
                  % (p["line"], " ".join(p["vars"]) or "none"))
        for line in r["unlabelled"]:
            print("          line %d: shell in a fence without a language: give it one" % line)
    for name in sorted(set(limits) - set(rep)):
        bad.append(name)
        print("FAIL    %-16s is in the limits file but has no SKILL.md" % name)
    if bad:
        print("VERDICT: over: a bash block reads a variable it did not set. Each Bash call is a new shell;")
        print("         put the value in the block as a single-quoted literal, or resolve it again in the block.")
        return 1
    print("VERDICT: within limits")
    return 0


def main(argv):
    if len(argv) == 3 and argv[1] == "scan":
        json.dump(scan_dir(argv[2]), sys.stdout, indent=1, sort_keys=True)
        print()
        return 0
    if len(argv) == 3 and argv[1] == "file":
        json.dump(scan_file(argv[2]), sys.stdout, indent=1, sort_keys=True)
        print()
        return 0
    if len(argv) == 4 and argv[1] == "check":
        return check(argv[2], argv[3])
    sys.stderr.write("usage: scan.py scan <skills-dir> | check <skills-dir> <limits> | file <SKILL.md>\n")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
