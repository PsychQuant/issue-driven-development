"""stoplog.py — the stop-mode record: where the file is, how it is opened, and how one line is added to it (#603, #622).

close-stage.py init writes the start of a run there, stop-mode-log.py append what its verify loop came to. Both use this
module: stop-mode-log.py imports close-stage.py, so close-stage.py cannot import stop-mode-log.py.
"""
import json
import os
import stat


def record_path():
    return os.environ.get("IDD_STOP_LOG") or os.path.join(os.path.expanduser("~"), ".claude", ".idd",
                                                          "stop-mode-runs.jsonl")


def about(st):
    """What every line says about its run, from the run state close-stage.py keeps. `run_id` is the run (#622): two runs of
    one issue can begin in the same second."""
    return {"run_id": st.get("run_id"), "repo": st.get("repo"), "issue": st.get("issue"), "created_at": st.get("created_at"),
            "mode": st.get("verify_stop"), "interaction": st.get("interaction"), "review": bool(st.get("review")),
            "in_chain": bool(st.get("in_chain"))}


def reading(path):
    """The record open for reading, as bytes. A symbolic link at its path is not followed, as in `add`, and nothing but a
    regular file is read, so a FIFO there is not waited on. OSError when it cannot be read (FileNotFoundError: no record)."""
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0))
    if not stat.S_ISREG(os.fstat(fd).st_mode):
        os.close(fd)
        raise OSError("it is not a regular file")
    return os.fdopen(fd, "rb")


def add(line):
    """Append `line` to the record; OSError when it cannot be written."""
    path = record_path()
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    # the user's own record: 0600 when created, and a symbolic link at its path is not followed
    fd = os.open(path, os.O_RDWR | os.O_APPEND | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
    with os.fdopen(fd, "a+b") as fh:
        # a last line without its newline (an interrupted write, a hand edit) would swallow this one
        fh.seek(0, os.SEEK_END)
        lead = b""
        if fh.tell():
            fh.seek(-1, os.SEEK_END)
            lead = b"" if fh.read(1) == b"\n" else b"\n"
        fh.write(lead + (json.dumps(line, ensure_ascii=False) + "\n").encode("utf-8"))
