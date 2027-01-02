"""skillblocks.py — what a bash block of a SKILL.md reads, calls and defines (#414).

Each Bash tool call is a new shell: only the working directory survives. A variable or a function that another block
set is missing when a block is run as written. This module finds the fenced blocks of a SKILL.md and says what each one
takes from outside. Used by these suites of scripts/tests: cross-block-vars (scan.py), cloud-session (text-check.py) and
skill-abort-defined. Run all three after a change here.

`fences(text)`       every fenced block, in a quote (`> `) too: (line of the opening fence, language or "", body).
`is_bash(label)`     the labels that stand for bash: `bash`, `sh` or `shell`, in any case, attributes after them or not.
`blocks(text)`       the fenced blocks with such a label: (line, body).
`shell_like(body)`   a fence without a language that holds shell all the same: it runs a script of the plugin, a line of it
                     begins with an assignment, or its first line of code begins with one of the commands in FIRST_RE.
`tool_call(body)`    a bash block calls a tool of Claude: `Skill(…)` anywhere but in a comment, or its name as a command.
`unset_reads(body)`  the names a block reads before it sets them. What counts as setting one: `NAME=`, `NAME+=`,
                     `local/declare/typeset/export/readonly NAME`, `for NAME in`, `read … NAME`, `printf -v NAME`,
                     `getopts … NAME`, `mapfile/readarray … NAME`, and `NAME=`, `NAME++`, `NAME op=` inside `(( ))`.
                     The arguments of a shell (`$@`, `$*`, `$#`, `$1` …) are empty in a new shell too: they count
                     outside a function, until a `set --`. Not a read: text in single quotes, the body of a
                     here-document whose delimiter is quoted, comments, `\\$NAME`.
`lost_calls(bodies, plugin)`
                     for each body, the functions it calls that only another body defines. A function of a file the
                     block sources from `${CLAUDE_PLUGIN_ROOT}` is its own.

Known limits (text order, not control flow): a function body that reads a name the block assigns further down is
reported; an assignment inside a branch that did not run is trusted; `eval` is not followed; a `)` of a `case` pattern
inside `$( … )` ends that substitution early; `name() ( … )` is not seen as a function body; a function of a file that
only another block sources is not reported, nor is a call inside `<( … )`; an argument after a function whose last line
is `done }`, `fi }` or `esac }` counts as the function's own. Fences of `~~~` are not read, nor is one that begins
behind a list marker (`- ```bash`).
"""
import os
import re
from collections import namedtuple

# Names the environment supplies. GITHUB_REPO must never be added: no shell sets
# it, a skill resolves it in one block and later blocks read it empty (#351 B2).
ENV_NAMES = {
    # the harness and POSIX
    "CLAUDE_PLUGIN_ROOT", "CLAUDE_PROJECT_DIR", "HOME", "PATH", "PWD", "OLDPWD", "TMPDIR",
    "USER", "SHELL", "LANG", "LC_ALL", "TERM",
    # set by the shell itself
    "PPID", "RANDOM", "SECONDS", "LINENO", "IFS", "REPLY", "OPTARG", "OPTIND",
    "BASH_SOURCE", "BASH_VERSION", "ZSH_VERSION", "FUNCNAME", "PIPESTATUS", "EUID", "UID",
    # set by a CI service for every step
    "CI",
    # replaced with the skill's arguments when Claude Code loads the skill
    "ARGUMENTS",
}
ENV_PREFIXES = ("IDD_", "CLAUDE_CODE_")

# A block that carries a tool call is pseudo-code: Bash cannot run it as written.
TOOLS = ("Skill", "AskUserQuestion", "TaskCreate", "TaskUpdate", "TaskList", "TaskGet", "Agent", "Task", "Workflow")
TOOL_RE = re.compile(r"(?<![\w.-])(?:" + "|".join(TOOLS) + r")\(")
COMMENT_RE = re.compile(r"(?:^|(?<=[ \t;]))#.*", re.M)

