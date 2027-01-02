"""shellcomments.py — the comments of a shell or a Python script, where they can be told for sure (#983).

lib/workflows.py leaves comments out when it looks for text that publishes. A mistake here would hide a command from the
check that lets a merge go without a person, so each function answers None as soon as it is not sure; the whole text
counts then.

    shell(text)         [(start, end)] of the comments, or None
    python(text)        the same for Python, by the tokenizer of the standard library
    blank(text, spans)  the text with spaces in place of them: every line keeps its number

`shell` reads quotes, here-documents and brackets, because a # begins a comment only outside of them. Text it does not
know is never a comment, and it is no parser: what bash, dash and zsh do not read alike, or only a parser can tell, is
not sure. That is (a closed list):
  - a quote, a bracket, [[ or a here-document without its end; a NUL or a lone carriage return anywhere
  - a # that can be text: in [[ … ]], in (( … )), in a pattern such as !(…), and right behind one of ( ) | < >
  - a comment in brackets with a quote, a bracket or a backslash in it: bash 3.2 reads on in those of $( … ), and zsh in
    those of a pattern; and the word `case` in brackets, whose patterns end in a ) of their own
  - \\' in $'…', which ends the string in dash; $$ before a quote or a bracket; $[ … ]; ${ or ${( with a command or flags
    behind it; in "${…}" a quote, unless it is a pair of " around plain text and names
  - a here-document whose end is not one plain or one quoted word; a line of it that begins with that word and a ); a line
    end in quotes or brackets while a here-document waits for its text
  - name[…], and an index of an array in brackets, when it holds more than plain text: the shell reads it as one piece
  - an operator in an array in brackets: bash reports an error there and goes on at the next line
  - a backslash at a line end in the middle of a word or behind an operator
What stands between backticks always counts, a comment there too.
"""
import io
import re
import tokenize

ODD_RE = re.compile("\0|\r(?!\n)|[$<>(\\[]\\\\\n")
PLAIN_RE = re.compile(r"[^ \t\n\\'\"`$#()<>\[\];&|]+")
IN_DOUBLE_RE = re.compile(r"[\"\\`$]")
IN_BRACES_RE = re.compile(r"[\"'\\`$}]")
TO_BACKTICK_RE = re.compile(r"(?:[^`\\]|\\.)*`", re.S)
PLAIN_DOUBLE_RE = re.compile(r"\"(?:[^\"'`\\$(){}]|\$(?=[\w@*])|\$\{[\w@*\[\]]+\})*\"")
INDEX_RE = re.compile(r"\[(?:[^]\[#\n<>&|;()`'\"\\]|\[:\w+:\]|\"[^]\[#\n<>&|;()`'\"\\]*\")*\]")
DOCUMENT_RE = re.compile(r"<<(-?)[ \t]*(?:'([^'\n]+)'|\"([^\"\n$`\\]+)\"|(\\?)([\w.+@%!-]+))(?=[ \t\n;&|<>()]|$)")
CODING_RE = re.compile(r"[ \t\f]*#.*?coding[:=][ \t]*([-\w.]+)")
BEFORE_COMMANDS = ("", " ", "\t", "\n", ";", "&", "|", "(")      # behind any other character a ( opens a pattern


class _Unsure(Exception):
    """What follows cannot be told for sure."""


def _odd_backslashes(text):
    return (len(text) - len(text.rstrip("\\"))) % 2 == 1


