#!/usr/bin/env python3
"""Find bash blocks in a SKILL.md that read a variable the block did not set (#414).

Each Bash tool call is a new shell: only the working directory survives. A fenced
bash block that reads `$NUMBER` set by an earlier block therefore reads an empty
string when the block is run as written. This scan reports every such read.

A read counts when, inside ONE fenced ```bash block, the name is read before the
block assigns it (or the block never assigns it). What the scan treats as an
assignment: `NAME=`, `NAME+=`, `local/declare/typeset/export/readonly NAME`,
`for NAME in`, `read … NAME`, `printf -v NAME`, `getopts … NAME`,
`mapfile/readarray … NAME`, and `NAME=`, `NAME++`, `NAME op=` inside `(( ))`.
Not a read: text in single quotes, the body of a here-document whose delimiter is
quoted, comments, `\\$NAME`.

Known limits (the scan is text order, not control flow): a function body that
reads a name the block assigns further down is reported; an assignment inside a
branch that did not run is trusted; `eval` and `source` are not followed; a `)`
of a `case` pattern inside `$( … )` ends that substitution early. The positional
parameters (`$*`, `$@`, `${1}`) are empty in a new shell too, and are not reported.
A block with a tool call at the start of a line (`Skill(`, `AskUserQuestion(`, …)
is pseudo-code: it is listed, with what it reads, and not counted.

Usage:
  scan.py scan  <skills-dir>             JSON report, every skill
  scan.py check <skills-dir> <limits>    table + verdict; exit 1 when a skill is over its limit
  scan.py file  <SKILL.md>               JSON report for one file
Exit 2: a file or directory could not be read (never reported as "no reads").
"""
import json
import os
import re
import sys

# Skills the check lists but does not judge. Closed list; a name is here only
# while another branch is rewriting that file, and comes out when it has merged.
EXEMPT = {
    "idd-all": "being rewritten on another branch of this batch",
    "idd-issue": "being rewritten on another branch of this batch",
    "idd-list": "being rewritten on another branch of this batch",
    "idd-update": "being rewritten on another branch of this batch",
    "idd-verify": "being rewritten on another branch of this batch",
}

# Names the environment supplies. GITHUB_REPO must never be added: no shell sets
# it, a skill resolves it in one block and later blocks read it empty (#351 B2).
ENV_NAMES = {
    # the harness and POSIX
    "CLAUDE_PLUGIN_ROOT", "CLAUDE_PROJECT_DIR", "HOME", "PATH", "PWD", "OLDPWD", "TMPDIR",
    "USER", "SHELL", "LANG", "LC_ALL", "TERM",
    # set by the shell itself
    "PPID", "RANDOM", "SECONDS", "LINENO", "IFS", "REPLY", "OPTARG", "OPTIND",
    "BASH_SOURCE", "BASH_VERSION", "ZSH_VERSION", "FUNCNAME", "PIPESTATUS", "EUID", "UID",
    # replaced with the skill's arguments when Claude Code loads the skill
    "ARGUMENTS",
}
ENV_PREFIXES = ("IDD_", "CLAUDE_CODE_")

# A block that carries a tool call is pseudo-code: Bash cannot run it as written.
PSEUDO_RE = re.compile(
    r"^\s*(?:Skill|AskUserQuestion|TaskCreate|TaskUpdate|TaskList|TaskGet|Agent|Task|Workflow)\(", re.M)

NAME = r"[A-Za-z_][A-Za-z0-9_]*"
NAME_RE = re.compile(NAME)
ASSIGN_RE = re.compile(r"(" + NAME + r")(?:\[[^\]\n]*\])?\+?=")
DECL_RE = re.compile(r"(?:local|declare|typeset|export|readonly)(?=[ \t])")
FOR_RE = re.compile(r"(?:for|select)[ \t]+(" + NAME + r")(?=[ \t]+in\b|[ \t]*;|[ \t]*\n)")
READ_RE = re.compile(r"(?:read|mapfile|readarray|getopts)(?=[ \t])")
PRINTF_V_RE = re.compile(r"printf[ \t]+-v[ \t]+(" + NAME + r")")
HEREDOC_RE = re.compile(r"<<(-?)[ \t]*(?:'([^'\n]+)'|\"([^\"\n]+)\"|\\(\w+)|([A-Za-z_][\w-]*))")
WORD_BREAK = " \t\n;&|"


