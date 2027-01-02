"""reposettings.py — the settings of a repository that every run of IDD in it follows, whoever started it and wherever it
runs (#460).

They stand in one file that git tracks, .claude/.idd/repo.json, and they are read from the default branch of origin: never
from the working tree, and never from the branch of the run, so that a change under review does not decide about its own
merge. (.claude/.idd/local.json is the configuration of one clone and is usually not tracked: another machine, another
person and a new cloud container do not have it.) A rule that ignores .claude/ does not matter for reading, nor once the
file is tracked; the first `git add` of it then needs -f.

The file can only make a run stricter, and it names no command. So it is read strictly:

  no file, or a field that is not there        as if there were no setting
  not JSON, no object, a field given twice, a  nothing in the file is used, and the answer is "unreadable": nobody can
  field of another name, a value of the wrong  tell what the repository asked for
  kind, no regular file, a parent that is a
  link or a submodule, git or origin failing

A further setting is one entry of FIELDS and one function beside auto_merge that turns what read returns into its answer.
"""

import json
import os
import re

import platformname
from ghread import GIT, Stop, Unread, first_line, run_cmd

PATH = ".claude/.idd/repo.json"
REF = "refs/remotes/origin/"

# The fields of the file (closed list): name → what is wrong with a value, or "". A field that an older IDD does not know
# makes the file unreadable for it: it would otherwise go on without a rule the repository set.
FIELDS = {
    "auto_merge": lambda v: "" if isinstance(v, bool) else "is not true or false",
    "platforms": platformname.wrong,   # #919
}


class Bad(Exception):
    """What is wrong with the file, in a few words."""


def parse(text):
    """The fields of the file with this text; Bad when one thing in it is not as it has to be."""
    def once(pairs):
        names = [k for k, _ in pairs]
        twice = next((k for k in names if names.count(k) > 1), None)
        if twice is not None:
            raise Bad(f"{json.dumps(twice)[:60]} is given twice")
        return dict(pairs)
    try:
        found = json.loads(text, object_pairs_hook=once)
    except (ValueError, RecursionError):
        raise Bad("it is not valid JSON")
    if not isinstance(found, dict):
        raise Bad("it is not a JSON object")
    for name, value in found.items():
        if name not in FIELDS:
            raise Bad(f"{json.dumps(name)[:60]} is not a field this version of IDD knows ({', '.join(FIELDS)})")
        wrong = FIELDS[name](value)
        if wrong:
            raise Bad(f"{name} {wrong}")
    return found


def fetch(cwd, default):
    """The commit the default branch of origin is at now; Unread when it cannot be fetched."""
    for args in (["fetch", "-q", "origin", f"+refs/heads/{default}:{REF}{default}"],
                 ["rev-parse", "-q", "--verify", f"{REF}{default}^{{commit}}"]):
        rc, out, err = run_cmd([GIT, "-C", cwd] + args)
        if rc != 0:
            said = re.sub(r"//[^/@\s]*@", "//", first_line(err) or f"git {args[0]} exited {rc}")[:200]   # no user part of a URL
            raise Unread(f"could not read {default} of origin: {said}")
    return out.strip()


def read(cwd, commit):
    """The fields of the file in `commit`, or None when the commit has no such file. Bad when it cannot be used. Each parent
    is looked up first: below a link or a submodule git lists nothing, which is not the same as no file."""
    parts = PATH.split("/")
    for depth in range(1, len(parts) + 1):
        at = "/".join(parts[:depth])
        rc, out, err = run_cmd([GIT, "-C", cwd, "ls-tree", "-z", "--full-tree", commit, "--", at])
        if rc != 0:
            raise Bad(f"git could not look for it ({first_line(err)[:200] or 'exit ' + str(rc)})")
        entry = out.split("\0")[0]
        if not entry:
            return None
        mode, kind, blob = entry.split("\t")[0].split(" ")
        if depth < len(parts) and kind != "tree":
            raise Bad(f"{at} is not a folder there but a {'submodule' if kind == 'commit' else 'link' if mode == '120000' else 'file'}")
    if mode not in ("100644", "100755"):
        raise Bad("it is not a regular file")
    rc, out, err = run_cmd([GIT, "-C", cwd, "cat-file", "blob", blob])
    if rc != 0:
        raise Bad(f"git could not read it ({first_line(err)[:200] or 'exit ' + str(rc)})")
    return parse(out)


# ── who merges ─────────────────────────────────────────────────────────────

MERGE, HOLD, UNREADABLE = "merge", "hold", "unreadable"


def auto_merge(cwd, commit, default):
    """(MERGE, HOLD or UNREADABLE, why): may a run merge into the default branch, or push to it, by what `commit` of that
    branch says? Only MERGE lets it."""
    where = f"{PATH} on origin/{default}"
    try:
        found = read(cwd, commit)
    except Bad as why:
        return UNREADABLE, f"{where} cannot be used: {why}"
    if found is None:
        return MERGE, f"there is no {where}"
    if "auto_merge" not in found:
        return MERGE, f"{where} does not set auto_merge"
    return (MERGE if found["auto_merge"] else HOLD), f"auto_merge is {str(found['auto_merge']).lower()} in {where}"


def auto_merge_now(cwd, default):
    """auto_merge by what origin has at this moment."""
    try:
        return auto_merge(cwd, fetch(cwd, default), default)
    except Unread as why:
        return UNREADABLE, f"{PATH} on origin/{default} cannot be read: {why}"


def platforms(cwd, commit, default):
    """[(name, its check or "")] of the platforms a commit must have passed on before a run merges it (#919), as `commit` of the
    default branch says; [] without the field. lib/platforms.py says which ones it passed on. Stop when the file cannot be used."""
    try:
        return platformname.listed((read(cwd, commit) or {}).get("platforms") or [])
    except Bad as why:
        raise Stop(f"{PATH} on origin/{default} cannot be used: {why}")


def platform_line(cwd, default):
    """The line about them for a run to print, by the default branch of origin as it was fetched last; "" when there is
    nothing to say, and when the file cannot be used: `line` says that."""
    try:
        needed = platforms(cwd, f"{REF}{default}", default)
    except Stop:
        return ""
    return f"→ Platforms: a run merges a commit only after it passed on {' and '.join(name for name, _ in needed)} ({PATH})" if needed else ""


def direct_line(cwd, default):
    """The line for a run on the direct-commit path, before it works: with another platform than this machine's in the list
    it cannot push, for no other machine sees its commits. "" when it can, or when the file cannot be used."""
    try:
        others = [name for name, _ in platforms(cwd, f"{REF}{default}", default) if name != platformname.here()]
    except Stop:
        return ""
    return (f"→ Platforms: this run cannot finish on the direct-commit path: its commits have to pass on {' and '.join(others)} first, "
            "and no other machine sees them before the push. A pull request is needed: run it with --pr") if others else ""


def line(word, why, cwd=None):
    """The one line a run prints about it before it begins. `cwd`: a working tree, in which a file that is not on origin is
    pointed out (the person who wrote it may think that it counts)."""
    then = {MERGE: "it keeps no run from merging", HOLD: "a run stops at verified here; a person merges or pushes",
            UNREADABLE: "a run stops at verified as long as that is so"}[word]
    only_here = cwd is not None and why.startswith("there is no") and os.path.lexists(os.path.join(cwd, *PATH.split("/")))
    return f"→ Repository setting: {why} — {then}" + ("; the one in this working tree does not count before it is there" if only_here else "")
