#!/usr/bin/env python3
"""egress_body.py — the body bytes of one gh-egress.sh call (#416, capability cloud-session-runtime).

  snapshot SRC DST   copy a body file once into DST, a private file of the wrapper. Every gate scans the copy and the copy
                     is what is sent, so nothing can change between the scan and the send. Exit 12, with the reason on
                     stderr, for anything but a regular file of UTF-8 text without NUL bytes, and for a device path.
  visible            stdin without the characters nobody sees (white space, control, format and filler characters):
                     what the empty-body guard counts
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


def main(argv):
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