def is_env(name):
    return name in ENV_NAMES or name.startswith(ENV_PREFIXES)


def lex(src, heredoc=False):
    """Return (reads, assigns): lists of (position, name). An assignment's position is
    where it takes effect (the end of its word), so `X=${X:-d}` reads X first.
    heredoc=True: src is the body of an unquoted here-document (it expands like a
    double-quoted string in which `"` is an ordinary character)."""
    reads, assigns, pending, heredocs = [], [], [], []
    stack = ["hd"] if heredoc else []   # 'dq' | 'hd' | ['cs', depth] | 'bt' | 'br' | ['ar', depth]
    n, i = len(src), 0
    word_start, decl = True, False
    # PR #854 review. An assignment inside $( … ) or ` … ` ends with that subshell (scopes: the assignments of each open
    # one, by index), and NAME=value before a command name is that command's only (cmd: [command name seen, the
    # assignments made before it in this simple command]; saved: the state of the enclosing command of a subshell).
    scopes, cmd, saved = [], [False, []], []

    def add_assign(pos, name):
        assigns.append((pos, name))
        if scopes:
            scopes[-1].append(len(assigns) - 1)
        return len(assigns) - 1

    def new_command():
        cmd[0], cmd[1] = False, []

    def enter_sub():
        scopes.append([])
        saved.append((cmd[0], cmd[1]))
        new_command()

    def leave_sub(pos):
        for k in scopes.pop() if scopes else []:
            if assigns[k] is not None:
                assigns[k] = (assigns[k][0], assigns[k][1], pos)
        cmd[0], cmd[1] = saved.pop() if saved else (False, [])

    def top():
        if not stack:
            return "code"
        t = stack[-1]
        if isinstance(t, list):
            return "code" if t[0] == "cs" else "ar"
        return "code" if t == "bt" else t

    def flush(pos):
        keep = []
        for name, depth in pending:
            if depth >= len(stack):
                k = add_assign(pos, name)
                if not cmd[0]:
                    cmd[1].append(k)
            else:
                keep.append((name, depth))
        pending[:] = keep

    def dollar(i):
        """src[i] == '$'. Record a read / push a context; return the next index."""
        if src.startswith("$((", i):
            stack.append(["ar", 0])
            return i + 3
        if src.startswith("$(", i):
            stack.append(["cs", 0])
            enter_sub()
            return i + 2
        if src.startswith("${", i):
            j = i + 2
            if j < n and src[j] in "#!":
                j += 1
            m = NAME_RE.match(src, j)
            if m:
                reads.append((i, m.group(0)))
                j = m.end()
            stack.append("br")
            return j
        m = NAME_RE.match(src, i + 1)
        if m:
            reads.append((i, m.group(0)))
            return m.end()
        return i + 1

    while i < n:
        c = src[i]
        ctx = top()
        if c == "\\":
            i += 2
            word_start = False
            continue
        if ctx in ("dq", "hd"):
            if c == '"' and ctx == "dq":
                stack.pop()
                i += 1
            elif c == "$":
                i = dollar(i)
                if stack and isinstance(stack[-1], list) and stack[-1][0] == "cs" and src[i - 1] == "(":
                    word_start = True   # a command starts inside the $( … ), as it does at the top level
            elif c == "`":
                stack.append("bt")
                enter_sub()
                i += 1
                word_start = True
            else:
                i += 1
            continue
        if ctx == "br":
            if c == "}":
                stack.pop()
                i += 1
            elif c == "$":
                i = dollar(i)
            elif c == '"':
                stack.append("dq")
                i += 1
            else:
                i += 1
            continue
        if ctx == "ar":
            fr = stack[-1]
            if c == "(":
                fr[1] += 1
                i += 1
            elif c == ")":
                if fr[1] == 0:
                    stack.pop()
                    i += 2 if src.startswith("))", i) else 1
                    word_start = False
                else:
                    fr[1] -= 1
                    i += 1
            elif c == "$":
                i = dollar(i)
            elif c == '"':
                stack.append("dq")
                i += 1
            elif (c.isalpha() or c == "_") and not (i > 0 and (src[i - 1].isalnum() or src[i - 1] == "_")):
                m = NAME_RE.match(src, i)
                name, j = m.group(0), m.end()
                rest = src[j:j + 4].lstrip(" \t")
                if rest.startswith("=") and not rest.startswith("=="):
                    add_assign(j, name)
                elif rest[:2] in ("++", "--") or re.match(r"(?:[-+*/%&|^]|<<|>>)=", rest):
                    reads.append((i, name))
                    add_assign(j, name)
                else:
                    reads.append((i, name))
                i = j
            else:
                i += 1
            continue
        # ── code context: top level, $( … ), ` … ` ──
        if c == "\n":
            flush(i)
            decl = False
            new_command()
            i += 1
            word_start = True
            while heredocs:
                dash, tag, quoted = heredocs.pop(0)
                start = i
                while i < n:
                    e = src.find("\n", i)
                    e = n if e < 0 else e
                    line = src[i:e]
                    i = min(e + 1, n)
                    if (line.lstrip("\t") if dash else line) == tag:
                        break
                if not quoted:
                    # the body expands like a double-quoted string; a `$( … )` in it is code again
                    r2, a2 = lex(src[start:i], heredoc=True)
                    reads.extend((start + p, nm) for p, nm in r2)
                    for a in a2:
                        if len(a) == 3:   # it ended with a subshell of the here-document
                            assigns.append((start + a[0], a[1], start + a[2]))
                        else:
                            add_assign(start + a[0], a[1])
            continue
        if c in " \t;&|":
            flush(i)
            if c in ";&|":
                decl = False
                new_command()
            i += 1
            word_start = True
            continue
        if word_start and not cmd[0] and c not in "<>(){}!#" and not c.isdigit() and not ASSIGN_RE.match(src, i):
            cmd[0] = True   # the command name: an assignment before it was the command's, not the block's
            for k in cmd[1]:
                assigns[k] = None
            cmd[1] = []
        if c == "'":
            e = src.find("'", i + 1)
            i = n if e < 0 else e + 1
            word_start = False
            continue
        if c == '"':
            stack.append("dq")
            i += 1
            word_start = False
            continue
        if c == "#" and word_start:
            e = src.find("\n", i)
            i = n if e < 0 else e
            continue
        if c == "`":
            if stack and stack[-1] == "bt":
                flush(i)
                stack.pop()
                leave_sub(i)
                word_start = False
            else:
                stack.append("bt")
                enter_sub()
                word_start = True
            i += 1
            continue
        if c == "$":
            if src.startswith("$'", i):
                j = i + 2
                while j < n and src[j] != "'":
                    j += 2 if src[j] == "\\" else 1
                i = j + 1
            else:
                i = dollar(i)
                if stack and isinstance(stack[-1], list) and stack[-1][0] == "cs" and src[i - 1] == "(":
                    word_start = True
                    continue
            word_start = False
            continue
        if c == "(":
            if word_start and src.startswith("((", i):
                stack.append(["ar", 0])
                i += 2
                continue
            if stack and isinstance(stack[-1], list):
                stack[-1][1] += 1
            i += 1
            word_start = True
            continue
        if c == ")":
            flush(i)
            if stack and isinstance(stack[-1], list):
                if stack[-1][1] == 0:
                    stack.pop()
                    leave_sub(i)
                else:
                    stack[-1][1] -= 1
            i += 1
            word_start = False
            continue
        if c == "<" and src.startswith("<<<", i):     # a here-string, not a here-document
            i += 3
            word_start = True
            continue
        if c == "<" and src.startswith("<<", i):
            m = HEREDOC_RE.match(src, i)
            if m:
                tag = m.group(2) or m.group(3) or m.group(4) or m.group(5)
                heredocs.append((bool(m.group(1)), tag, m.group(5) is None))
                i = m.end()
                word_start = False
                continue
        if word_start:
            m = ASSIGN_RE.match(src, i)
            if m:
                pending.append((m.group(1), len(stack)))
                i = m.end()
                word_start = False
                continue
            if DECL_RE.match(src, i):
                decl = True
            elif decl:
                m = NAME_RE.match(src, i)
                if m and (m.end() == n or src[m.end()] in WORD_BREAK + ")"):
                    add_assign(m.end(), m.group(0))
            m = FOR_RE.match(src, i)
            if m:
                add_assign(m.end(), m.group(1))
            m = PRINTF_V_RE.match(src, i)
            if m:
                add_assign(m.end(), m.group(1))
            if READ_RE.match(src, i):
                e = i
                while e < n and src[e] not in "\n;|&<)":
                    e += 1
                for tok in src[i:e].split()[1:]:
                    if NAME_RE.fullmatch(tok):
                        add_assign(e, tok)
        word_start = False
        i += 1
    flush(n)
    return reads, [a for a in assigns if a is not None]


