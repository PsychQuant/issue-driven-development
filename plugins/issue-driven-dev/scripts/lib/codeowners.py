"""codeowners.py — would GitHub ask somebody else to review what a commit brings, because of a CODEOWNERS file? (#982)

close-stage.py asks it before a pull request is opened, before a push to one that is open, and for an open one that a rest
run takes over. Who is asked does not matter, only whether anybody is. So the last matching rule is not looked for: a rule
without an owner, and one whose only owner is the account of the run, is left out, and each of the others that matches a
changed path counts. That asks too often (a later rule may take an owner back) and misses nobody (GitHub leaves out a line
it cannot read, and an earlier one then decides). An owner without write access, whom GitHub does not ask, counts as well.

What GitHub's documentation says and this goes by: the file of the base branch counts; .github/, the top and docs/ are
looked at in this order and the first file is the only one; paths are compared with letter case; `!`, `[ ]` and a `\\` do
not work in a rule; a file over 3 MB is not loaded. So a backslash anywhere in a line that is no remark asks: with one,
where the rule ends and the remark begins is not known either.

What it does not say, and how it is read here:
  1. Whether GitHub skips the author of the pull request as an owner. Taken as not known. A rule that names only the account
     of the run asks nobody else either way, so it does not count here; if GitHub does ask that account, the review is
     pending, and the close stage stops on it (intent.check_pr_people).
  2. Whether GitHub asks owners again for commits pushed later. Taken as yes: the whole difference to the default branch is
     looked at each time, and a push to an open pull request is looked at before it is made (close-stage.py).
  3. Whether a rule for a folder (`/vendor/lib/`) counts for a submodule at that place, which is one entry without files.
     Taken as yes.
  4. Whether `?` is one character or one byte. A rule with `?` is not judged when a changed path is not ASCII.
"""

import os
import re
import subprocess
import tempfile

from ghread import GIT, GIT_PLACE_VARS, Unread, child_env

PLACES = (".github/CODEOWNERS", "CODEOWNERS", "docs/CODEOWNERS")
SIZE_MAX = 3 * 1024 * 1024
ASKS, UNCLEAR = "asks", "unclear"   # an owner would be asked · the file is there and cannot be judged
WITH_OWNER = " with an owner for "   # in a reason of ASKS, and in none of UNCLEAR (for_an_owner)
SUBMODULE = b"160000"


def raw(args, cwd=None, stdin=b""):
    """git, with bytes in and out: a path needs not be UTF-8, and a CR LF is to be seen. (exit code, stdout)."""
    try:
        proc = subprocess.run([GIT, *(["-C", cwd] if cwd else []), *args], input=stdin, capture_output=True,
                              env={k: v for k, v in child_env().items() if k not in GIT_PLACE_VARS})
    except OSError as exc:
        raise Unread(f"could not run git: {exc.strerror or exc}")
    return proc.returncode, proc.stdout


def file_of(cwd, ref, default):
    """(path, its bytes) of the CODEOWNERS file that counts at `ref`, or None; (path, why) as text when it is none that can be judged."""
    rc, out = raw(["ls-tree", "--full-tree", "-z", "-l", ref, "--", *PLACES], cwd)
    if rc != 0:
        raise Unread(f"could not list origin/{default} — cannot tell whether a CODEOWNERS file exists")
    there = {}
    for entry in out.split(b"\0"):
        if entry:
            meta, path = entry.split(b"\t", 1)
            there[path.decode("utf-8", "replace")] = meta.split()
    path = next((p for p in PLACES if p in there), None)
    if path is None:
        return None
    mode, _, oid, size = there[path]
    if mode not in (b"100644", b"100755"):
        return path, "it is not a file"
    if int(size) > SIZE_MAX:
        return path, "it is larger than 3 MB, and GitHub does not load it then"
    rc, out = raw(["cat-file", "blob", oid.decode("ascii")], cwd)
    if rc != 0:
        raise Unread(f"could not read {path} of origin/{default} — cannot tell whether an owner would be asked for a review")
    return path, out


def patterns(text, me):
    """The patterns of the rules that name somebody else than `me`. ValueError, with the reason, for what cannot be judged."""
    found = []
    for number, line in enumerate(text.split("\n"), 1):
        line = line.removesuffix("\r").strip(" \t")
        if not line or (line.startswith("#") and len(line.splitlines()) == 1):   # a remark, unless some reader ends its line earlier
            continue
        if any(ch not in " \t" and (ch.isspace() or not ch.isprintable()) for ch in line):   # where GitHub ends a word is not known
            raise ValueError(f"line {number} holds a character that is neither a space nor printable")
        if "\\" in line:   # it can take a blank or a # into the path: before the line is divided
            raise ValueError(f"line {number} holds a backslash, which GitHub does not document for this file")
        pattern, *rest = re.split(r"[ \t]+", line)
        owners = []
        for word in rest:
            if word.startswith("#"):   # a remark behind the rule
                break
            owners.append(word)
        if all(word.casefold() == "@" + me.casefold() for word in owners):   # none at all included
            continue
        if re.search(r"[!\[\]]", pattern) or not pattern.strip("/"):
            raise ValueError(f"the rule in line {number} uses what GitHub does not document for this file (! [ ] or / alone)")
        found.append(pattern)
    return found


