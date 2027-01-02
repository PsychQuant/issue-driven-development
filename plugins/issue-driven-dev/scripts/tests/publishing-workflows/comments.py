#!/usr/bin/env python3
"""comments.py — lib/shellcomments.py against what the shells do with the same text (#983), for test.sh.

Usage: comments.py <lib-dir> cases                the cases below
       comments.py <lib-dir> plugin <folder>      every shell script of the plugin, read by bash before and after
       comments.py <lib-dir> random <how many>    scripts made at random from the pieces below, with a fixed seed, the same way
Prints one line per check: ok|bad<TAB>description<TAB>detail.

A scanner that takes a command for a comment lets a merge publish without a person. Cases written by hand did not find
that: the first scanner passed all of its own and was wrong in one of seven random scripts, the second passed 440,000
random ones and was still wrong behind a ")" and in an index. So the last two checks ask bash itself: it prints the
script it has parsed (--pretty-print, bash 5.2), without the comments. Blanking them must not change what it prints. A
script with an error in it counts as well: bash runs what stands before the error.
"""
import collections
import concurrent.futures
import pathlib
import random
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
import shellcomments  # noqa: E402


def say(good, what, detail=""):
    print("ok" if good else "bad", what, " ".join(str(detail).split()), sep="\t")


# `npm publish` has to count in each of these: bash, dash or zsh runs it, or the scanner cannot be sure that none does.
COUNTS = {
    "a string that ends on a # line": 'echo "\n# "; npm publish\n',
    "a string in apostrophes that ends on a # line": "echo '\n# '; npm publish\n",
    "backticks that end on a # line": "x=`echo\n# a`; npm publish\n",
    "a substitution in a here-document": "cat <<E\n# $(npm publish)\nE\n",
    "a substitution in a string": 'echo "\n# $(npm publish)\n"\n',
    "a #! that runs it": "#!/usr/bin/env -S npm publish\n",
    "a joined line": "foo\\\n# npm publish\n",
    "a # inside a word": "echo a#b; npm publish\n",
    "a # in an expansion": 'echo "${x#y}" ${x# } ; npm publish\n',
    "$#": "[ $# = 0 ] && npm publish\n",
    "a here-document without an end": "cat <<E\n# npm publish\n",
    "case in a substitution": "x=$(case a in a) echo;; esac)\n# npm publish\n",
    "two apostrophes in double quotes": "echo \"it's\" '\n# '; npm publish\n",
    "an escaped apostrophe in $'…'": "echo $'a\\'\n# '; npm publish\n",
    "an apostrophe in a comment before": "# don't\nx='\n# '; npm publish\n",
    "an apostrophe in a comment behind a command": "true # don't\nx='\n# '; npm publish\n",
    "an apostrophe in a here-document": "cat <<E\ndon't\nE\nx='\n# '; npm publish\n",
    "a shift in arithmetic": "x=$((1 << 3))\nnpm publish\n",
    "a here-string": "cat <<< x\nnpm publish\n",
    "two here-documents": "cat <<A <<B\na\nA\n# x\nB\nnpm publish\n",
    "a # behind an expansion": "echo ${URL}#releases; npm publish\n",
    "a regular expression in a case arm": "case $1 in\n  a) [[ $2 =~ ^[[:space:]]*(#|$) ]] || npm publish ;;\n  *) true ;;\nesac\n",
    "an extended pattern in a case": "case $1 in\n  !(#*)) npm publish ;;\n  *) true ;;\nesac\n",
    "a zsh glob qualifier in a case arm": "case $1 in\n  a) for f in dist/*(#qN); do npm publish $f; done ;;\n  *) true ;;\nesac\n",
    "$$ before an apostrophe": "echo $$'a\\' '\n# ' ; npm publish\n",
    "an escaped $ before an apostrophe": "echo \\$'a\\' '\n# ' ; npm publish\n",
    "a # in an index": "a[ #1]=x; npm publish\n",
    "a lone carriage return": "# a\rnpm publish\n",
    "a # in a regular expression": "[[ $2 =~ ^(v|#) ]] && npm publish\n",
    "a base in arithmetic": "(( x = 16#ff )); npm publish\n",
    "a here-document that ends with a variable": "cat <<$E\n# x\n$E\nnpm publish\n",
    # found after the cases above: the scanner that passed them took `npm publish` for a comment in most of these
    "a comment right behind a )": "(cd x)# don't\ny='\n# '; npm publish\n",
    "a comment right behind the pattern of a case arm": "case $1 in\na)# don't\ny='\n# '; npm publish ;;\nesac\n",
    "a comment right behind (( … ))": "((1))# don't\ny='\n# '; npm publish\n",
    "a bracket in an index": "a[b[1] #x]=3; npm publish\n",
    "a # in an index of an array in brackets": "a=([b #c]=d); npm publish\n)\n",
    "a shift in an index": "a[1<<b ]=1\necho '\nb\n# '; npm publish\n",
    "an array with an error, behind which bash goes on": "a=(\n# x\n$b; '\n'\n# '; npm publish\n)\n",
    "a NUL": "echo a \0# don't\ny='\n# '; npm publish\n",
    "a joined line before the end of a here-document": "cat <<E\nfoo\\\nE\n# $(npm publish)\nE\n",
    "an operator of two characters on two lines": "cat <\\\n<E\n# $(npm publish)\nE\n",
    "a $( on two lines": "echo \"$\\\n(echo \"\n# \"; npm publish)\"\n",
    "case on two lines in a substitution": "x=\"$(ca\\\nse a in a) echo \"\n# \"; npm publish ;; esac)\"\n",
    "$'…' that ends at the escaped apostrophe, in dash": "echo $'a\\' '\n# ' ; npm publish\n",
    "$$ before $'…', in zsh": "echo $$'a\\' # '; npm publish\n",
    "double quotes in backticks in double quotes": '"`echo \\"\n# \\"; npm publish\n`"\n',
    "an apostrophe in a comment in $( … ), in bash 3.2": "x=$(\n# don't\n)\n# ' ) ; npm publish\n",
    "a command in ${ … }, in bash 5.3": "x=${ echo '\n# '; npm publish; }\n",
}
# These hold `npm publish` in a comment only.
COMMENTS = {
    "the script of the issue": "#!/bin/bash\nset -e\n# Written next to the binary so `npm publish` can upload both as assets;\nswift build\n",
    "behind a command": "swift build   # then npm publish\n",
    "with an apostrophe": "# don't npm publish here\ntrue\n",
    "in a substitution": 'x="$(\n  # npm publish\n  true\n)"\n',
    "behind the end of a here-document": "cat <<'E' # npm publish\ndon't\nE\n# npm publish\n",
    "in a function, a loop and a group": "f() { # npm publish\n  for x in a b; do # npm publish\n    (cd \"$x\" && ls) # npm publish\n  done; }\n",
    "in an array": "a=(one # npm publish\n  two)\n",
    "behind a name of an array and a stripped path": 'echo "${f#"$ROOT"/}" ${a[1]} # npm publish\n',
    "on a line that ends in a backslash": "# npm publish \\\ntrue\n",
    "of a script whose lines end in CR LF": "true\r\n# npm publish\r\nx=1\r\n",
}