def unset_reads(block):
    """Names the block reads before it assigns them, in first-read order."""
    reads, assigns = lex(block)
    spans = {}   # name → [(from, to)]: where an assignment holds; one made in a subshell ends with it
    for a in assigns:
        spans.setdefault(a[1], []).append((a[0], a[2] if len(a) == 3 else float("inf")))
    out = []
    for pos, name in sorted(reads):
        if is_env(name) or name in out:
            continue
        if any(start <= pos < end for start, end in spans.get(name, ())):
            continue
        out.append(name)
    return out


def blocks(text):
    """(first line number, body) of every fenced ```bash block."""
    out, lines, i = [], text.split("\n"), 0
    while i < len(lines):
        m = re.match(r"^(\s*)(`{3,})bash\s*$", lines[i])
        if not m:
            i += 1
            continue
        indent, fence, j = m.group(1), m.group(2), i + 1
        while j < len(lines) and not re.match(r"^\s*" + fence + r"`*\s*$", lines[j]):
            j += 1
        # a fence inside a list is indented, and so is its body: take the indent off, or the
        # end line of a here-document in it is never recognised
        body = [ln[len(indent):] if ln.startswith(indent) else ln for ln in lines[i + 1:j]]
        out.append((i + 1, "\n".join(body) + "\n"))
        i = j + 1
    return out