NAME = r"[A-Za-z_][A-Za-z0-9_]*"
NAME_RE = re.compile(NAME)
ASSIGN_RE = re.compile(r"(" + NAME + r")(?:\[[^\]\n]*\])?\+?=")
DECL_RE = re.compile(r"(?:local|declare|typeset|export|readonly)(?=[ \t])")
FOR_RE = re.compile(r"(?:for|select)[ \t]+(" + NAME + r")(?=[ \t]+in\b|[ \t]*;|[ \t]*\n)")
READ_RE = re.compile(r"(?:read|mapfile|readarray|getopts)(?=[ \t])")
PRINTF_V_RE = re.compile(r"printf[ \t]+-v[ \t]+(" + NAME + r")")
HEREDOC_RE = re.compile(r"<<(-?)[ \t]*(?:'([^'\n]+)'|\"([^\"\n]+)\"|\\(\w+)|([A-Za-z_][\w-]*))")
WORD_BREAK = " \t\n;&|"
ARG_RE = re.compile(r"[@*#1-9]")                     # after `$`
BRACED_ARG_RE = re.compile(r"[@*]|[1-9][0-9]*")      # after `${`; `${#}` is looked for by itself
FUNC_RE = re.compile(r"(?:function[ \t]+(" + NAME + r")(?:[ \t]*\(\))?|(" + NAME + r")[ \t]*\(\))")
COMMAND_END_RE = re.compile(r"[\n;&|)]")
SET_RE = re.compile(r"set[ \t]+--(?=\s|$)")
WORD_RE = re.compile(r"[^\s;&|<>()`'\"$\\]+")
# the word after one of these is a command name again
BEFORE_COMMAND = {"if", "then", "elif", "else", "do", "while", "until", "!", "time", "{"}
SOURCE_RE = re.compile(r"(?:^|[;&|{(\s])(?:\.|source)[ \t]+\"?\$\{?CLAUDE_PLUGIN_ROOT\}?/([^\s\"';&|)]+)")
SHELL_RE = re.compile(r"\$\{CLAUDE_PLUGIN_ROOT\}/scripts/|^[ \t]*" + NAME + r"=", re.M)
FIRST_RE = re.compile(
    r"(?:(?:if|while|until)[ \t]+)?(?:![ \t]+)?(?:gh|git|cd|jq|python3?|bash|sh|source|\.|export|set|echo|printf|read"
    r"|mkdir|mktemp|cp|mv|rm|cat|sed|awk|grep|\[\[?)[ \t]"
    r"|for[ \t]+" + NAME + r"[ \t]+in[ \t]|case[ \t].*[ \t]in\b")
BASH_RE = re.compile(r"(?:bash|sh|shell)(?![\w-])", re.I)

# reads, assigns: (position, name); an argument is named with its `$`, and `set --` assigns the name "$".
# defs, calls: (position, function name) and (position, command name).
Lexed = namedtuple("Lexed", "reads assigns defs calls")


def is_env(name):
    return name in ENV_NAMES or name.startswith(ENV_PREFIXES)


def lex(src, heredoc=False, in_function=False):
    """Return a Lexed. An assignment's position is where it takes effect (the end of its word), so `X=${X:-d}` reads X
    first. heredoc=True: src is the body of an unquoted here-document (it expands like a double-quoted string in which
    `"` is an ordinary character); in_function: it stands in a function."""
    reads, assigns, pending, heredocs = [], [], [], []
    defs, calls = [], []
    parens = 0
    braces, body_next = [in_function], False   # the open `{ … }`: is it in a function; the next `{` opens a function
    stack = ["hd"] if heredoc else []   # 'dq' | 'hd' | ['cs', depth] | 'bt' | 'br' | ['ar', depth]
    n, i = len(src), 0
    word_start, decl = True, False
    # PR #854 review. An assignment inside $( … ) or ` … ` ends with that subshell (scopes: the assignments of each open
    # one, by index), and NAME=value before a command name is that command's only (cmd: [command name seen, the
    # assignments made before it in this simple command, the next word is a command name]; saved: the state of the
    # enclosing command of a subshell).
    scopes, cmd, saved = [], [False, [], True], []

    def add_assign(pos, name):
        assigns.append((pos, name))
        if scopes:
            scopes[-1].append(len(assigns) - 1)
        return len(assigns) - 1

    def new_command():
        cmd[:] = False, [], True

    def enter_sub():
        scopes.append([])
        saved.append(tuple(cmd))
        new_command()

    def leave_sub(pos):
        for k in scopes.pop() if scopes else []:
            if assigns[k] is not None:
                assigns[k] = (assigns[k][0], assigns[k][1], pos)
        cmd[:] = saved.pop() if saved else (False, [], False)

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

    def argument(at, name):
        """An argument of the shell is read; in a function it is the function's own."""
        if not any(braces):
            reads.append((at, name))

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
            else:
                m = BRACED_ARG_RE.match(src, j)
                if m:
                    argument(i, "$" + m.group(0))
                    j = m.end()
                elif src.startswith("${#}", i):
                    argument(i, "$#")
            stack.append("br")
            return j
        m = NAME_RE.match(src, i + 1)
        if m:
            reads.append((i, m.group(0)))
            return m.end()
        m = ARG_RE.match(src, i + 1)
        if m:
            argument(i, "$" + m.group(0))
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
                    sub = lex(src[start:i], heredoc=True, in_function=any(braces))
                    reads.extend((start + p, nm) for p, nm in sub.reads)
                    calls.extend((start + p, nm) for p, nm in sub.calls)
                    for a in sub.assigns:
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
        if word_start and cmd[2]:
            m = FUNC_RE.match(src, i)
            if m:
                defs.append((i, m.group(1) or m.group(2)))
                i, body_next = m.end(), True
                continue
            if SET_RE.match(src, i):
                m = COMMAND_END_RE.search(src, i)
                add_assign(m.start() if m else n, "$")
            m = WORD_RE.match(src, i)
            word = m.group(0) if m else ""
            if word == "{":
                braces.append(body_next)
                body_next = False
            elif word == "}" and len(braces) > 1:
                braces.pop()
            elif NAME_RE.fullmatch(word) and word not in BEFORE_COMMAND:
                calls.append((i, word))
            if c not in "#(<>" and not c.isdigit() and word not in BEFORE_COMMAND and not ASSIGN_RE.match(src, i):
                cmd[2] = False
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
            else:
                parens += 1
            if not word_start:
                cmd[2] = False    # the words of `NAME=( … )` are no commands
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
            elif parens:
                parens -= 1
            else:
                # the pattern of a case arm ends here: its words are no commands, and now one begins
                start = max(src.rfind(mark, 0, i) for mark in ("\n", ";;", " in "))
                calls[:] = [call for call in calls if call[0] < start]
                cmd[2] = True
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
    return Lexed(reads, [a for a in assigns if a is not None], defs, calls)