def cases():
    for name, text in COUNTS.items():
        spans = shellcomments.shell(text)
        left = text if spans is None else shellcomments.blank(text, spans)
        say("npm publish" in left, f"counts: {name}", repr(left))
    for name, text in COMMENTS.items():
        spans = shellcomments.shell(text)
        left = text if spans is None else shellcomments.blank(text, spans)
        say("npm publish" not in left, f"a comment: {name}", "not sure" if spans is None else repr(left))
        say(left.count("\n") == text.count("\n") and len(left) == len(text), f"every line keeps its number: {name}")
    python = "#!/usr/bin/env python3\n# coding: utf-8\n# twine upload\nx = '# twine upload'  # é twine upload\ny = '''\n# twine upload\n'''\n"
    spans = shellcomments.python(python)
    say([python[a:b] for a, b in spans or []] == ["# coding: utf-8", "# twine upload", "# é twine upload"], "Python: a comment and a string", spans)
    for name, text in {"a string without an end": "x = '''\n# twine upload\n", "a NUL": "x = 1\0\n# twine upload\n",
                       "a lone carriage return": "# a\rimport os\n",
                       "another encoding": "#!/usr/bin/env python3\n# coding: utf-7\n# +AAo-import os\n"}.items():
        say(shellcomments.python(text) is None, f"Python: not sure about {name}", shellcomments.python(text))


