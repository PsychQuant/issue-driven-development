#!/usr/bin/env python3
"""make_python_text.py (#896) — what Python's `re` answers for each row of a table, as JSON.

  make_python_text.py                write python-text.json next to this file
  make_python_text.py --check FILE   exit 1 when FILE is not what this program would write
Both exit 1 when a pattern of REWRITTEN does not match the same as the one it stands for.

The Swift tests read the JSON and ask the text layer the same questions. When a helper moves to Swift, every pattern it
uses becomes a row here.

The JSON must not depend on the Python that runs this. CI uses 3.12, and a row belongs here only when 3.12 and later
versions agree on it: no `\\B` on an empty text (3.14 changed it), no `\\z` (new in 3.14), no code point that Unicode 15.0
does not have.
"""
import itertools
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUTPUT = HERE / "python-text.json"

# Both sides of every edge of the sets behind \w, \d and \s, and characters other engines put on the other side.
EDGES = (
    "\x00\x08\t\n\x0b\x0c\r\x0e\x1b\x1c\x1d\x1e\x1f !/09:@AZ[^_`az{~\x7f\x84\x85\x86\x9f\xa0\xa1\xaa\xb2\xb5\xb7\xbc"
    "\xbf\xc0\xd7\xf7\u0301\u0345\u0660\u0663\u0966\u167f\u1680\u1681\u180e\u1fff\u2000\u200a\u200b\u200d\u2027\u2028"
    "\u2029\u202a\u202e\u202f\u2030\u203f\u2040\u2054\u205e\u205f\u2060\u2160\u2460\u24b6\u2fff\u3000\u3001\u3007\u4e2d"
    "\u4e00\ufe33\ufe34\ufe4d\ufe4f\uff10\uff3f\uff21\ufeff\U0001d7ce\U0001f600\U00020000\U000e0100"
)
# Characters that are one letter when case is ignored, and some that are not.
CASES = "iI\u0130\u0131sS\u017fkK\u212a\u00e5\u00c5\u212b\u00b5\u03bc\u039c\u03c3\u03c2\u03a3\u00df\u1e9eaA"