def unset_reads(block):
    """Names the block reads before it assigns them, in first-read order."""
    reads, assigns = lex(block)[:2]
    spans = {}   # name → [(from, to)]: where an assignment holds; one made in a subshell ends with it
    for a in assigns:
        spans.setdefault(a[1], []).append((a[0], a[2] if len(a) == 3 else float("inf")))
    out = []
    for pos, name in sorted(reads):
        if is_env(name) or name in out:
            continue
        if any(start <= pos < end for start, end in spans.get("$" if name[0] == "$" else name, ())):
            continue
        out.append(name)
    return out


def functions_of(path):
    """The names of the functions a shell file defines; of a file that is not there, none."""
    try:
        with open(path, encoding="utf-8") as f:
            return {name for _, name in lex(f.read()).defs}
    except (OSError, UnicodeDecodeError):
        return set()


def lost_calls(bodies, plugin):
    """For each body the names of the functions it calls that only another body defines, in first-call order."""
    lexed = [lex(b) for b in bodies]
    defined = [{name for _, name in x.defs} for x in lexed]
    out = []
    for body, x, own in zip(bodies, lexed, defined):
        missing = set().union(*defined) - own
        if missing:
            missing -= set().union(*(functions_of(os.path.join(plugin, p)) for p in SOURCE_RE.findall(body)))
        out.append(list(dict.fromkeys(name for _, name in sorted(x.calls) if name in missing)))
    return out


def fences(text):
    """(line of the opening fence, its language or "", body) of every block fenced with backticks, in a quote too."""
    out, lines, i = [], text.split("\n"), 0
    while i < len(lines):
        m = re.match(r"^((?:\s*>)+ ?|)(\s*)(`{3,})[ \t]*([^`]*?)\s*$", lines[i])
        if not m:
            i += 1
            continue
        depth = m.group(1).count(">")
        quote = re.compile(r"(?:\s*>){%d} ?" % depth if depth else "")   # a line without these marks ends the quote
        indent, fence, lang, inside, j = m.group(2), m.group(3), m.group(4), [], i + 1
        while j < len(lines):
            marks = quote.match(lines[j])
            if not marks or re.match(r"^\s*" + fence + r"`*\s*$", lines[j][marks.end():]):
                break
            inside.append(lines[j][marks.end():])
            j += 1
        # The closing line of a block whose here-document holds fences is left over and looks like an opening one
        # without a language. Read as one it would hide the next block: a fence with a language inside gives it away.
        if not lang and any(re.match(r"^\s*`{3,}[ \t]*[^`\s]", ln) for ln in inside):
            i += 1
            continue
        # a fence inside a list is indented, and so is its body: take the indent off, or the
        # end line of a here-document in it is never recognised
        body = [ln[len(indent):] if ln.startswith(indent) else ln for ln in inside]
        out.append((i + 1, lang, "\n".join(body) + "\n"))
        i = j + 1 if j < len(lines) and quote.match(lines[j]) else j
    return out


def is_bash(label):
    return bool(BASH_RE.match(label))


def blocks(text):
    """(line of the opening fence, body) of every fenced block labelled bash."""
    return [(line, body) for line, label, body in fences(text) if is_bash(label)]


def shell_like(body):
    first = next((ln.strip() for ln in body.split("\n") if ln.strip() and not ln.lstrip().startswith("#")), "")
    return bool(SHELL_RE.search(body) or FIRST_RE.match(first))


def tool_call(body):
    return bool(TOOL_RE.search(COMMENT_RE.sub("", body))) or any(name in TOOLS for _, name in lex(body).calls)