def parsed(text):
    """What bash prints of the script, and whether it came to its end. The long option has to come first: behind a short
    one bash refuses it, both outputs are empty, and everything looks the same."""
    ran = subprocess.run(["bash", "--pretty-print", "-O", "extglob", "/dev/stdin"], input=text.encode(), capture_output=True)
    return ran.stdout, ran.returncode == 0 and not ran.stderr


def compared(text):
    """(verdict, text): what blanking the comments of `text` changes for bash."""
    spans = shellcomments.shell(text)
    if not spans:
        return "not sure" if spans is None else "no comment", text
    (before, whole), (after, still) = parsed(text), parsed(shellcomments.blank(text, spans))
    same = before == after and still if whole else after.startswith(before)
    return ("same" if whole else "same up to the error") if same else "DIFFERENT", text


def compare(texts):
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        return list(pool.map(compared, texts))


def plugin(folder):
    files = sorted(pathlib.Path(folder).rglob("*.sh"))
    answers = compare([f.read_bytes().decode("utf-8", "replace") for f in files])
    for file, (verdict, _) in zip(files, answers):
        if verdict in ("DIFFERENT", "same up to the error"):
            say(False, f"bash parses {file.relative_to(folder)} the same without its comments", verdict)
    said = collections.Counter(verdict for verdict, _ in answers)
    say(parsed("a  ;b # c\n")[0].split() == [b"a;", b"b"], "bash prints what it parsed", parsed("a  ;b # c\n"))
    say(said["DIFFERENT"] == 0 and said["same"] > 0, "bash parses the scripts of the plugin the same without their comments", dict(said))
    say(said["not sure"] * 10 < len(files), "nine of ten scripts of the plugin can be read", dict(said))


# Pieces of a script. Those of the first list are put together often, those of the second seldom: most of what they give
# is not a script.
WHOLE = ["a ", "P; ", "P\n", "\n", " ", "# x\n", "# it's P\n", " # `P`\n", "# \"P\n", "#P\n", "P # it's\n", "'a # b'", "'\n# '", "'\n# '; P\n",
         "\"a # b\"", "\"\n# \"", "\"\n# \"; P\n", "\"\n# $(P)\n\"", "\"it's\" ", "${x}", "${x#a}", "${x# }", "${x/# /b}", "${x:-#}",
         "\"${x#\"a\"}\"", "\"${x#\"$y\"}\" ", "\"${x:-\"it's\"}\" ", "\"${x}\"", "$(a)", "$(a # b\n)", "$(\n# it's\na)", "$(\n# it's\n)",
         "`a`", "`a # b`", "`echo \"\n# \"; P`", "$((1+2))", "$((x#2))", "((x=1)); ", "((16#ff)); ", "((1))# it's\n", "(( 1 << 3 ))\n",
         "[[ $x =~ ^(v|#) ]] && ", "[[ $x =~ (#|$) ]] || ", "[[ $x == a# ]] && ", "[[ -n $x ]] && ", "!(#*)", "*(a|#)", "@(a)",
         "a=(b c)\n", "a=(b # c\nd)\n", "a=(\n# it's\nb)\n", "a[1]=b ", "a[ #1]=b ", "a[b[1] #x]=3; P\n", "a=([b #c]=d); P\n", "x=${y}#",
         "$$", "$#", "$#'# '", "$'a\\'# '", "\\$", "\\#", "\\'", "\\\"", "a\\\n#b\n", "a \\\n#b\n", "a;\\\n# '\n", "# a \\\n",
         "cat <<E\n# it's\n$(P)\nE\n", "cat <<E\nfoo\\\nE\n# $(P)\nE\n", "cat <<'E'\n# \"\nE\n", "cat <<-E\n\t# x\n\tE\n",
         "cat <<A <<B\n#\nA\n'\nB\n", "cat <<< a", "$(cat <<E\n# '\nE\n)", "$(cat <<E\n# '\nE)", "<<E cat; P\n'\nE\n", "cat <<E $(P\n)\n'\nE\n",
         "cat <<E \"\n\"\n'\nE\n", "case x in a) # b\n b;; (b) c;; esac\n", "a)# it's\n", "if a; then # b\n b; fi\n",
         "for i in a b; do # x\n P; done\n", "for ((i=0;i<1;i++)); do P; done # '\n", "f() { # x\n P; }\n", "function f { # '\nP; }\n",
         "( a # )\n )\n", "(a)#b\n", "(a)# it's\n", "{ a; } # }\n", "{ P; }# '\n", "${ P; # '\n}", "a <(b) ", "a <(b # c\n) ", "|", "&&", "||",
         ";", "&", "\\\n", "2>&1 ", "> f ", "a=b", "http://x/#y", "a#b", "P ;# '\n", "P &# '\n", "P &&# '\nP\n", "P |# '\nP\n", "echo >#'\nP\n",
         "esac", "- ", "%", "~#", "=#", ":#", ",#", "{a,#}", "*#", "?#", "[#]", "[!#]", "]#", "}#", "*[!a-z]# '\n"]
