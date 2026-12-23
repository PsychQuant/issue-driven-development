#!/usr/bin/env python3
"""package-rules.py (#896) — two rules of the Swift package that its compiler does not know.

  package-rules.py dependencies <package folder>   every dependency has an exact version or a revision
  package-rules.py text <package folder>           only the text layer reads text by patterns and lines

Prints one line per place that breaks the rule. Exit 0: none. Exit 1: some. Exit 2: the folder could not be read.

Both look at the text of the sources with the comments taken out. `text` finds the `Regex` of Swift in every form it is
written in, `NSRegularExpression`, and the ways to split lines that also split at a carriage return or miss one. It
cannot find `==` between two strings: that needs the types. A reviewer has to.
"""
import re
import sys
from pathlib import Path

TOKEN = re.compile(
    r'''(?P<comment>//[^\n]*|/\*.*?\*/)|(?P<string>(?P<hash>#*)(?:""".*?"""|"(?:\\.|[^"\\\n])*")(?P=hash))''', re.S
)
EXACT = re.compile(r'\bexact:\s*"\d+\.\d+\.\d+"\s*$|\brevision:\s*"[0-9a-f]{40}"\s*$')
# Looked for after the text of the strings was taken out as well.
NOT_THE_TEXT_LAYER = [
    (re.compile(r"\b(?:Regex\w*|NSRegularExpression|NSString)\b"), "a pattern outside the text layer"),
    (re.compile(r"\.regularExpression\b"), "a pattern outside the text layer"),
    (re.compile(r"(?<!\w)#+/"), "a literal of Regex"),
    (re.compile(r"(?:[=(,:\[{]|\breturn|\bin)\s*/(?![/*\s])"), "a literal of Regex"),
    (re.compile(r"\.(?:firstMatch|matches|wholeMatch|prefixMatch|firstRange|ranges)\(of:"), "a pattern outside the text layer"),
    (re.compile(r"\bisNewline\b|\benumerateLines\b|\.newlines\b|\blineRange\b"), "lines split outside the text layer"),
]
LINE_SPLIT = re.compile(r'(?:separator|separatedBy):\s*"\\(?:n|r|u\{0*[aAdD]\})')


def without(text, *kinds):
    """The text with comments, and strings when asked, replaced; every line keeps its number."""
    def blank(match):
        if match.lastgroup is None or not any(match.group(kind) is not None for kind in kinds):
            return match.group()
        return ('""' if match.group("string") is not None else " ") + "\n" * match.group().count("\n")

    return TOKEN.sub(blank, text)


def line_of(text, position):
    return text.count("\n", 0, position) + 1


def dependencies(package):
    text = without((package / "Package.swift").read_text(encoding="utf-8"), "comment")
    broken = []
    if "unsafeFlags" in text:
        broken.append(f"Package.swift:{line_of(text, text.index('unsafeFlags'))}: unsafeFlags")
    for found in re.finditer(r"\.\s*package\s*\(", text):
        depth, end = 1, found.end()
        while depth and end < len(text):
            depth += {"(": 1, ")": -1}.get(text[end], 0)
            end += 1
        call = " ".join(text[found.end():end - 1].split()).rstrip(", ")
        if not EXACT.search(call):
            broken.append(f"Package.swift:{line_of(text, found.start())}: no exact version and no revision: {call}")
    return broken


def text_layer(package):
    broken = []
    sources = sorted((package / "Sources").rglob("*.swift"))
    if not sources:
        raise OSError(f"{package}/Sources has no Swift file")
    for path in sources:
        name = path.relative_to(package)
        if name.parts[1] == "IDDText":
            continue
        source = path.read_text(encoding="utf-8")
        code, bare = without(source, "comment"), without(source, "comment", "string")
        found = [(line_of(bare, m.start()), what) for pattern, what in NOT_THE_TEXT_LAYER for m in pattern.finditer(bare)]
        found += [(line_of(code, m.start()), "lines split outside the text layer") for m in LINE_SPLIT.finditer(code)]
        broken += [f"{name}:{line}: {what}" for line, what in sorted(set(found))]
    return broken


def main(arguments):
    rules = {"dependencies": dependencies, "text": text_layer}
    if len(arguments) != 2 or arguments[0] not in rules:
        print("usage: package-rules.py dependencies|text <package folder>", file=sys.stderr)
        return 2
    try:
        broken = rules[arguments[0]](Path(arguments[1]))
    except (OSError, UnicodeDecodeError) as error:
        print(f"package-rules: {error}", file=sys.stderr)
        return 2
    print("\n".join(broken), end="\n" if broken else "")
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
