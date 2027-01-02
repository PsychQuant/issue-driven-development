#!/usr/bin/env python3
"""home-paths-random.py GH_EGRESS_SH — home paths of Linux and Windows in texts put together at random (#953).

Every piece of a text is built to be named by the check, or to be left alone, from the words of the requirement in
openspec/specs/gh-egress-identifier-net; nothing of lib/egress_body.py is used here. The wrapper must name exactly the
paths that were built to count. The seeds are fixed; a failure prints the seed and the pieces. Exit 0 or 1.
"""
import random
import string
import subprocess
import sys

TEXTS, PIECES = 25, 40
WORD = string.ascii_letters + string.digits
OUTSIDE = "路徑檔案é，。「"                      # letters and signs outside ASCII
ANY = WORD + string.punctuation + " \t" + OUTSIDE
NOT_AFTER = {"linux": WORD + "_.~$}/)]%@#", "windows": WORD}
YET_AFTER = {"linux": ["-I", "-L", r"\n", r"\r", r"\t", "file://", "=@"], "windows": ["-I", "-L", r"\n", r"\r", r"\t"]}
SHARED = ("user runner vsts circleci gitlab-runner vscode codespace gitpod node jovyan linuxbrew public default runneradmin "
          "vssadministrator containeradministrator containeruser").split()


def some(rng, chars, least, most):
    return "".join(rng.choice(chars) for _ in range(rng.randint(least, most)))


def windows(rng):
    """(a Windows path up to the account name, the same as the check names it)"""
    drive, users = rng.choice(string.ascii_letters), rng.choice(["Users", "users", "USERS", "uSeRs"])
    one, two = some(rng, "\\/", 1, 3), some(rng, "\\/", 1, 3)
    if one.endswith("/") and two == "/":
        users = "users"    # with these capitals and one slash behind it is the macOS form: another check refuses it first
    return f"{drive}:{one}{users}{two}", f"{drive}:\\{users}\\"


def touching(rng, names):
    """Two Windows paths with nothing between them: the drive letter of the second one ends the first account too."""
    (one, first), (two, second) = windows(rng), windows(rng)
    person, name = some(rng, WORD, 4, 9), some(rng, WORD, 4, 9)
    ahead = rng.choice(["", r"\n", r"\r", r"\t", person + rng.choice("._-")])
    account = ahead.lstrip("\\") + two[0]
    if {account.lower(), name.lower()} & (names | set(SHARED)) or account.lower() == name.lower():
        return touching(rng, names)
    names |= {account.lower(), name.lower()}
    return one + ahead + two + name, [first + account, second + name]


def piece(rng, names):
    """(text, the values the check must name)"""
    if rng.randrange(8) == 0:
        return touching(rng, names)
    form = rng.choice(["linux", "windows"])
    counts, before = True, ""
    how = rng.randrange(4)
    if how == 0:
        before = rng.choice(YET_AFTER[form])
    elif how == 1:
        counts, before = False, rng.choice(NOT_AFTER[form])
    elif how == 2:
        # `@` before a drive letter reads as a mention, and another check of the wrapper answers first
        before = rng.choice([c for c in ANY if c not in NOT_AFTER[form] + "@"])
    lead = some(rng, WORD + OUTSIDE + " ,;!", 0, 5) if before else ""    # nothing that turns `before` into an option
    who = rng.randrange(6)
    if who == 0:
        counts, name = False, "".join(rng.choice([c.upper(), c]) for c in rng.choice(SHARED))
    elif who == 1:
        counts, name = False, rng.choice(["<name>", "$USER", "{user}", "%USERNAME%", "...", ".x", "-x", "路徑"])
    else:
        name = rng.choice(WORD + "_") + some(rng, WORD + "_.-", 2, 9) + rng.choice(WORD + "_")
        if name.lower() in names or name.lower() in SHARED:
            return piece(rng, names)
        names.add(name.lower())
    after = rng.choice(["", ".", "-", ".."]) + rng.choice([c for c in ANY if c not in WORD + "_.-"] + ["/", "\\"] * 20)
    tail = "" if after.endswith("@") else some(rng, WORD + OUTSIDE, 0, 5)    # no email address by accident
    if form == "linux":
        root = value = "/home" + "/"
    else:
        root, value = windows(rng)
    return lead + before + root + name + after + tail, [value + name] if counts else []


def main(script):
    bad = 0
    for seed in range(1, TEXTS + 1):
        rng, names = random.Random(seed), set()
        pieces = [piece(rng, names) for _ in range(PIECES)]
        done = subprocess.run(["bash", script, "check", "--scrub-attested", "enforce", "--body", "\n".join(p for p, _ in pieces)],
                              capture_output=True, text=True, encoding="utf-8", stdin=subprocess.DEVNULL)
        line = next((ln for ln in done.stderr.splitlines() if "REFUSED" in ln), "")
        named = [v.replace("home path: ", "", 1) for v in line.partition(" or a home path: ")[2].split("; ") if v]
        wrong = [(p, v) for p, values in pieces for v in values if v not in named]
        more = sorted(set(named) - {v for _, values in pieces for v in values})
        if done.returncode != 10 or wrong or more or len(named) != len(set(named)):
            bad += 1
            print(f"seed {seed}: exit {done.returncode}; not named: {wrong}; named, and not built to count: {more}; {line[:80]}")
    print(f"{TEXTS * PIECES} lines in {TEXTS} texts (seeds 1 to {TEXTS}), {bad} texts wrong")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="backslashreplace")
    sys.exit(main(sys.argv[1]))