BROKEN = ["a", "b c", "P;", "P", "P\n", "\n", " ", "  ", "#", "# ", "# x", " # it's", "# '", "'", "\"", "`", "$(", "(", ")", "((", "))", "$((", "${x",
          "${x#", "${", "}", "{ ", " }", "[[ ", " ]]", " =~ ", "^(v|#)", "(#|$)", "!(#*)", "@(a|#)", "*(", "|", "||", "&&", ";", ";;", "&",
          "<<E\n", "<<'E'\n", "<<-E\n", "\nE\n", "\n\tE\n", "E)\n", "\\\nE\n", "<<<", "<", "> f", "\\", "\\\n", "<\\\n", "$\\\n", "\\#", "$'", "$$'",
          "\\$'", "$\"", "$", "$#", "$[", "[", "]", "a[", "a=(", "=(", "==", "case x in\n", "ca\\\nse x in ", "a) ", "(a) ", "esac", "esac\n",
          "if a; then ", "fi\n", "for i in a; do ", "; done\n", "f() {\n", "\n}\n", "!", "#!", "a#b", "$(# c\n", "<(", "\t", "1", "<<", "E",
          "\\\"", "\\'", "\\`", "coproc ", "function g { ", "until a; do ", "2>&1", "%", "-", "\r\n"]
AROUND = [("case x in\n  a) ", " ;;\n  *) b ;;\nesac\n"), ("f() {\n", "\n}\n"), ("x=$(\n", "\n)\n"), ("x=\"$(\n", "\n)\"\n"), ("if a; then\n", "\nfi\n"),
          ("( ", "\n)\n"), ("a=(\n", "\n)\n"), ("[[ a == b && ", "\n]]\n"), ("", ""), ("", "")]


def made(pick):
    first, last = pick.choice(AROUND)
    often = pick.random() < .85
    pieces = [pick.choice(WHOLE if often else BROKEN) for _ in range(pick.randint(2, 8) if often else pick.randint(3, 16))]
    return first + "".join(pieces) + pick.choice(["", "\n"]) + last


def at_random(count, seed=983):
    pick = random.Random(seed)
    answers = compare([made(pick) for _ in range(count)])
    said = collections.Counter(verdict for verdict, _ in answers)
    for text in sorted((text for verdict, text in answers if verdict == "DIFFERENT"), key=len)[:10]:
        say(False, "bash runs something the scanner calls a comment", repr(text))
    say(said["DIFFERENT"] == 0, f"bash parses {count} random scripts the same without their comments", dict(said))
    say(said["same"] + said["same up to the error"] > count // 20, "enough of them had a comment to compare", dict(said))


if __name__ == "__main__":
    {"cases": cases, "plugin": lambda: plugin(sys.argv[3]), "random": lambda: at_random(int(sys.argv[3]))}[sys.argv[2]]()
