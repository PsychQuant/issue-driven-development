"""configcopy.py — the user's .claude/.idd/local.json, taken along into a clone IDD makes (#843, #856).

Two helpers make a clone in which a pipeline runs: idd-clone.py (the second session of an issue) and rest-queue.py (the
directory of each issue of a rest run). The file is untracked, so a clone does not have it, and the CI gate reads no
folder above the clone. Both take the whole file along through this module, so that a run in the clone reads the
settings a run in the main folder reads, and neither can skip a condition the other checks.

    read(root, uid, run_git) -> ("none", None) | ("refused", reason) | ("ok", (the file's bytes, its top-level keys))
        `root` is the main folder. Whether the file is the user's own untracked one is lib/configsource.py's answer
        (#841). Besides: at most 1 MiB, a JSON object, and `ci`, when it has one, an object.
    write(folder_fd, raw, run_git) -> None, or why it was not written
        `folder_fd` holds the clone open; `run_git` answers for that clone (its root argument is "."). `.claude` and
        `.claude/.idd` must be real folders or absent, `local.json` neither tracked nor already there. No path is
        followed: every step is made in the folder held open. The file is written so that the gate accepts it (not
        writable by group or others). The caller has written the exclude line of the clone before; whether git really
        ignores the file is asked here, before it is written and again after: a rule in the repository's own .gitignore
        wins over .git/info/exclude, and the user's settings could then be committed with the work (review of PR #869).
        A copy git would list is taken away again.
"""
import json
import os
import stat

import configsource

MAX_BYTES = 1 << 20
NOFOLLOW = getattr(os, "O_NOFOLLOW", 0)
FOLDER = os.O_RDONLY | getattr(os, "O_DIRECTORY", 0) | NOFOLLOW


def read(root, uid, run_git):
    try:
        current = configsource.check(root, uid, run_git)
    except configsource.Refused as no:
        return ("none", None) if no.code == "missing" else ("refused", no.text())
    try:
        fd = os.open(current, os.O_RDONLY | NOFOLLOW)
        with os.fdopen(fd, "rb") as fh:
            raw = fh.read(MAX_BYTES + 1)
        cfg = json.loads(raw.decode("utf-8")) if len(raw) <= MAX_BYTES else None
    except (OSError, ValueError):
        cfg = None
    if not isinstance(cfg, dict):
        return "refused", "it cannot be read as a JSON object"
    if "ci" in cfg and not isinstance(cfg["ci"], dict):
        return "refused", "ci is not an object"
    return "ok", (raw, sorted(cfg))


NOT_IGNORED = (f"git would not ignore {configsource.CONFIG_REL} in the clone (a .gitignore of the repository un-ignores it), "
               "so the settings could be committed")


def write(folder_fd, raw, run_git):
    rel = configsource.CONFIG_REL
    try:
        configsource.untracked(".", run_git)
    except configsource.Refused as no:
        return no.text() + " in the clone"
    if run_git(".", "check-ignore", "-q", "--", rel)[0] != 0:
        return NOT_IGNORED
    held = os.dup(folder_fd)
    try:
        for part in configsource.CONFIG_PARTS[:-1]:
            try:
                os.mkdir(part, 0o700, dir_fd=held)
            except FileExistsError:
                pass
            except OSError as exc:
                return f"could not make {part} in the clone ({exc.strerror})"
            try:
                below = os.open(part, FOLDER, dir_fd=held)
            except OSError:
                return f"{part} in the clone is not a plain folder"
            os.close(held)
            held = below
            if ".git" in os.listdir(held):
                return f"{part} in the clone is not a plain folder"
            mode = stat.S_IMODE(os.fstat(held).st_mode)
            if mode & 0o022:
                os.fchmod(held, mode & ~0o022)   # the gate refuses a folder others can write
        try:
            fd = os.open(configsource.CONFIG_PARTS[-1], os.O_WRONLY | os.O_CREAT | os.O_EXCL | NOFOLLOW, 0o600, dir_fd=held)
        except FileExistsError:
            return f"the clone already has a {configsource.CONFIG_REL}"
        with os.fdopen(fd, "wb") as fh:
            fh.write(raw)
        code, listed, _ = run_git(".", "status", "--porcelain", "--untracked-files=all", "--", rel)
        if code != 0 or listed.strip():
            os.unlink(configsource.CONFIG_PARTS[-1], dir_fd=held)
            return NOT_IGNORED
    except OSError as exc:
        return f"could not write the clone's config ({exc.strerror})"
    finally:
        os.close(held)
    return None