# (operation, pattern, text)
ROWS = [
    # The end of the text and of a line
    ("finditer", r"c$", "abc\n"),
    ("finditer", r"c$", "abc\n\n"),
    ("finditer", r"c$", "abc\r\n"),
    ("finditer", r"$", "a\n"),
    ("finditer", r"(?m)$", "a\r\nb\n"),
    ("finditer", r"a\Z", "a"),
    ("finditer", r"a\Z", "a\n"),
    ("finditer", r"(?m)a\Z", "a\na"),
    ("finditer", r"(?m)^b", "a\r\nb"),
    ("finditer", r"(?m)^b", "a\rb"),
    ("finditer", r"(?m)^b", "a\u2028b\x85b\x0bb\x0cb\nb"),
    ("finditer", r"(?m)^", "a\nb\n"),
    ("finditer", r"(?m)^$", "\n\n"),
    ("finditer", r"(?m)^\s*$", "a\n \n\nb"),
    ("finditer", r"^a", "a\na"),
    ("finditer", r"\Aa", "a\na"),
    ("finditer", r"(?m)\Aa", "a\na"),
    ("finditer", "\n", "a\r\nb"),
    ("finditer", r"\r?\n", "a\r\nb\nc\r"),
    # Any character
    ("finditer", r"a.", "a\u2028a\r"),
    ("finditer", r"a.", "a\u2028a\ra\na\x85a\U0001f600"),
    ("finditer", r"(?s)a.", "a\na\r\n"),
    ("finditer", r".", "e\u0301\u4e2d\r\n"),
    ("finditer", r"(?s).*?b", "a\r\nb\nb"),
    # Classes
    ("finditer", r"\w", "\u4e2d\u00e9_\u0663\u00aa\u00b2\u2460\u0301"),
    *(("finditer", p, EDGES) for p in (
        r"\w", r"\W", r"\d", r"\D", r"\s", r"\S", r"[\w]", r"[^\w]", r"[\W_]", r"[^\W_]", r"[^\W\d]", r"[^\s]", r"[^\S\n]",
        r"[\s\S]", r"[\w-]", r"[-\w]", r"[^\w\s]", r"[\d_-]", r"[^\D]", r"[a-z\d]", r"\w+", r"\s+", r"(?i)\w", r"(?i)\W",
        r"(?i)[^\S]", r"\b", r"\B",
    )),
    ("finditer", r"\b\w", "\u4e2da b"),
    ("finditer", r"\b", "a\u0301b -\u00e9"),
    ("finditer", r"\B", "ab -"),
    ("finditer", r"\bfix\b", "fix prefix fix-1 fix_1 \u4e2dfix fix\u3002"),
    ("finditer", r"[]a]", "]a["),
    ("finditer", r"[^]a]", "]ab"),
    ("finditer", r"[a^]", "a^b"),
    ("finditer", r"[a-]", "a-b"),
    ("finditer", r"[+--]", "+,-."),
    ("finditer", r"[\]\\]", "]\\["),
    ("finditer", r"[\b]", "b\x08"),
    ("finditer", "[\u4e00-\u9fff]+", "a\u4e2d\u6587b"),
    ("finditer", r"[\u4e00-\u9fff\U0001f600]", "a\u4e2d\U0001f600"),
    ("finditer", r"[.*+?()|{}$]", "a.*+?()|{}$"),
    ("finditer", r"[0-9a-f]{7,40}", "1234567 abcdef 0123456789abcdefg"),
    # Letter case
    ("finditer", r"(?i)s", "\u017fsS"),
    *(("finditer", p, CASES) for p in (
        r"(?i)i", r"(?i)I", "(?i)\u0130", "(?i)\u0131", r"(?i)k", r"(?i)s", "(?i)\u00e5", "(?i)\u00b5", "(?i)\u03c3",
        "(?i)\u00df", r"(?i)[a-z]", r"(?i)[^a-z]", r"(?i)[A-H]", r"(?i)[h-j]", r"(?i)[^i]", r"(?i)\x69", r"(?i)[I]", r"i",
    )),
    ("finditer", r"(?i:a)b", "ab Ab aB AB"),
    ("finditer", r"(?i)a(?-i:b)", "ab Ab aB AB"),
    ("finditer", r"(?i:i)i", "\u0130i\u0130\u0130"),
    ("finditer", r"(?im)^fix(?:es|ed)?\b", "Fixes #1\nFIXED\nfixing\nfix"),
    # Groups
    ("finditer", r"(?<!x)y", "xy y"),
    ("finditer", r"(?<=ab)c", "abc c"),
    ("finditer", r"(?<=a{2}|b(?:c|d))e", "aae ae bce bde ce"),
    ("finditer", r"(?<!(?=a)..)b", "b ab xab"),
    ("finditer", r"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)", "a ``b`c`` d `e`"),
    ("finditer", r"(?P<owner>[\w.-]+)/(?P<repo>[\w.-]+)#(?P<n>\d+)", "see a-b/c.d#12, e/f#\u0663"),
    ("finditer", r"(?P<q>['\"]).*?(?P=q)", "'a\"b' \"c\""),
    ("finditer", r"(a)|(b)", "ab"),
    ("finditer", r"(a)?b", "bab"),
    ("finditer", r"(?:a|ab)(c|bcd)(d*)", "abcd"),
    ("finditer", r"(a)(?=(b))", "ab"),
    ("finditer", r"(?>a+)b", "aab"),
    ("finditer", r"a(?#a comment)b", "ab"),
    ("finditer", r"(?i:a)(s)\1", "Ass\u017fAs\u017f"),
    ("finditer", r"(\w)\1", "aab\u4e2d\u4e2d"),
    ("finditer", r"\0\101\x41\u0041\U00000041", "\x00AAAA"),
    ("finditer", r"(a)\11", "a\ta1"),
    # Quantifiers
    ("finditer", r"a{2}", "aaaaa"),
    ("finditer", r"a{,2}", "aaa"),
    ("finditer", r"a{2,}?", "aaaaa"),
    ("finditer", r"a++b", "aab"),
    ("finditer", r"\r*(?>((d))*)\W", "\r"),
    ("finditer", r"a*+a", "aa"),
    ("finditer", r"a{", "a{"),
    ("finditer", r"a{}", "a{}"),
    ("finditer", r"a{x}", "a{x}"),
    ("finditer", r"a{ 1}", "a{ 1}a"),
    ("finditer", r"a{1, 2}", "a{1, 2}aa"),
    ("finditer", r"\{\d+\}", "{12}"),
    ("finditer", r"(?:\.\d+){0,2}", "1.2.3.4"),
    ("finditer", r"(a?b|ca?){0,2}", "abbcab"),
    ("finditer", r"(a??){0,1}b", "aab"),
    ("finditer", r"([-*_])(?:[ \t]*\1){2,}", "- - -"),
    ("finditer", r"a{2}+", "aaaaa"),
    ("finditer", r"[ab]{2,}+b", "abab"),
    # Matches of nothing
    ("finditer", r"a*", "baac"),
    ("finditer", r"\b|a", "a"),
    ("finditer", r"|a", "aa"),
    ("finditer", r"", "\u4e2d\U0001f600"),
    ("finditer", r"(?m)$|\n", "a\n\nb"),
    ("finditer", r"\s*", " a\r\n\u4e2d"),
    # Characters that begin something else in PCRE2
    ("finditer", r"\v", "\n\x0b\x0c\u2028"),
    ("finditer", r"[\v]", "\n\x0b\x0c\u2028"),
    ("finditer", r"[[:alpha:]]", "a]:p]"),
    ("finditer", r"\#\ \-\/\`\~\@\%\&\<\>\"\'\,\;\:\=\!\_", "# -/`~@%&<>\"',;:=!_"),
    ("finditer", "\\\u4e2d\\\u3002", "\u4e2d\u3002"),
    ("finditer", "a\x00b#c", "a\x00b#c"),
    ("finditer", r"]}", "]}"),
    # The other operations
    ("search", r"b+", "abbb"),
    ("search", r"x", "abbb"),
    ("search", r"(?m)^b", "a\nb"),
    ("match", r"b", "ab"),
    ("match", r"a|ab", "ab"),
    ("match", r"(?m)^b", "a\nb"),
    ("fullmatch", r"a|ab", "ab"),
    ("fullmatch", r"a+?", "aaa"),
    ("fullmatch", r"[0-9a-f]{4}", "12ab\n"),
    ("fullmatch", r"[0-9a-f]{4}$", "12ab\n"),
    ("fullmatch", r"", ""),
    ("fullmatch", r"\s*", "\r\n\x1c"),
    # What Python refuses
    *(("finditer", p, "a") for p in (
        "(", ")", "a)", "(a", "[a", "[]", "[^]", "a**", "a*{2}", "*a", "^*", r"\b+", "(*)", "(*UTF)a", "(|*)", "a{3,2}",
        r"\q", r"\Q", r"\h", r"\R", r"\K", r"\p{L}", r"\g{1}", r"[\q]", r"[\A]", r"\x4", r"\u12", r"\xg1", r"\400",
        r"\1", r"(a\1)", r"(a)\2", "(?P=a)", "(?P<a>a)(?P<a>b)", "(?P<1>a)", "(?P<a", "(?P>a)", "(?<a>a)", "(?'a'a)", "(?|a)",
        "(?R)", "(?1)", "(?&a)", "(?-i)a", "a(?i)b", "(?i", "(?i-)", "(?i-i:a)", "(?z)", "(?", "(?#a", "[b-a]", r"[\w-z]",
        r"[a-\d]", "\\",
        # A look-behind of more than one length, or with a group of its own
        "(?<=a|ab)c", "(?<!a?)b", "(?<=a{1,3})b", "(?<=(a|bc))c", "(?<=a+)b", r"(?<=(a)\1)b", "(?<=(?P<n>a)(?P=n))b",
    )),
]


