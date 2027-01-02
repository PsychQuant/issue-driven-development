#!/usr/bin/env python3
"""evidence.py — an issue that asks for a source behind every factual statement (#625).

    evidence.py mode [--flag VALUE] [--repo R [--issue N]] [--cwd DIR] [--json]
    evidence.py label --repo R
    evidence.py gate --repo R --issue N [--flag VALUE] [--cwd DIR]
    evidence.py rows add --file FILE                                             < issue body   > the new body
    evidence.py rows set --row N --status sourced|withdrawn [--pointer POINTER]  < issue body   > the new body
    evidence.py pointers --cwd DIR                                               < text

The modes, the five kinds of source and how each is written, the table and what each skill does are in
references/evidence-modes.md. The judgement is lib/evidencemode.py, which close-stage.py reads too.

mode      the first of: --flag (an empty one is none), the label `evidence:sourced` of issue N, `evidence_mode` of the
          configuration in effect in DIR or in the main folder it was made from, `credible`. `credible` prints nothing;
          `sourced` prints `→ evidence mode: sourced (flag|label|config)`. --json prints both, with the place.
          Exit 2: another value, and both valid ones are named. 3: the labels or the configuration cannot be read; the
          caller stops, it does not go on as `credible`.
label     prints the name of the label once the repository has it, and makes it when it is not there. Exit 1: it is not
          there and could not be made; the issue is made without it, and stderr says what that means.
gate      reads the issue once, and in `sourced` names every row of `### Unsourced claims` that is not settled. Exit 0: none,
          no table, or `credible` (then nothing is printed). 1: there is one. 2 and 3 as for mode.
rows add  FILE is a JSON list of {"claim": "…", "why": "…"}. Each becomes a row with the status `open`, behind the last
          row; a new table goes above the `---` of `## Current Status`, or to the end. A claim that is open in the table
          already is not added again.
rows set  gives row N (counted from 1 over the table) the status with the date of today.
          Both change the table only, all or nothing. Exit 2: a wrong call, or a pointer that is none of the five forms or
          names a path of one machine. 3: the table cannot be read, or its place cannot be told. 4: no such row.
pointers  one JSON line for each pointer: result (`ok`, `broken`, `open it`), kind, pointer, line, and why. Exit 0.
"""
import argparse
import datetime
import json
import os
import re
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(HERE, "lib"))
import evidencemode as em  # noqa: E402
import gh_rest  # noqa: E402


def cmd_mode(a):
    mode, where = em.resolve(a.flag, a.repo, a.issue, a.cwd)
    if a.json:
        print(json.dumps({"mode": mode, "from": where}))
    elif mode != em.MODES[0]:
        print(f"→ evidence mode: {mode} ({where})")
    return 0


def cmd_label(a):
    labels = em.script("issue-labels")
    host, repo = gh_rest.split_repo(a.repo)
    state, said = labels.lookup(em.LABEL, host, repo)
    if state == labels.MISSING:
        try:
            made = gh_rest.run_gh(["api", f"repos/{repo}/labels", "-X", "POST", "-f", f"name={em.LABEL}", "-f", "color=5319e7",
                                   "-f", "description=Every factual statement needs a source (IDD)"] + (["--hostname", host] if host else []))
            said = (made.stderr or "").strip()
        except gh_rest.GhError as exc:
            said = str(exc)
        state, name = labels.lookup(em.LABEL, host, repo)
        said = name if state == labels.EXISTS else said
    if state == labels.EXISTS:
        print(said)
        return 0
    print(f"⚠ evidence: the label {em.LABEL} is not in the repository and could not be made ({said}). Nothing on the issue says "
          "that it asks for sources: give --evidence sourced to every later call for it.", file=sys.stderr)
    return 1


def cmd_gate(a):
    labels, body = em.read_issue(a.repo, a.issue)
    mode, _ = em.resolve(a.flag, a.repo, labels=labels, cwd=a.cwd)
    if mode == em.MODES[0]:
        return 0
    left = em.open_rows(body)
    for line in left:
        print(line)
    if left:
        print(f"✗ #{a.issue} asks for a source behind every statement, and {len(left)} row(s) of `{em.HEADING}` are not settled. "
              f"Find the source, or withdraw the statement, and settle each row with a date ({em.REFERENCE}).", file=sys.stderr)
    return 1 if left else 0


def one_cell(text):
    """Text for one cell of a table: a bar is escaped, and every run of white space is one blank."""
    return re.sub(r"\\*\|", r"\\|", " ".join(text.split()))


def read_claims(path):
    form = 'the file is not a JSON list of {"claim": "…", "why": "…"}'
    try:
        with open(path, encoding="utf-8-sig") as fh:
            claims = json.load(fh)
    except (OSError, ValueError) as exc:
        raise em.Refused(2, f"{form}: {exc}")
    if not isinstance(claims, list) or not claims:
        raise em.Refused(2, form)
    for i, c in enumerate(claims, 1):
        if not isinstance(c, dict) or set(c) != {"claim", "why"} or not all(isinstance(v, str) and v.strip() for v in c.values()):
            raise em.Refused(2, f"{form}: entry {i}")
        for kind, inner, whole in (p for v in c.values() for p in em.find(" ".join(v.split()))):
            if em.form_error(kind, inner):
                raise em.Refused(2, f"entry {i}: {whole}: {em.form_error(kind, inner)}")
    return [(one_cell(c["claim"]), one_cell(c["why"])) for c in claims]


