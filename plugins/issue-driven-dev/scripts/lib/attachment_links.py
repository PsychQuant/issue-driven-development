#!/usr/bin/env python3
"""attachment_links.py — the attachment links in the text of an issue, for process-attachments.sh.

usage: attachment_links.py ISSUE_HOST < text

Prints one line a link, sorted, each once. A host name has no letter case: URL is printed with its host in lower
case, so the caller picks the token by the same name that was judged here. Only these three words, no fourth is inferred:
  get URL      an attachment: it may be requested, with the token of its host
  unsafe URL   it begins like an attachment, but its path leads elsewhere: never requested
  unread URL   it looks like an attachment and is not fetched here

An issue body is written by anyone, and a request carries a token. So the path is read segment by segment, and what
is requested is a closed list of shapes with their exact number of segments (a query or fragment does not count):
  github.com and ISSUE_HOST   /user-attachments/files/N/NAME
                              /user-attachments/assets/ID, or with a NAME after it
                              /OWNER/REPO/files/N/NAME
                              /OWNER/REPO/releases/download/TAG/NAME
  github.com only             /OWNER/REPO/assets/N/ID   (what the web page wrote until 2023)
  (private-)user-images.githubusercontent.com   /USER/NAME

unsafe is a link with one of those beginnings in whose path a segment, percent-decoded, is `.` or `..`, or holds `/`
or a backslash. An HTTP client or a server may resolve those, and then the path that is asked is not the one read here.

unread is exactly: a link with one of those beginnings and another number of segments; a /releases/download/ link on
any other host; on an ISSUE_HOST that is not github.com, /storage/user/N/files/… and /OWNER/REPO/assets/N/….
"""
import re
import sys
from urllib.parse import unquote

IMAGE_HOSTS = ("user-images.githubusercontent.com", "private-user-images.githubusercontent.com")
# `<`, `>`, quotes and `)` end a link: an autolink, an HTML attribute and a markdown link each leave one behind it.
LINK = re.compile(r"""(?i:https)://([A-Za-z0-9.:-]+)/([^)<>"'\s]+)""")
NUMBER = re.compile(r"[0-9]+")


def begins_like_one(host, segs):
    """The shape this path begins with, as its exact segment counts, or None."""
    if segs[0] == "user-attachments" and len(segs) > 2:
        return {"files": (4,), "assets": (3, 4)}.get(segs[1])
    if len(segs) > 4 and (segs[2] == "files" or (segs[2] == "assets" and host == "github.com")) and NUMBER.fullmatch(segs[3]):
        return (5,)
    if len(segs) > 5 and segs[2:4] == ["releases", "download"]:
        return (6,)
    return None


def leads_elsewhere(seg):
    plain = unquote(seg)
    return plain in (".", "..") or "/" in plain or "\\" in plain


def judge(host, path, issue_host):
    """get | unsafe | unread, or None for a link that is no attachment."""
    segs = re.split(r"[?#]", path, maxsplit=1)[0].split("/")
    if host in IMAGE_HOSTS:
        counts = (2,)
    elif host in ("github.com", issue_host):
        counts = begins_like_one(host, segs)
    else:
        counts = None
    if counts:
        if any(leads_elsewhere(s) for s in segs):
            return "unsafe"
        numbered = segs[:2] != ["user-attachments", "files"] or NUMBER.fullmatch(segs[2])
        return "get" if len(segs) in counts and all(segs) and numbered else "unread"
    if host not in ("github.com", issue_host):
        return "unread" if len(segs) > 5 and segs[2:4] == ["releases", "download"] else None
    if host != "github.com":
        if segs[:2] == ["storage", "user"] and len(segs) > 4 and segs[3] == "files":
            return "unread"
        if len(segs) > 4 and segs[2] == "assets" and NUMBER.fullmatch(segs[3]):
            return "unread"
    return None


def scan(text, issue_host):
    """Return sorted (normalized URL, verdict) pairs; no network operations."""
    found, issue_host = set(), issue_host.lower()
    for m in LINK.finditer(text):
        path = re.sub(r"[.,;:!?]\Z", "", m[2])   # one mark of the sentence; a wrong cut is a loud 404
        host = m[1].lower()
        word = judge(host, path, issue_host) if path else None
        if word:
            found.add((f"https://{host}/{path}", word))
    return sorted(found)


def main(argv):
    if len(argv) != 1:
        print("usage: attachment_links.py ISSUE_HOST < text", file=sys.stderr)
        return 2
    text = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    out = "".join(f"{word} {url}\n" for url, word in scan(text, argv[0]))
    sys.stdout.buffer.write(out.encode("utf-8", "surrogateescape"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
