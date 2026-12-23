#!/usr/bin/env python3
"""make_python_library.py (#744) — what Python's own str, json, shlex and posixpath answer for each row of a table.

  make_python_library.py                write python-library.json next to this file
  make_python_library.py --check FILE   exit 1 when FILE is not what this program would write

The Swift tests ask IDDText and IDDSystem the same questions. A text is written as its code points, because a text of
Python can hold what a String of Swift cannot: half of a surrogate pair. The JSON must not depend on the Python that runs
this, so a row belongs here only when 3.12 and later versions agree on it.
"""
import json
import posixpath
import shlex
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUTPUT = HERE / "python-library.json"

SPACES = " \t\n\x0b\x0c\r\x1c\x1d\x1e\x1f\x85\xa0\u1680\u180e\u2000\u200b\u2028\u2029\u202f\u205f\u3000\ufeff"
TEXTS = (
    "", " ", "a", "  a  b ", "a\r\nb\rc\nd", "a\n", "\n", "\r\n\r\n", f"{SPACES}x{SPACES}y", "a\x1cb\x1dc\x1ed\x1fe\x85f\u2028g\u2029h",
    "\u00c5ngstro\u0308m \u4e2d\u6587 \U0001f600", "\u0130I\u0131\u017f\u00df\u1e9e\ufb01\u01c5", "\u039f\u0394\u039f\u03a3 \u03a3 \u03a3a a\u03a3. a\u03a3\u0301b",
    "it's", 'say "it\'s"', "back\\slash\ttab\x7f\x80\xad\u0378\ue000\U000e0001", "\ud800", "a\udcffb\udc80", "\ud83d\ude00",
)
JSON_TEXTS = (
    "{}", " [ ] ", "null", "true", "[false, null]", '{"a": 1, "b": [1.0, -0, -0.0, 1e5, 1E400, -1e999, 0.1, 1e16, 1.5e-7]}',
    '{"a": 1, "b": 2, "a": 3}', "123456789012345678901234567890", '"\\ud83d\\ude00 \\ud83d x \\ude00\\/\\b\\f\\n\\r\\t\\"\\\\"',
    '"\u4e2d\x7f\u2028"', "[NaN, Infinity, -Infinity]", "", " ", "{", '{"a"', '{"a":', '{"a": 1', "[1", "[1 2]", '{"a" 1}', '{a: 1}',
    "tru", "01", "1.", "-", "+1", ".5", '"a', '"\t"', '"\\x"', '"\\u12"', '"\\u12g4"', '"\\', "[] []", "1 x", "\ufeff[]", "'a'",
    "[1]\n\n  x", '{"\\u0061": "\\u00e9"}',
)
PATHS = ("", ".", "/", "//", "///", "a", "a/", "/a//b/./c/../d", "../a/..", "//a/..", "a/../../b", "/..", "a b/\u4e2d", "/a/b", "/a/b/")
BYTES = (
    b"", b"abc", b"\xe4\xb8\xad", b"\xff", b"a\xe4\xb8", b"a\xe4b", b"\xc0\x80", b"\xed\xa0\x80x", b"\xf0\x9f\x98\x80", b"\xf0\x9f\x98",
    b"\xf4\x90\x80\x80", b"\x80\x80", b"ok\xf0\x28\x8c\xbc", b"\xe2\x82",
)


def failure(error):
    return {"error": [type(error).__name__, str(error)]}


def attempt(action, value):
    try:
        return action(value)
    except ValueError as error:
        return failure(error)


# (operation, its arguments, what Python answers)
ROWS = [
    *(("splitlines", [t], t.splitlines()) for t in TEXTS),
    *(("splitspace", [t], t.split()) for t in TEXTS),
    *(("splitspace2", [t], t.split(None, 2)) for t in (*TEXTS, " a  b  c  d  ")),
    *(("split", [t, s], t.split(s)) for t in TEXTS for s in ("a", "\n")),
    *((name, [t], getattr(t, name)()) for t in TEXTS for name in ("strip", "lstrip", "rstrip", "lower", "upper")),
    *(("repr", [t], repr(t)) for t in TEXTS),
    *(("quote", [t], shlex.quote(t)) for t in (*TEXTS, "a-b_c.d/e:f@g%h+i=j,k", "a'b c")),
    *(("dumps", [t], json.dumps(t)) for t in TEXTS),
    *(("dumps-plain", [t], json.dumps(t, ensure_ascii=False)) for t in TEXTS),
    *(("loads", [t], attempt(lambda text: json.dumps(json.loads(text)), t)) for t in JSON_TEXTS),
    *(("normpath", [p], posixpath.normpath(p)) for p in PATHS),
    *(("dirname", [p], posixpath.dirname(p)) for p in PATHS),
    *(("basename", [p], posixpath.basename(p)) for p in PATHS),
    *(("join", [p, q], posixpath.join(p, q)) for p in PATHS[:8] for q in ("", "x", "/x")),
    *(("relpath", [p, q], posixpath.relpath(p, q)) for p in ("/", "/a", "/a/b/c", "/x") for q in ("/", "/a", "/a/d")),
    *(("decode", [list(b)], attempt(lambda data: data.decode("utf-8"), b)) for b in BYTES),
    *(("decode-replace", [list(b)], b.decode("utf-8", "replace")) for b in BYTES),
    *(("decode-escape", [list(b)], b.decode("utf-8", "surrogateescape")) for b in BYTES),
]


def plain(value):
    """A text as its code points; a list of texts as a list of them."""
    if isinstance(value, str):
        return [ord(character) for character in value]
    if isinstance(value, dict):
        return {key: [plain(item) for item in items] for key, items in value.items()}
    return [item if isinstance(item, int) else plain(item) for item in value]


def table():
    rows = [
        json.dumps({"operation": operation, "arguments": plain(arguments), "answer": plain(answer)}, sort_keys=True)
        for operation, arguments, answer in ROWS
    ]
    return "[\n" + ",\n".join(rows) + "\n]\n"


def main(arguments):
    if not arguments:
        OUTPUT.write_text(table(), encoding="ascii", newline="\n")
        return 0
    if len(arguments) == 2 and arguments[0] == "--check":
        if Path(arguments[1]).read_bytes() == table().encode("ascii"):
            return 0
        print(f"{arguments[1]} is not what {Path(__file__).name} writes; run it again", file=sys.stderr)
        return 1
    print("usage: make_python_library.py [--check FILE]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