def add(body, claims):
    lines, plain = em.script("clarity-rows").split_lines(body)
    heads, rows, _ = em.table(plain)
    held = {em.cell(row, "claim") for row in rows if em.unsettled(row)}
    claims = [c for c in dict.fromkeys(claims) if c[0] not in held]
    if not claims:
        return body
    new = [f"| {n} | {claim} | {why} | open |" for n, (claim, why) in enumerate(claims, len(rows) + 1)]
    if heads:
        if not rows:   # the heading, and a table without a row or none at all
            raise em.Unreadable(f"`{em.HEADING}` is there and its table has no row: take the heading out, or write the first row by hand")
        at = rows[-1]["line"] + 1
        return "\n".join(lines[:at] + new + lines[at:])
    return placed(body, f"{em.HEADING}\n\n{em.HEADER}\n" + "\n".join(new))


def placed(body, block):
    """The body with the block above `## Current Status`, where /idd-update keeps it, or at the end."""
    try:
        new = em.script("attach-upload").above_status(body, block)
    except ImportError:
        raise em.Refused(3, "no python3 on PATH has markdown-it-py (scripts/requirements-egress.txt)")
    if new is not None:
        return new
    if re.search(r"(?m)^## Current Status\r?$", body):
        raise em.Refused(3, "the body has a `## Current Status` line, and the place above it cannot be told: write the table by hand")
    return body.rstrip("\r\n") + ("\n\n" if body.strip() else "") + block + "\n"


def settle(body, n, status, pointer):
    rows_py = em.script("clarity-rows")
    lines, plain = rows_py.split_lines(body)
    heads, rows, _ = em.table(plain)
    if not heads:
        raise em.Refused(3, f"the body has no `{em.HEADING}`")
    if not 1 <= n <= len(rows) or rows[n - 1]["status"] >= len(rows[n - 1]["cells"]):
        raise em.Refused(4, f"row {n} does not exist or has no Status cell; the table has " + (f"rows 1..{len(rows)}" if rows else "no rows"))
    row = rows[n - 1]
    a, b = rows_py.cell_spans(plain[row["line"]])[row["status"]]
    value = f"{status} {datetime.date.today().isoformat()}" + (f": {one_cell(pointer)}" if pointer else "")
    lines[row["line"]] = lines[row["line"]][:a] + f" {value} " + lines[row["line"]][b:]
    return "\n".join(lines)


def cmd_rows(a):
    body = sys.stdin.buffer.read().decode("utf-8", "surrogateescape")
    try:
        if a.what == "add":
            new = add(body, read_claims(a.file))
        else:
            if (a.status == "sourced") != bool(a.pointer):
                raise em.Refused(2, "sourced takes a --pointer, and withdrawn takes none")
            if a.pointer:
                found = list(em.find(a.pointer))
                why = em.form_error(*found[0][:2]) if len(found) == 1 else "not one pointer"
                if why or a.pointer.strip("` ") != found[0][2]:
                    raise em.Refused(2, f"{a.pointer}: {why or 'there is text around the pointer'} ({em.REFERENCE})")
            new = settle(body, a.row, a.status, a.pointer)
    except em.Unreadable as why:
        raise em.Refused(3, str(why))
    sys.stdout.buffer.write(new.encode("utf-8", "surrogateescape"))
    return 0


def cmd_pointers(a):
    for p in em.pointers(sys.stdin.buffer.read().decode("utf-8", "replace"), a.cwd):
        print(json.dumps(p, ensure_ascii=False))
    return 0


def main(argv):
    parser = argparse.ArgumentParser(prog="evidence.py")
    sub = parser.add_subparsers(dest="command", required=True)
    number = lambda text: text if re.fullmatch(r"[1-9][0-9]*", text) else parser.error(f"{text!r} is not an issue number")  # noqa: E731
    for name in ("mode", "gate"):
        p = sub.add_parser(name)
        p.add_argument("--flag")
        p.add_argument("--repo", required=name == "gate")
        p.add_argument("--issue", type=number, required=name == "gate")
        p.add_argument("--cwd", default=".")
        if name == "mode":
            p.add_argument("--json", action="store_true")
    sub.add_parser("label").add_argument("--repo", required=True)
    rows = sub.add_parser("rows").add_subparsers(dest="what", required=True)
    rows.add_parser("add").add_argument("--file", required=True)
    p = rows.add_parser("set")
    p.add_argument("--row", required=True, type=int)
    p.add_argument("--status", required=True, choices=em.STATUSES[1:])
    p.add_argument("--pointer")
    sub.add_parser("pointers").add_argument("--cwd", required=True)
    a = parser.parse_args(argv)
    if getattr(a, "cwd", None) is not None and not os.path.isdir(a.cwd):
        parser.error(f"--cwd is not a directory: {a.cwd}")
    if a.command == "mode" and not a.flag and not a.repo:
        parser.error("without --flag the repository is needed (--repo)")
    sys.stdout.reconfigure(encoding="utf-8")   # the same text in any locale
    try:
        return {"mode": cmd_mode, "label": cmd_label, "gate": cmd_gate, "rows": cmd_rows, "pointers": cmd_pointers}[a.command](a)
    except (em.Refused, gh_rest.GhError) as exc:
        print(f"✗ evidence: {exc}. Nothing was changed.", file=sys.stderr)
        return getattr(exc, "code", 2)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