class _Shell:
    def __init__(self, text):
        self.text, self.at, self.spans = text, 0, []
        self.waiting = []       # here-documents whose text begins behind the next line end: (tabs are cut, quoted, end word)

    def comments(self):
        if ODD_RE.search(self.text):
            raise _Unsure
        self.code("")
        if self.waiting:
            raise _Unsure
        return self.spans

    def code(self, kind):
        """Commands, up to the ) that ends them, or to the end of the text when `kind` is "". The other kinds: "(" a
        group, "$(" a substitution, "=(" an array, "((" arithmetic, "*(" a pattern."""
        text, word, test = self.text, True, False       # word: a new word begins here; test: inside [[ … ]]
        while self.at < len(text):
            plain = PLAIN_RE.match(text, self.at)
            if plain:
                if word and kind and plain.group() == "case":
                    raise _Unsure
                self.at, word = plain.end(), False
                continue
            start = self.at
            c, before = text[start], text[start - 1:start]
            if kind == "=(" and c in ";&|<>(":
                raise _Unsure
            if c == "\\":
                self.at += 2
                if not text.startswith("\n", start + 1):
                    word = False
                elif not word or text.startswith("#", self.at):
                    raise _Unsure
            elif c in "'\"`$":
                self.inside({"'": self.single, '"': self.double, "`": self.backticks, "$": self.dollar}[c])
                word = False
            elif c == "#" and word:
                if test or kind in ("((", "*(") or before not in ("", " ", "\t", "\n", ";", "&"):
                    raise _Unsure
                self.comment(kind)
            elif c == "(":
                self.bracket(before)
                word = False
            elif c == ")":
                self.at += 1
                if text.startswith("#", self.at) or kind and test:
                    raise _Unsure
                if kind:
                    return
                word = False        # the pattern of a case arm ends here
            elif text.startswith("<<<", start):
                self.at, word = start + 3, True
            elif text.startswith("<<", start):
                m = DOCUMENT_RE.match(text, start)
                if not m or test or kind not in ("", "(", "$("):
                    raise _Unsure
                tabs, single, double, escaped, bare = m.groups()
                self.waiting.append((tabs == "-", not bare or escaped != "", single or double or bare))
                self.at, word = m.end(), False
            elif c == "\n":
                self.at, word = start + 1, True
                self.documents()
            elif word and text[start:start + 3] in ("[[ ", "[[\t", "[[\n"):
                self.at, word, test = start + 2, False, True
            elif word and test and text.startswith("]]", start):
                self.at, word, test = start + 2, False, False
            elif c == "[" and (not word or kind == "=("):
                index = INDEX_RE.match(text, start)
                if not index:
                    raise _Unsure
                self.at, word = index.end(), False
            else:
                self.at, word = start + 1, c in " \t;&|<>"
        if kind or test:
            raise _Unsure

    def comment(self, kind):
        end = self.text.find("\n", self.at)
        end = len(self.text) if end < 0 else end
        if self.at or not self.text.startswith("#!"):       # "#!/usr/bin/env -S npx release-it" on line 1 runs it
            if kind and re.search(r"['\"`()\\]", self.text[self.at:end]):
                raise _Unsure
            self.spans.append((self.at, end))
        self.at = end

    def inside(self, read, *args):
        """Read a piece that can hold line ends. A here-document that waits for its text gets it behind a line end, and
        which one is not sure when the piece has one, or when the here-document begins in the piece."""
        outside, start, self.waiting = self.waiting, self.at, []
        read(*args)
        if self.waiting or outside and "\n" in self.text[start:self.at]:
            raise _Unsure
        self.waiting = outside

    def documents(self):
        """Behind a line end: the texts of the here-documents that wait for it."""
        text = self.text
        for tabs, quoted, word in self.waiting:
            joined = False
            while True:
                if self.at >= len(text):
                    raise _Unsure
                end = text.find("\n", self.at)
                end = len(text) if end < 0 else end
                line = text[self.at:end]
                line = line.lstrip("\t") if tabs else line
                self.at = end + 1
                if line == word and not joined:
                    break
                if line.startswith(word) and line[len(word):].lstrip().startswith(")"):
                    raise _Unsure
                joined = not quoted and _odd_backslashes(line)      # the shell reads the next line as a part of this one
        self.waiting = []

    def bracket(self, before):
        """A ( that does not belong to a $; `before` is the character in front of it."""
        self.at += 1
        if before in ("<", ">"):
            self.inside(self.code, "$(")
        elif before == "=":
            self.inside(self.code, "=(")
        elif before not in BEFORE_COMMANDS and not self.text.startswith(")", self.at):      # f() is a function
            self.inside(self.code, "*(")
        elif self.text.startswith("(", self.at):
            self.at += 1
            self.inside(self.arithmetic)
        else:
            self.code("(")

    def arithmetic(self):
        self.code("((")
        self.code("((")

    def dollar(self, quoted=False):
        """A $ and what belongs to it; `quoted`: it stands in double quotes."""
        text = self.text
        self.at += 1
        c, after = text[self.at:self.at + 1], text[self.at + 1:self.at + 2]
        if c == "[" or c == "$" and after and after in ("({[" if quoted else "({['\""):
            raise _Unsure
        if c == "(" and after == "(":
            self.at += 2
            self.arithmetic()
        elif c == "(":
            self.at += 1
            self.code("$(")
        elif c == "{":
            self.at += 1
            self.braces(quoted)
        elif c == "'" and not quoted:
            start = self.at
            self.single()
            if _odd_backslashes(text[start + 1:self.at - 1]):
                raise _Unsure
        elif c == "$":
            self.at += 1

    def braces(self, quoted):
        """Behind the { of ${ … }, up to its end."""
        if self.text[self.at:self.at + 1] in (" ", "\t", "\n", "|", "("):
            raise _Unsure
        while True:
            self.at = self.find(IN_BRACES_RE)
            c = self.text[self.at]
            if c == "}":
                self.at += 1
                return
            if c == "\\":
                self.at += 2
            elif c == "$":
                self.dollar(quoted)
            elif c == "`":
                self.backticks()
            elif quoted:
                plain = PLAIN_DOUBLE_RE.match(self.text, self.at)
                if not plain:
                    raise _Unsure
                self.at = plain.end()
            elif c == '"':
                self.double()
            else:
                self.single()

    def double(self):
        self.at += 1
        while True:
            self.at = self.find(IN_DOUBLE_RE)
            c = self.text[self.at]
            if c == '"':
                self.at += 1
                return
            if c == "\\":
                self.at += 2
            elif c == "$":
                self.dollar(quoted=True)
            else:
                self.backticks()

    def single(self):
        end = self.text.find("'", self.at + 1)
        if end < 0:
            raise _Unsure
        self.at = end + 1

    def backticks(self):
        end = TO_BACKTICK_RE.match(self.text, self.at + 1)
        if not end:
            raise _Unsure
        self.at = end.end()

    def find(self, pattern):
        m = pattern.search(self.text, self.at)
        if not m:
            raise _Unsure
        return m.start()


def shell(text):
    try:
        return _Shell(text).comments()
    except (_Unsure, RecursionError):
        return None


def python(text):
    if re.search("\0|\r(?!\n)", text):
        return None
    for line in text.split("\n")[:2]:       # in another encoding (utf-7) a comment can hold a line end
        coding = CODING_RE.match(line)
        if coding and coding.group(1).lower() not in ("utf-8", "utf8"):
            return None
    starts, spans = [0], []
    for line in text.split("\n"):
        starts.append(starts[-1] + len(line) + 1)
    try:
        for token in tokenize.generate_tokens(io.StringIO(text).readline):
            if token.type == tokenize.ERRORTOKEN:
                return None
            if token.type == tokenize.COMMENT and not (token.start == (1, 0) and token.string.startswith("#!")):
                start = starts[token.start[0] - 1] + token.start[1]
                if not text.startswith(token.string, start):
                    return None
                spans.append((start, start + len(token.string)))
    except (tokenize.TokenError, SyntaxError, ValueError):
        return None
    return spans


def blank(text, spans):
    out, at = [], 0
    for start, end in spans:
        out += [text[at:start], " " * (end - start)]
        at = end
    return "".join(out + [text[at:]])