# The patterns of `idd spec-change` (#744): those of Sources/IDDSpecChange/Patterns.swift, and an example of each one
# that is made while the program runs. The suite SpecChangePatternTests checks that none is missing here.
MARKER = "<!-- idd:comment type=implementation-complete -->"
NAMES = (
    "idd-7-x", "idd-7-x\n", "idd-7-x\n\n", "Idd-7", "a--b", "-a", "a-", "\u0131dd-7", "7", "07", "70", "0", "7\n", "\u0667",
    "a" * 40, "0" * 40 + "\n", "1f" * 32, "1f" * 31, "1F" * 20,
)
LINES = (
    "a\r\nb\rc\nd\u2028e", "```", "   ````sh ", "\u00a0~~~ `x`", "``", "`` ```", "- ```", "---", " - - -\t", "_ _ _ x", "    ***",
    "-*-", "# a", "###### a", "####### a", "  ### a", "    # a", "### \n", "## Notes  \t", "##Notes", "##\t\u00a0Notes\u00a0", "   ##  ",
    "### Requirement: Alpha  ", "### Requirement:\u3000Alpha\u3000", "   ### Requirement:", "    ### Requirement: a",
    "### Requirement: a\n", "### Requirement: a\nb", "###Requirement x", "### Requirements", "### Requirement\u00e9",
    "##### Example: one", "##### Example:", "#### Scenario: first \r", "#### Scenario", "  No executable check: a reason",
    "\x1cNo executable check:", "No executable check", "**Spec**: change idd-7-x", "   **Spec**:", "    **Spec**: x",
    "**Spec plan**: no behaviour change (b)", "**Spec Plan**:", "ADDED Requirements", "added requirement\u017f",
    "Rena\u0301med Requirements", "RENAMED Requirements\n", "MODIFIED Requirements ", "- FROM: ### Requirement: Alpha",
    "* FROM: ### Requirement: `Alpha`", "  TO: ### Requirement: Beta ", "TO: ### Requirement: Beta", "+ FROM: x", "FROM:",
    "spec_dir: docs", "spec_dir:", " spec_dir: docs", "C:x", "c:/x", "7:x", "- [ ] 1.1 do ", "  * [~]\t\u4e2d ", "- [ ] ", "- [y] a",
    "created_by: A <a@example.test>", "archived_by:\t<a@b> \t", "created_by: A <x> <a@b>", "created_by: A <a>", "by: <a@b>",
    "created_by: A <a@b> c", "created_by: <a\u2028@b>\n", "- [ ]  a \u3000 b\x1c ", "- [ ] a\n ", "- [ ] a\n b", "##  a \t b \t",
    "### Requirement:  a \u3000 b \x1c", " - TO:  a  b  ", "created_by:  A  B  <a@b@c>  ", "created_by:  <x@y> \t <a@b>",
)
ENDS = ("", " ", " -->", "\t*/ ", " --> x", "-->*/", "\n", "\u3000", "  # a", "# a", " #", " #\n", " #a\nb")
COMMENTS = (
    MARKER + "\nx", "\n " + MARKER, "## Implementation Complete", "## Implementation Completeness", "## Implementation Complete-x",
    "## Implementation Complete\u00e9", "## Implementation Plan", "\u2028## Implementation Plan(x", "## Implementation Planning",
    "## Implementation Plan (Plan tier)", "## Implementation Plan (Plan tier) \t\r\nx", "## Implementation Plan (Plan tier)\rx",
    "## Implementation Plan (Plan tier) x", "## Implementation Plan\n",
)
FORMS = (
    "no behaviour change", "no behaviour change (a)", "no behaviour change (e)", "no behaviour change (d)\n",
    "proposed (change idd-7-x)", "proposed (change idd-7-x)\n", "proposed (change A)",
)
TRACES = (
    "a\n<!-- @trace\nsource: x\ncode:\n  - a.py\n-->\nb", "<!-- @trace\n\n-->", "<!-- @trace\n-->", "<!-- @trace\nx-->\n-->",
    "<!-- @trace\r\nx\r\n-->", "<!-- @trace\na\n--><!-- @trace\nb\n-->", "<!-- @trace\na", "<!-- @trace\na\r\n--> b",
    "<!-- @trace\na\n\n<!-- @trace\nb\n-->", "```\n<!-- @trace\n```\na\n-->", "<!-- @trace\n\u3000~~~~\n-->", "<!-- @trace\n``\n-->",
    "<!-- @trace\n   ## a\n-->", "<!-- @trace\n    # a\n#b\n-->", "<!-- @trace\na\rb\n-->", " <!-- @trace\na\n-->", "<!-- @trace\n -->\n-->",
)
REFERENCES = (
    "fix (#14)", "#142", "x#14", "\u00e9#14", "-#14", "o/r#14", "O/R#14", "a/o/r#14", "o/r#14\u0661", "#14\n#14", "\u212a/r#14", "k/r#14",
)
SPEC_CHANGE = [
    *(("match", p, t) for t in NAMES for p in (
        r"^[a-z0-9]+(?:-[a-z0-9]+)*$", r"^[1-9][0-9]*$", r"^[0-9a-f]{40}([0-9a-f]{24})?$",
    )),
    *(("fullmatch", r"v?(\d+)\.(\d+)\.(\d+)\s*", t) for t in ("v22.14.0\n", "22.14.0", "v22.14", "v\u0662.1.0", "v1.2.3 x", "vv1.2.3")),
    *(("fullmatch", r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", t) for t in ("o/r", "o/r\n", "o/r/x", "o", "a.b-c_/9", "\u00e9/r")),
    ("finditer", r"\r\n|\r|\n", "a\r\nb\rc\nd\u2028e\x85f\n\r"),
    *(("match", p, t) for t in LINES for p in (
        r"^\s*+(`{3,}|~{3,})(.*)$", r"^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$", r"^#{1,6} ", r"^ {0,3}#{1,3} ",
        r"^ {0,3}##[ \t]++((?:.*[^ \t\n])?)[ \t]*$", r"^ {0,3}### Requirement:\s*+((?:.*\S)?)\s*$", r"^ {0,3}###\s*Requirement\b",
        r"^##### Example:(.*)$", r"^#### Scenario:(.*)$", r"^\s*+No executable check:(.*)$", r"^ {0,3}\*\*Spec\*\*:(.*)$",
        r"^ {0,3}\*\*Spec plan\*\*:(.*)$", r"(?i)^(ADDED|MODIFIED|REMOVED|RENAMED) Requirements$",
        r"^\s*+(?:[-*]\s++)?(FROM|TO):\s*+((?:.*\S)?)\s*$", r"^###\s*Requirement:\s*", r"^[-*] FROM: ### Requirement: [^`]+$",
        r"^\s+TO: ### Requirement: [^`]+$", r"^spec_dir:(.*)$", r"^[A-Za-z]:", r"^\s*+[-*] \[[ xX~]\]\s++(\S(?:.*\S)?)\s*$",
        r"^(created_by|archived_by):[ \t]*+((?:.*[^ \t\n])?)[ \t]*<[^<>@\r\n]*+@[^<>\r\n]*+>[ \t]*$",
    )),
    *(("fullmatch", p, t) for t in ENDS for p in (r"\s*+(?:-->|\*/)?\s*+", r"\s*|\s+#.*")),
    *(("match", r"[^/]+/spec\.md$", t) for t in ("cap/spec.md", "cap/spec.md\n", "a/b/spec.md", "/spec.md", "\u4e2d\n/spec.md")),
    *(("match", r"^\d{4}-\d{2}-\d{2}-", t) for t in ("2026-11-10-idd-7-x", "\u0662026-11-10-x", "2026-1-10-x", "2026-11-10")),
    *(("match", p, t) for t in COMMENTS for p in (
        r"\s*+(?:<!-- idd:comment type=implementation-complete -->|## Implementation Complete(?![A-Za-z0-9_-]))",
        r"\s*+## Implementation Plan(?=[ \t(\r\n]|$)", r"\s*+## Implementation Plan \(Plan tier\)[ \t]*+\r?(?:\n|$)",
    )),
    *(("match", p, t) for t in FORMS for p in (
        r"^no behaviour change( \([a-d]\))?$", r"^proposed \(change ([a-z0-9]+(?:-[a-z0-9]+)*)\)$",
    )),
    ("search", r"declares \d+ \w+ operation\(s\) but \d+ applied", "x: declares 2 MODIFIED operation(s) but 1 applied."),
    ("search", r"declares \d+ \w+ operation\(s\) but \d+ applied", "declares two MODIFIED operation(s) but 1 applied"),
    *(("finditer", r"(?m)^<!-- @trace\n((?:(?![^\S\n]*(?:`{3}|~{3})| {0,3}#{1,6} |<!-- @trace\r?\n|.*-->)[^\r\n]*\r?\n)*)-->", t)
      for t in TRACES),
    # An issue in a commit message, with and without the name of the repository
    *(("finditer", p, t) for t in REFERENCES for p in (
        r"(?i)(?:(?<![A-Za-z0-9_/-])#14(?![0-9]))",
        r"(?i)(?:(?<![A-Za-z0-9_/-])#14(?![0-9]))|(?:(?<![A-Za-z0-9_./-])o/r#14(?![0-9]))",
        r"(?i)(?<![A-Za-z0-9_./-])k/r#14(?![0-9])",
        r"(?i)(?<![A-Za-z0-9_./-])a\.b\-c/r_9#14(?![0-9])",
    )),
]
ROWS += SPEC_CHANGE


# The patterns that Patterns.swift writes in another way than spec-change.py, because PCRE2 would reach its match limit in
# a long run of blanks: (the new one, the one of Python, how each text begins, the parts a text is made of besides
# blanks, a letter and a line end).
REWRITTEN = (
    (r"^\s*+(`{3,}|~{3,})(.*)$",
     r"^\s*(`{3,}|~{3,})(.*)$", "", ("`", "`" * 3, "~~~")),
    (r"^ {0,3}##[ \t]++((?:.*[^ \t\n])?)[ \t]*$",
     r"^ {0,3}##[ \t]+(.*?)[ \t]*$", "##", ("#",)),
    (r"^ {0,3}### Requirement:\s*+((?:.*\S)?)\s*$",
     r"^ {0,3}### Requirement:\s*(.*?)\s*$", "### Requirement:", ()),
    (r"^\s*+No executable check:(.*)$",
     r"^\s*No executable check:(.*)$", "", ("No executable check:",)),
    (r"\s*+(?:-->|\*/)?\s*+",
     r"\s*(?:-->|\*/)?\s*", "", ("-->", "*/", "*")),
    (r"\s*+(?:<!-- idd:comment type=implementation-complete -->|## Implementation Complete(?![A-Za-z0-9_-]))",
     r"\s*(?:<!-- idd:comment type=implementation-complete -->|## Implementation Complete(?![A-Za-z0-9_-]))", "", (MARKER, "## Implementation Complete", "-")),
    (r"\s*+## Implementation Plan(?=[ \t(\r\n]|$)",
     r"\s*## Implementation Plan(?=[ \t(\r\n]|$)", "", ("## Implementation Plan", "(")),
    (r"\s*+## Implementation Plan \(Plan tier\)[ \t]*+\r?(?:\n|$)",
     r"\s*## Implementation Plan \(Plan tier\)[ \t]*\r?(?:\n|$)", "", ("## Implementation Plan (Plan tier)", "\r")),
    (r"^\s*+(?:[-*]\s++)?(FROM|TO):\s*+((?:.*\S)?)\s*$",
     r"^\s*(?:[-*]\s+)?(FROM|TO):\s*(.*?)\s*$", "", ("-", "* ", "FROM:", "TO:")),
    (r"^\s*+[-*] \[[ xX~]\]\s++(\S(?:.*\S)?)\s*$",
     r"^\s*[-*] \[[ xX~]\]\s+(\S.*?)\s*$", "", ("- [ ]", "* [x]", "-")),
    (r"^(created_by|archived_by):[ \t]*+((?:.*[^ \t\n])?)[ \t]*<[^<>@\r\n]*+@[^<>\r\n]*+>[ \t]*$",
     r"^(created_by|archived_by):[ \t]*(.*?)[ \t]*<[^<>\r\n]*@[^<>\r\n]*>[ \t]*$", "created_by:", ("<", ">", "@")),
)


def differing(new, old, start, parts, most=6):
    """A text for which a rewritten pattern does not give the groups of the old one, or None: every text of up to `most`
    parts behind the start is tried."""
    pieces = (" ", "\t", "\x1c", "x", "\n", *parts)
    new, old = re.compile(new), re.compile(old)
    for count in range(most + 1 if len(pieces) < 8 else most):
        for chosen in itertools.product(pieces, repeat=count):
            text = start + "".join(chosen)
            for operation in ("match", "fullmatch"):
                one, other = (getattr(pattern, operation)(text) for pattern in (new, old))
                if (one and one.regs) != (other and other.regs):
                    return text
    return None


def answer(operation, pattern, text):
    """The spans of every group of every match, or None when Python refuses the pattern."""
    try:
        compiled = re.compile(pattern)
    except re.error:
        return None
    if operation == "finditer":
        found = list(compiled.finditer(text))
    else:
        match = getattr(compiled, operation)(text)
        found = [match] if match else []
    return [[None if span == (-1, -1) else list(span) for span in match.regs] for match in found]


def table():
    rows = [
        {"operation": operation, "pattern": pattern, "text": text, "matches": answer(operation, pattern, text)}
        for operation, pattern, text in ROWS
    ]
    return "[\n" + ",\n".join(json.dumps(row, ensure_ascii=True, sort_keys=True) for row in rows) + "\n]\n"


def main(arguments):
    for new, old, start, parts in REWRITTEN:
        text = differing(new, old, start, parts)
        if text is not None:
            print(f"{new} does not match the same as {old}: {text!r}", file=sys.stderr)
            return 1
    if not arguments:
        OUTPUT.write_text(table(), encoding="ascii", newline="\n")
        return 0
    if len(arguments) == 2 and arguments[0] == "--check":
        if Path(arguments[1]).read_bytes() == table().encode("ascii"):
            return 0
        print(f"{arguments[1]} is not what {Path(__file__).name} writes; run it again", file=sys.stderr)
        return 1
    print("usage: make_python_text.py [--check FILE]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
