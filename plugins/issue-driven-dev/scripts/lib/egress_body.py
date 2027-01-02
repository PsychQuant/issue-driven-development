#!/usr/bin/env python3
"""egress_body.py — the body bytes of one gh-egress.sh call (#416, capability cloud-session-runtime).

  snapshot SRC DST   copy a body file once into DST, a private file of the wrapper. Every gate scans the copy and the copy
                     is what is sent, so nothing can change between the scan and the send. Exit 12, with the reason on
                     stderr, for anything but a regular file of UTF-8 text without NUL bytes, and for a device path.
  visible            stdin without the characters nobody sees (white space, control, format and filler characters):
                     what the empty-body guard counts
  identifiers [A,B]  the email addresses and Message-ID headers of stdin (#355) and its home paths of Linux and Windows,
                     up to the account name (#953), one per line, without the ones the argument names (comma-separated,
                     case ignored). Exit 0 when there are none, 1 when there are.
                     Not counted, a closed list: `…@users.noreply.github.com` and `noreply@github.com`; the reserved
                     documentation names (example.com, example.org, example.net and their subdomains; the top-level
                     names example, test, invalid, localhost); `git@host:` with a path right after the colon
                     (an scp-style remote; `git@host: text` is an address); a home path of SHARED_ACCOUNTS. The macOS
                     form is not looked for here: gh-egress.sh refuses it at every level
"""
import os
import re
import stat
import sys
import unicodedata

# letters and marks by category that still show nothing: fillers, the Braille blank, variation selectors
FILLER = re.compile("[͏ᅟᅠ឴឵᠋-᠏⠀ㅤ︀-️ﾠ\U000e0100-\U000e01ef]")


def snapshot(src, dst):
    # by the path as given: on Linux /dev/stdin resolves to the file it was redirected from
    if re.match(r"/+(dev|proc)/", os.path.normpath(os.path.join(os.getcwd(), src)) + "/"):
        return "is a device or process path, not a regular file"
    try:
        fd = os.open(src, os.O_RDONLY | os.O_NONBLOCK)   # O_NONBLOCK: opening a FIFO must not wait for a writer
        with open(fd, "rb") as fh:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                return "is not a regular file"
            data = fh.read()
    except OSError as exc:
        return f"could not be read: {exc.strerror}"
    if b"\x00" in data:   # dropped by a shell variable, which can change Markdown delimiters before the mention scan
        return "contains NUL bytes"
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        return "is not UTF-8 text"
    with open(dst, "xb") as fh:
        fh.write(data)
    return None


def visible(text):
    return "".join(c for c in text if unicodedata.category(c)[0] not in "ZC" and not FILLER.match(c))


EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")
MESSAGE_ID = re.compile(r"(?im)^[ \t>]*message-id[ \t]*:[ \t]*<?([^>\s]+)>?")
RESERVED_HOSTS = ("example.com", "example.org", "example.net")
SCP_PATH = re.compile(r":[A-Za-z0-9_~/.$<{]")   # `<`, `$`, `{`: a placeholder for the owner
RESERVED_TLDS = ("example", "test", "invalid", "localhost")

# #953. `/home` is a web route and a source folder too, so only the start of an absolute path counts: not below a host, a
# folder or a variable, and not an import alias (`@/home`). It does count after `file://` and curl's `=@`, and both forms
# after a compiler's -I and -L and the escaped line end of a log. ASCII classes: a path directly after a Chinese word counts.
# Which forms are missed and which are refused by mistake: capability gh-egress-identifier-net.
# `[/]`: no line here looks like a home path to the scan of the added lines (lib/cloud-session.sh).
# only looked at, not taken: the end of an account can be the drive letter of the next path, when two of them touch
ACCOUNT = r"(?=([A-Za-z0-9_][A-Za-z0-9_.-]*))"
AFTER_LETTER = r"(?<=-[IL])|(?<=\\[nrt])"
LINUX_HOME = re.compile(r"(?:" + AFTER_LETTER + r"|(?<=file://)|(?<==@)|(?<![A-Za-z0-9_.~$}/)\]%@#]))(/home[/])" + ACCOUNT)
# `[\\/]+`: JSON doubles the backslash, and some programs write slashes or mix the two
WINDOWS_HOME = re.compile(r"(?:" + AFTER_LETTER + r"|(?<![A-Za-z0-9]))(?i:([A-Z]:)[\\/]+(Users)[\\/]+)" + ACCOUNT)
# accounts of a CI service, a container image or the system, which name nobody: a closed list (rules/privacy-scrubbing.md)
SHARED_ACCOUNTS = ("user", "runner", "vsts", "circleci", "gitlab-runner", "vscode", "codespace", "gitpod", "node", "jovyan",
                   "linuxbrew", "public", "default", "runneradmin", "vssadministrator", "containeradministrator",
                   "containeruser")


def names_nobody(address, after):
    local, host = address.rsplit("@", 1)
    host = host.lower()
    if host == "users.noreply.github.com" or address.lower() == "noreply@github.com":
        return True
    if host in RESERVED_HOSTS or host.endswith(tuple("." + h for h in RESERVED_HOSTS)):
        return True
    if host.rsplit(".", 1)[-1] in RESERVED_TLDS:
        return True
    return local == "git" and SCP_PATH.match(after) is not None   # git@host:owner/repo.git


def identifiers(text, attested):
    """The findings, each once, kind by kind in order of appearance: (label, value)."""
    found, seen = [], set()

    def add(label, value):
        if value.lower() not in attested and value.lower() not in seen:
            seen.add(value.lower())
            found.append((label, value))
    in_header = set()
    for m in MESSAGE_ID.finditer(text):
        in_header.add(m.group(1).lower())
        add("Message-ID", m.group(1))
    for m in EMAIL.finditer(text):
        address = m.group(0)
        if address.lower() in in_header or names_nobody(address, text[m.end():m.end() + 2]):
            continue
        add("email address", address)
    homes = [(m.group(1), m.group(2)) for m in LINUX_HOME.finditer(text)]
    homes += [(f"{m.group(1)}\\{m.group(2)}\\", m.group(3)) for m in WINDOWS_HOME.finditer(text)]
    for root, account in homes:
        account = account.rstrip(".-")   # the full stop of a sentence
        if account.lower() not in SHARED_ACCOUNTS:
            add("home path", root + account)
    return found


def main(argv):
    if argv[:1] == ["identifiers"] and len(argv) <= 2:
        attested = {a.strip().lower() for a in (argv[1] if len(argv) == 2 else "").split(",") if a.strip()}
        found = identifiers(sys.stdin.buffer.read().decode("utf-8", "replace"), attested)
        for label, value in found:
            sys.stdout.buffer.write(f"{label}: {value}\n".encode("utf-8"))
        return 1 if found else 0
    if len(argv) == 3 and argv[0] == "snapshot":
        reason = snapshot(argv[1], argv[2])
        if reason:
            print(f"✗ gh-egress: REFUSED — --body-file '{argv[1]}' {reason}.", file=sys.stderr)
        return 12 if reason else 0
    if argv == ["visible"]:
        text = sys.stdin.buffer.read().decode("utf-8", "replace")
        sys.stdout.buffer.write(visible(text).encode("utf-8"))
        return 0
    return 14


if __name__ == "__main__":
    for stream in (sys.stderr,):
        stream.reconfigure(errors="backslashreplace")   # the message must not fail in an ASCII locale
    sys.exit(main(sys.argv[1:]))