def matched(rules, paths):
    """The paths that one of the patterns matches, by git's own reading of an ignore file, which GitHub's rules follow. In a
    repository of its own: no ignore file, and no configuration of the clone, has a say. A folder that matches brings
    along everything below it, so that `docs/*` counts for deeper files as well."""
    failed = Unread("could not compare the changed paths with the CODEOWNERS file — cannot tell whether an owner would be asked for a review")
    try:
        with tempfile.TemporaryDirectory(prefix="idd-codeowners-") as d:
            if raw(["init", "--quiet", "--template=", d])[0] != 0:
                raise failed
            os.makedirs(os.path.join(d, ".git", "info"), exist_ok=True)
            with open(os.path.join(d, ".git", "info", "exclude"), "w", encoding="utf-8") as fh:
                fh.write("".join(rule + "\n" for rule in rules))
            # "./": a path that begins with a colon would be read as git's pathspec magic
            rc, out = raw(["-c", "core.excludesFile=/dev/null", "-c", "core.ignoreCase=false", "check-ignore", "--no-index", "--stdin", "-z"],
                          d, b"".join(b"./" + p + b"\0" for p in paths))
    except OSError:
        raise failed
    if rc not in (0, 1):   # 1: none of them
        raise failed
    return [p[2:] for p in out.split(b"\0") if p]


def changed_paths(cwd, base, sha):
    """The paths that differ between two commits, each once, as (path, the path to compare with the rules): a submodule is
    compared as a file below its place, so that a rule for the folder counts. None when git gives no answer."""
    rc, out = raw(["diff-tree", "-r", "--raw", "--no-renames", "--ignore-submodules=none", "-z", base, sha], cwd)
    if rc != 0:
        return None
    parts = out.split(b"\0")   # ":<old mode> <new mode> <old id> <new id> <letter>", the path, and so on
    return sorted((path, path + b"/x" if SUBMODULE in meta.lstrip(b":").split()[:2] else path) for meta, path in zip(parts[::2], parts[1::2]))


def for_an_owner(reason):
    """True when the reason is that a changed path has an owner: the one a person's agreement answers. The reason up to 7.2.0,
    which a stored rest run can still hold, named the file alone."""
    return bool(re.match(rf"the default branch has \S+(?:{WITH_OWNER}|: opening )", reason))


def shown(path):
    """A path for a reason that may be posted on GitHub: an @ in it would notify an account, so none is left."""
    text = path.decode("utf-8", "replace").replace("@", "(at)")
    return "".join(ch if ch.isprintable() and ch != "`" else "?" for ch in text)[:120]


def judge(cwd, default, sha, login):
    """('', '') when GitHub would ask nobody else to review `sha` against origin's default branch, as last fetched into the
    repository `cwd`; (ASKS, the reason) when it would; (UNCLEAR, the reason) when the file cannot be judged. `login` gives
    the account of the run; it is asked only when there is a file. Unread when git or GitHub gives no answer. A reason
    names the file and the paths, never an owner."""
    ref = f"refs/remotes/origin/{default}"
    found = file_of(cwd, ref, default)
    if found is None:
        return "", ""
    path, content = found
    rc, out = raw(["merge-base", ref, sha], cwd)
    base = out.decode("ascii", "replace").strip()
    if rc != 0 or not base:
        raise Unread(f"could not read where the branch left origin/{default} — cannot tell which owners of {path} would be asked")
    changed = changed_paths(cwd, base, sha)
    if changed is None:
        raise Unread(f"could not read the changed paths — cannot tell which owners of {path} would be asked")
    if not changed:
        return "", ""
    unclear = lambda why: (UNCLEAR, f"the default branch has {path}, and {why}: whether opening the pull request would request a review from a person is not known")
    if isinstance(content, str):
        return unclear(content)
    me = login()
    try:
        rules = patterns(content.decode("utf-8-sig"), me)
    except UnicodeDecodeError:
        return unclear("it is not UTF-8")
    except ValueError as why:
        return unclear(str(why))
    if any("?" in rule for rule in rules) and not all(p.isascii() for p, _ in changed):
        return unclear("a rule has ? and a changed path has a letter outside ASCII")
    below = set(matched(rules, [as_rule for _, as_rule in changed])) if rules else set()
    hit = [p for p, as_rule in changed if as_rule in below]
    if not hit:
        return "", ""
    more = f" and {len(hit) - 3} more" if len(hit) > 3 else ""
    return ASKS, (f"the default branch has {path}{WITH_OWNER}{', '.join(shown(p) for p in hit[:3])}{more}: "
                  "opening the pull request would request a review from a person")