def scan_text(text):
    rep = {"blocks": 0, "pseudo": [], "violations": [], "pairs": 0}
    for line, body in blocks(text):
        rep["blocks"] += 1
        names = unset_reads(body)
        if PSEUDO_RE.search(body):
            rep["pseudo"].append({"line": line, "vars": names})
            continue
        if names:
            rep["violations"].append({"line": line, "vars": names})
            rep["pairs"] += len(names)
    return rep


def read_file(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except (OSError, UnicodeDecodeError) as e:
        sys.stderr.write("scan: cannot read %s: %s\n" % (path, e))
        sys.exit(2)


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
        rep = scan_text(read_file(os.path.join(skills_dir, name, "SKILL.md")))
        rep["exempt"] = EXEMPT.get(name)
        out[name] = rep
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
        if r["exempt"]:
            print("LISTED  %-16s blocks=%d reads=%d pseudo=%d (not judged: %s)"
                  % (name, r["blocks"], r["pairs"], len(r["pseudo"]), r["exempt"]))
            continue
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
            print("  pseudo  line %d (tool call in the block; not counted): %s"
                  % (p["line"], " ".join(p["vars"]) or "-"))
    for name in sorted(set(limits) - set(rep)):
        bad.append(name)
        print("FAIL    %-16s is in the limits file but has no SKILL.md" % name)
    for name in sorted(set(limits) & set(EXEMPT)):
        bad.append(name)
        print("FAIL    %-16s is exempt and must not have a limit" % name)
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
        json.dump(scan_text(read_file(argv[2])), sys.stdout, indent=1, sort_keys=True)
        print()
        return 0
    if len(argv) == 4 and argv[1] == "check":
        return check(argv[2], argv[3])
    sys.stderr.write("usage: scan.py scan <skills-dir> | check <skills-dir> <limits> | file <SKILL.md>\n")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
