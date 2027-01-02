#!/usr/bin/env python3
"""summary_fold.py — the summary and the fold of an issue body or a Diagnosis, for what comes after the text was written (#352).

    printf '%s' "$COMMENT" | IDD_BLOCK="$AUDIT_BLOCK" python3 -I summary_fold.py put    the new comment
    printf '%s\\n' "$COMMENT" | python3 -I summary_fold.py end                           the line that closes the fold, from 1; 0: no fold
    printf '%s' "$COMMENT" | IDD_TODO='<sentence>' python3 -I summary_fold.py todo      the new comment

Both texts open with a summary, and every other section stands below it in one fold:

    <details>
    <summary>完整診斷</summary>          a Diagnosis; in English, Full diagnosis (ISSUE has the names of an issue body)

The fold is found with the Markdown parser the plugin pins (current_status_splice.folds), so a tag in a code block or a code
span is text. A text that has none of the names needs no parser. When this python3 lacks it, a later one on PATH is asked (#580).

put     idd-diagnose Step 3.4 adds its block after the comment was posted. It goes right above the `</details>` that closes the
        fold of the Diagnosis. That line is often not the last one of the comment: a cloud session adds two lines of its own
        below it. A comment without the fold (an older Diagnosis), or with one that is never closed, gets the block at its end.
        What stands in the comment is not changed; one blank line is put on either side of the block. A block with a
        `#### Layer V Deferred Record` leaves something for a person to do, so the summary says it in the same write (todo).
end     for idd-close Step 3.6: a `### Residue` in the fold ends there at the latest.
todo    what the summary of the Diagnosis asks of a person (`- **要你做的事**：`, `- **What you need to do**:`) begins with the
        sentence; "nothing" gives way to it. Without the fold there is no such summary, and nothing is changed. When the name of
        the fold is there and the item is not found above it, one line on stderr says that the summary was not changed; when
        the sentence is to go again (clarity-rows.py), it says so only while the sentence stands there.

Exit: 0 done · 2 usage · 4 no python3 on PATH has the pinned markdown-it-py (scripts/requirements-egress.txt).
"""
import os
import re
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import parser_python  # noqa: E402
from current_status_splice import folds, parse  # noqa: E402
from mention_scan_text import PINNED, add_user_site  # noqa: E402

# The names of the fold, a closed list
DIAGNOSIS = ("<summary>完整診斷</summary>", "<summary>Full diagnosis</summary>")
ISSUE = ("<summary>原文與細節</summary>", "<summary>Original text and details</summary>")
TODO_RE = re.compile(r"- \*\*(?:要你做的事|(What you need to do))\*\*[:：] *")
NOTHING_RE = re.compile(r"(?:沒有|Nothing|None)[。.]?", re.IGNORECASE)
DEFERRED = "#### Layer V Deferred Record"
DEFERRED_TODO = ("需求有不清楚的地方，當時沒有人可以問，先照現在的理解往下做；請看「完整診斷」的最後一節，要補充就用 `/idd-clarify`",
                 "Part of the request is unclear and nobody was there to ask, so the work goes on as it is understood now; "
                 "please read the last section of the full diagnosis, and use `/idd-clarify` to add to it")


def whole(text, names):
    add_user_site()   # python3 -I leaves it out, and the parser may be there
    import markdown_it
    if markdown_it.__version__ != PINNED["markdown-it-py"]:   # another version may find other folds: it counts as none
        raise ImportError("markdown-it-py " + markdown_it.__version__)
    return next(((start.map[0], last) for start, _, last in folds(parse(text)) if start.content.strip().endswith(tuple(names))), None)


def fold_of(text, names):
    """(first line, last line) of the whole fold with one of these names, or None. When this python3 lacks the parser, the
    first one on PATH that has it is asked (parser_python.py, #580). Raises ImportError when none has."""
    lines = [l[:-1] if l.endswith("\r") else l for l in text.split("\n")]
    if not any(name in text for name in names) or "\r" in "".join(lines):
        return None
    text = "\n".join(lines)
    try:
        return whole(text, names)
    except ImportError:
        return parser_python.call("summary_fold", "whole", text, names)


def put(body, block):
    block = block.strip("\n")
    if any(line.strip() == DEFERRED for line in block.split("\n")):
        body = todo(body, DIAGNOSIS, *DEFERRED_TODO)
    fold = fold_of(body, DIAGNOSIS)
    if fold is None:
        kept = body.rstrip("\r\n")
        return kept + "\n\n" + block if kept else block
    lines = body.split("\n")
    above = lines[:fold[1]]
    while above and not above[-1].strip():
        above.pop()
    return "\n".join(above) + "\n\n" + block + "\n\n" + "\n".join(lines[fold[1]:])


def todo(text, names, zh, en, wanted=True):
    """The text whose summary asks a person for `zh`, in an English summary `en`, before what it asked already. With
    `wanted` False, the text without that sentence again."""
    fold = fold_of(text, names)
    lines = text.split("\n")
    for k in range(fold[0] if fold else 0):
        m = TODO_RE.match(lines[k])
        if m is None:
            continue
        now = lines[k][m.end():].rstrip(" \t\r")
        end = lines[k][m.end() + len(now):]
        said, then, nothing = (en, "; ", "Nothing") if m.group(1) else (zh, "；", "沒有")
        if wanted != (now == said or now.startswith(said + then)):
            if wanted:
                now = said + (then + now if now and not NOTHING_RE.fullmatch(now) else "")
            else:   # what it asked before may stand in a list below the line, also behind a blank one
                below = next((l for l in lines[k + 1:] if l.strip()), "")
                now = now[len(said + then):] or ("" if below[:1] in (" ", "\t") else nothing)
            lines[k] = m.group() + now + end
        break
    else:
        above = min((text[:text.index(name)] for name in names if name in text), key=len, default=None)
        if above is not None and (wanted or zh in above or en in above):   # to be added, or still there
            print("summary_fold: the summary was not changed: no item 要你做的事 (What you need to do) was found above a whole fold",
                  file=sys.stderr)
    return "\n".join(lines)


def main(argv):
    if len(argv) != 1 or argv[0] not in ("put", "end", "todo"):
        print("summary_fold: one of put, end, todo", file=sys.stderr)
        return 2
    text = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    given = os.environ.get({"put": "IDD_BLOCK", "todo": "IDD_TODO"}.get(argv[0], ""), "")
    if argv[0] in ("put", "todo") and not given.strip() or argv[0] == "todo" and "\n" in given:
        print("summary_fold: IDD_BLOCK or IDD_TODO is empty, or IDD_TODO is not one line", file=sys.stderr)
        return 2
    try:
        if argv[0] == "end":
            fold = fold_of(text, DIAGNOSIS)
            print(fold[1] + 1 if fold else 0)
            return 0
        new = put(text, given) if argv[0] == "put" else todo(text, DIAGNOSIS, given, given)
    except ImportError as exc:
        print(f"summary_fold: {exc}", file=sys.stderr)
        return 4
    sys.stdout.buffer.write(new.encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
