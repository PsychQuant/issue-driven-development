#!/usr/bin/env python3
"""idd-edit-helper.py — Robust runtime support for /idd-edit skill.

Python reimplementation of the failed bash helper (R1/R2/R3 on PR #153)
per issue #155. Bash proved to be the wrong layer for this adversarial
parsing/enforcement load — each round introduced new bugs. Python
(argparse-style manual parser + os.path.realpath + html escaping) eliminates
the bug classes *by construction*.

Subcommands:
  parse-args <args...>         — Parse /idd-edit flags, run R4 + body-file
                                 gates, emit shell-eval'able assignments on
                                 stdout (KEY=value lines, bash %q-quoted).
  validate-target <comment-id> <repo> <override> [<mode>]
                               — Enforce R5: refuse an author who is not OWNER,
                                 a bot, or the gh user, unless
                                 --override-user-content is active. With mode
                                 --correct only the gh user's own content
                                 passes (#351), and no verify report (#538).
  section-replace <input-file> <heading-line> <replacement-file>
                               — Replace a named markdown section, level-aware,
                                 CRLF-safe. Emits modified body to stdout.
  emit-audit-marker <kind> <key=value>...
                               — Emit HTML-comment audit marker with safe
                                 escaping (no breakout, no attribute injection).
  check-correction <old-file> <section-heading|-> <new-file>
                               — Refuse a --correct replacement that touches a
                                 protected region (#351).
  compose-correction <old-file> <section-heading|-> <body-file> <marker>
                               — Print the full corrected body that is both
                                 previewed and written (#351).
  archive <comment|issue> <id> --from-file <path> --repo <owner/repo>
                               — Write the prior text to the correction
                                 archive; print only the backup id (#351).
  restore <backup-id> --repo <owner/repo> [--shown <digest>]
                               — PATCH a target back to its archived text
                                 without displaying it (#351). In a cloud session
                                 the hold and the privacy line are asked first
                                 (#778, #958), and nothing is restored when
                                 nobody attends it.
  scrub-tier <owner/repo>      — Print the privacy tier of a repository.

Exit codes:
  0  — success
  1  — generic error
  2  — usage error (missing/invalid args)
  3  — R4 gate refused (--replace missing --scope/--section)
  4  — R5 gate refused (author is neither OWNER, a bot, nor you; no
       --override-user-content), or --correct on anyone else's content or
       on a verify report (#538);
       correct-prepare / correct-apply: not done (RESULT= / REASON= say why);
       restore, cloud session: held back (#958)
  5  — --body-file unreadable / refused
  6  — check-correction refused a protected region
  7  — archive: refused (not a git work tree / path not ignored / write
       failed); correct-apply: written but not confirmed on read-back
  8  — the pinned Markdown parser (markdown-it-py 4.0.0) is missing or differs
  9  — the --section heading occurs more than once (section-ambiguous)

Each subcommand prints diagnostics to stderr; stdout is reserved for
machine-parseable output (eval lines / extracted text / markers).
"""

import datetime
import html
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from collections import Counter
import unicodedata

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
import cloudsession  # noqa: E402  (is this a Claude Code cloud session, #416)
import mainworktree  # noqa: E402  (where the main working tree is, #865)
import parser_python  # noqa: E402  (a python3 that has the Markdown parser, #580)

# ── R4/R5 helpful messages (constants, must match bash reference substrings) ──
R4_MSG = (
    "Refuse: --replace requires --scope whole-comment OR --section <heading> "
    "(action-scoped discipline per plugins/issue-driven-dev/rules/append-vs-modify.md "
    "spec Requirement 4)"
)
CORRECT_SCOPE_MSG = (
    "Refuse: --correct requires --scope whole-comment OR --section <heading> "
    "(an issue:<N> target accepts --section only; #351)"
)
R5_MSG_TEMPLATE = (
    "Refuse: comment {cid} was authored by {login} (author_association={assoc}, "
    "neither OWNER, a bot, nor you) and is verbatim-preserve per IC_R007; pass "
    '--override-user-content --reason="..." to explicitly modify user content '
    "(spec Requirement 5)"
)


def err(msg):
    """Print a diagnostic line to stderr."""
    print(msg, file=sys.stderr)


# ───────────────────────────────────────────────────────────────────────
# bash `printf %q` faithful reimplementation (single-line values)
# ───────────────────────────────────────────────────────────────────────
# The test runner asserts substrings against the bash-shaped output, e.g.
#   BODY_INPUT=hello\ world      (fixture 07)
#   REASON=errata\ clarification\ per\ IDD\ discipline  (fixture 13)
#   BODY_INPUT=safe\ content     (fixture 23)
# so single-line values are emitted in bash `%q` form. The empty string is
# rendered as ''. For multiline values (fixture 06) we deliberately emit the
# raw value so per-line substrings (`line 1`, `line 2`, `backtick`) match —
# this is the bug the bash reference had (it `%q`-escaped newlines into a
# single line, breaking the substring assertions).

# Characters bash `%q` leaves unescaped in the "no-quoting-needed" word form.
_BASH_Q_SAFE = set(
    "abcdefghijklmnopqrstuvwxyz"
    "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    "0123456789"
    "_-./:@%+,"
)
# '=' is deliberately absent: zsh expands `=cmd` at the start of a word and
# after ':' in an assignment value (verify #351 rounds 2 and 3).


def bash_quote(value):
    """Reproduce `printf %q` for a single-line value (no newlines).

    Newlines are handled by the caller (multiline path emits raw).
    """
    if value == "":
        return "''"
    out = []
    for ch in value:
        if ch in _BASH_Q_SAFE:
            out.append(ch)
        elif ch == "\t":
            out.append("$'\\t'")
        elif ch == "\r":
            out.append("$'\\r'")
        else:
            # Backslash-escape everything else (matches bash for the
            # shell-metacharacter / whitespace cases the fixtures exercise:
            # space, $, ", ', \, `, ;, |, &, (, ), *, #, ~, etc.)
            out.append("\\" + ch)
    return "".join(out)


def emit_assignment(key, value):
    """Print one shell-eval'able assignment line.

    Single-line values use bash `%q` quoting; multiline values are emitted
    raw so that downstream substring assertions on individual lines match.
    """
    # Control characters go through ANSI-C quoting too: bash command
    # substitution drops a NUL, so `\<NUL>;` from the backslash form collapsed
    # into `\;` + a live `;` under eval (verify #351 round 3).
    if "\n" in value or any(ord(ch) < 0x20 or ord(ch) >= 0x7F for ch in value):
        # ANSI-C quoting ($'...'). The raw form this replaced (KEY=<line0>
        # newline <line1>...) made `eval` run every line after the first as a
        # shell command — `$(...)` and backticks in a body file executed — and
        # left KEY unset (verify #351 round 1). Lines stay readable inside the
        # quote, so fixture 06's per-line substrings still match.
        print(f"{key}={ansi_c_quote(value)}")
    else:
        print(f"{key}={bash_quote(value)}")


def _shell_word(value):
    """One value as a shell word that evals back to itself in bash and zsh."""
    if "\n" in value or any(ord(ch) < 0x20 or ord(ch) >= 0x7F for ch in value):
        return ansi_c_quote(value)
    return bash_quote(value)


def ansi_c_quote(value):
    """bash $'...' quoting: every byte round-trips through eval, nothing expands."""
    out = []
    for ch in value:
        if ch == "\\":
            out.append("\\\\")
        elif ch == "'":
            out.append("\\'")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif ord(ch) < 0x20 or ord(ch) == 0x7F:
            out.append("\\x%02x" % ord(ch))
        elif ord(ch) > 0x7F:
            # Raw multibyte text is read per the shell's locale; in zh_TW.Big5 a
            # trail byte 0x5C is a backslash to zsh (verify #351 round 4). Byte
            # escapes rebuild the exact UTF-8 bytes whatever the locale.
            out.extend("\\x%02x" % b for b in ch.encode("utf-8"))
        else:
            out.append(ch)
    return "$'" + "".join(out) + "'"


# ───────────────────────────────────────────────────────────────────────
# --body-file path safety (THE critical gate — closes R3 5-way bypass)
# ───────────────────────────────────────────────────────────────────────
# Canonicalize with os.path.realpath FIRST, then prefix-check the CANONICAL
# path. NEVER string-prefix-match the raw input — that is exactly how the R3
# bypasses worked (`//etc/passwd`, `/tmp/../etc/passwd`, `../../etc/passwd`,
# symlinks into refused dirs all defeat raw-string matching but collapse to a
# refused canonical path).
#
# Returns: (ok: bool, exit_code: int). ok=True → proceed; ok=False → refuse
# with the already-printed stderr message and the given exit code.

# Absolute system path prefixes that are always refused.
_REFUSED_SYSTEM_PREFIXES = (
    "/etc",
    "/var",
    "/sys",
    "/proc",
    "/private/etc",
    "/private/var",
)

# Credential directory basenames refused under $HOME (and, defensively,
# anywhere — a realpath landing in any user's ~/.ssh is sensitive).
_REFUSED_CREDENTIAL_DIRS = (
    ".ssh",
    ".aws",
    ".gnupg",
    ".kube",
    ".docker",
)


def _path_is_under(canonical, prefix):
    """True if canonical == prefix or canonical is strictly under prefix.

    Component-aware: `/etc` matches `/etc/passwd` and `/etc` but NOT
    `/etcetera`. Both args are already absolute (realpath output / abs prefix).
    """
    prefix = prefix.rstrip("/")
    if canonical == prefix:
        return True
    return canonical.startswith(prefix + "/")


def _under_folded(path, prefix):
    """_path_is_under, ignoring letter case: APFS, macOS's default, opens
    ~/.SSH/x as ~/.ssh/x, and realpath keeps the case it was given (verify
    #351 round 10)."""
    return _path_is_under(path.casefold(), prefix.casefold())


def _homes():
    """HOME and the account's home directory: overriding or unsetting HOME
    must not move the credential directories out of reach (verify #351 round 11)."""
    homes = [os.environ.get("HOME", "")]
    try:
        import pwd
        homes.append(pwd.getpwuid(os.getuid()).pw_dir)
    except (ImportError, KeyError):
        pass
    return [h for h in dict.fromkeys(homes) if h]


def _gh_config_dirs():
    """Where gh may keep its token store (hosts.yml), found the way gh finds
    it: GH_CONFIG_DIR, then $XDG_CONFIG_HOME/gh, then ~/.config/gh. All of
    them are refused, not only the one gh uses now (verify #351 round 10)."""
    dirs = [os.environ.get("GH_CONFIG_DIR", "")]
    if os.environ.get("XDG_CONFIG_HOME"):
        dirs.append(os.path.join(os.environ["XDG_CONFIG_HOME"], "gh"))
    dirs += [os.path.join(home, ".config", "gh") for home in _homes()]
    # as named and as resolved, like the path compared with them (/tmp is a
    # link on macOS)
    return [form(d) for d in dirs if d for form in (os.path.abspath, os.path.realpath)]


def _user_tmp_roots():
    """The user's own temporary directories: the one of this process (TMPDIR),
    and on macOS the one the system gives the account (/var/folders/<..>/T),
    whatever TMPDIR is. A caller in another environment, outside a sandbox for
    one, writes its body file in the second (#801)."""
    roots = [tempfile.gettempdir()]
    if sys.platform == "darwin":
        try:
            roots.append(os.confstr(65537) or "")   # _CS_DARWIN_USER_TEMP_DIR, which Python does not name
        except (OSError, ValueError):
            pass
    return [os.path.realpath(r) for r in roots if r]


def validate_body_file_path(raw_path):
    """Refuse sensitive system/credential paths for --body-file.

    Canonicalizes the raw input first, then checks the canonical path against
    refused prefixes. Honors the IDD_EDIT_HELPER_ALLOW_UNSAFE_BODY_FILE=1
    escape hatch, except for gh's token store. Returns (ok, exit_code).
    """
    # Canonicalize FIRST. realpath resolves `..`, duplicate slashes, and
    # symlinks against the real filesystem, collapsing every bypass vector
    # to its true target before we inspect it.
    canonical = os.path.realpath(raw_path)
    # A link inside a credential directory is refused by the name it was given
    # as well as by what it resolves to (verify #351 round 11).
    named = (os.path.abspath(raw_path), canonical)

    # gh's own token store is never a body, escape hatch or not (#351 rounds 9–10)
    if any(_under_folded(path, d) for path in named for d in _gh_config_dirs()):
        err(f"ERROR: --body-file refuses credential path: {raw_path}")
        return False, 5

    # Escape hatch (documented advanced use).
    if os.environ.get("IDD_EDIT_HELPER_ALLOW_UNSAFE_BODY_FILE") == "1":
        return True, 0

    # The user's own temporary directory is not a system path, even where it
    # lives under /var (macOS: /var/folders/<..>/T). Refusing it made every
    # idd-edit working copy unreadable to `archive` on macOS (verify #351
    # round 4). Only a directory strictly below it counts, and only when the
    # temp root is not itself one of the refused roots.
    tmp_roots = [r for r in _user_tmp_roots() if r not in ("/",) + _REFUSED_SYSTEM_PREFIXES]
    in_user_tmp = any(canonical != r and _path_is_under(canonical, r) for r in tmp_roots)

    # Refuse sensitive absolute system paths (component-aware prefix match).
    for prefix in () if in_user_tmp else _REFUSED_SYSTEM_PREFIXES:
        if _under_folded(canonical, prefix):
            err(f"ERROR: --body-file refuses sensitive system path: {raw_path}")
            if tmp_roots:
                err("       A file in your own temporary directory is accepted: " + ", ".join(dict.fromkeys(tmp_roots)))
            err(
                "       Use IDD_EDIT_HELPER_ALLOW_UNSAFE_BODY_FILE=1 to "
                "override (audit your reason)."
            )
            return False, 5

    # Refuse credential directories. Check by path component so a realpath
    # landing in any `.ssh` / `.aws` / ... directory is caught regardless of
    # which home it lives under.
    for cred in _REFUSED_CREDENTIAL_DIRS:
        for path in named:
            if cred.casefold() not in path.casefold().split(os.sep):
                continue
            # Only refuse credential dirs under a home directory: matches the
            # bash reference's $HOME/.ssh/* etc. scope while staying robust to
            # symlinks that resolve into the real home.
            if any(
                _under_folded(path, os.path.join(home, cred))
                or _under_folded(path, os.path.realpath(home))
                for home in _homes()
            ):
                err(f"ERROR: --body-file refuses credential path: {raw_path}")
                err(
                    "       Use IDD_EDIT_HELPER_ALLOW_UNSAFE_BODY_FILE=1 to "
                    "override (audit your reason)."
                )
                return False, 5

    return True, 0


def _home_path(raw_path):
    """A leading `~`, `$HOME` or `${HOME}` names the user's home: the skill
    single-quotes its arguments, so the shell no longer expands them, and the
    proposed commands of idd-verify / idd-diagnose / idd-reorganize use
    `$HOME/.cache/idd/corrections/…` (verify #351 round 8)."""
    for prefix in ("$HOME/", "${HOME}/"):
        if raw_path.startswith(prefix):
            return os.path.join(os.path.expanduser("~"), raw_path[len(prefix):].lstrip("/"))
    return os.path.expanduser(raw_path) if raw_path.startswith("~") else raw_path


def read_body_file(raw_path):
    """Validate path safety + readability, return (ok, exit_code, content)."""
    raw_path = _home_path(raw_path)
    ok, code = validate_body_file_path(raw_path)
    if not ok:
        return False, code, None
    if not os.path.isfile(raw_path) or not os.access(raw_path, os.R_OK):
        err(f"ERROR: --body-file not readable: {raw_path}")
        return False, 5, None
    try:
        with open(raw_path, "r", encoding="utf-8", errors="replace") as fh:
            content = fh.read()
    except OSError:
        err(f"ERROR: --body-file not readable: {raw_path}")
        return False, 5, None
    if "\x00" in content:
        err(f"ERROR: --body-file contains a NUL byte, which no issue text can hold: {raw_path}")
        return False, 5, None
    return True, 0, content


# ───────────────────────────────────────────────────────────────────────
# Subcommand: parse-args
# ───────────────────────────────────────────────────────────────────────
# Recognized flags (both --flag=value and --flag value forms):
#   --append / --replace / --prepend-note  (mode, mutually exclusive)
#   --scope=<value>  --section=<heading>  --reason=<text>
#   --body=<text>  --body-file=<path>  --repo=<owner/repo>  --cwd=<path>
#   --last  --override-user-content
# Positional: comment:<id> | #<issue> (one or more, batch).

_VALUE_FLAGS = {
    "--scope": "scope_flag",
    "--section": "section_flag",
    "--reason": "reason",
    "--note": "note",
    "--note-label": "note_label",
    "--body": "body_input",
    "--body-file": "body_file",
    "--repo": "repo",
    "--cwd": "cwd",
}
_MODE_FLAGS = ("--append", "--replace", "--prepend-note", "--correct")
_ATX_HEADING_RE = re.compile(r"#{1,6}[ \t]+\S.*")


def _parse_args(argv):
    """(exit code, parsed state, targets) — parse-args and run-start share it."""
    state = {
        "mode": "",
        "scope_flag": "",
        "section_flag": "",
        "reason": "",
        "note": "",
        "note_label": None,   # None: the flag was not given; "" is a value that was given
        "body_input": "",
        "body_file": "",
        "repo": "",
        "cwd": "",
        "last": "false",
        "override": "false",
    }
    targets = []

    i = 0
    n = len(argv)
    while i < n:
        arg = argv[i]

        # Mode flags (mutually exclusive).
        if arg in _MODE_FLAGS:
            if state["mode"] and state["mode"] != arg:
                err(f"ERROR: conflicting mode flags: {state['mode']} and {arg}")
                return 2, None, None
            state["mode"] = arg
            i += 1
            continue

        # Bare boolean flags.
        if arg == "--last":
            state["last"] = "true"
            i += 1
            continue
        if arg == "--override-user-content":
            state["override"] = "true"
            i += 1
            continue

        # Eq-form value flags (--flag=value): SAFE, no value-eating risk.
        if arg.startswith("--") and "=" in arg:
            flag, _, value = arg.partition("=")
            if flag in _VALUE_FLAGS:
                if flag == "--body-file":
                    ok, code, content = read_body_file(value)
                    if not ok:
                        return code, None, None
                    state["body_file"] = value
                    state["body_input"] = content
                else:
                    state[_VALUE_FLAGS[flag]] = value
                i += 1
                continue
            err(f"ERROR: unknown argument: {arg}")
            return 2, None, None

        # Space-form value flags (--flag value): GUARDED.
        if arg in _VALUE_FLAGS:
            # Missing-value guard: flag is the last argument.
            if i + 1 >= n:
                err(f"ERROR: {arg} requires value (no argument follows)")
                return 2, None, None
            nxt = argv[i + 1]
            # Next-flag-eats-value guard: a following token that looks like a
            # flag means the user forgot the value (do NOT consume it).
            if nxt.startswith("--"):
                err(
                    f"ERROR: {arg} value cannot start with '--' (got: {nxt}). "
                    "Did you forget the value?"
                )
                return 2, None, None
            if arg == "--body-file":
                ok, code, content = read_body_file(nxt)
                if not ok:
                    return code, None, None
                state["body_file"] = nxt
                state["body_input"] = content
            else:
                state[_VALUE_FLAGS[arg]] = nxt
            i += 2
            continue

        # Positional targets: comment:<id>, #<issue>, or issue:<N> (issue
        # body; --correct only, #351).
        if arg.startswith("comment:") or arg.startswith("#") or arg.startswith("issue:"):
            targets.append(arg)
            i += 1
            continue

        err(f"ERROR: unknown argument: {arg}")
        return 2, None, None

    # ── R4 gate: --replace requires --scope=whole-comment OR --section ──
    if state["mode"] == "--replace" and not state["scope_flag"] and not state["section_flag"]:
        err(R4_MSG)
        return 3, None, None
    # Every mode reads --scope the same way. --append and --prepend-note took
    # any value here, and every later step refused the run (verify #351 round 10).
    if state["scope_flag"] and state["scope_flag"] != "whole-comment":
        err(
            "Refuse: --scope value must be 'whole-comment' (got: "
            f"'{state['scope_flag']}'). Use --section <heading> for named "
            "subsection scope."
        )
        return 3, None, None

    # --section names an ATX heading line: section-replace matches it as a whole
    # line and reads its level from the leading '#'s, so `Expected` or
    # `##Expected` matched nothing or the wrong level (verify #351 round 2).
    if state["section_flag"] and not _ATX_HEADING_RE.fullmatch(state["section_flag"]):
        err(
            "Refuse: --section must be a markdown heading line such as '## Expected' "
            f"(one to six '#', a space, then the title; got: '{state['section_flag']}')."
        )
        return 2, None, None

    # ── --correct gates (#351) ──
    issue_targets = [t for t in targets if t.startswith("issue:")]
    for t in issue_targets:
        if not re.fullmatch(r"issue:[0-9]+", t):
            err(f"ERROR: issue target must be issue:<numeric issue number> (got: {t})")
            return 2, None, None
    if issue_targets and len(targets) > 1:
        err(
            "Refuse: an issue:<N> target must be the only target of the invocation "
            "(mixing it with comment targets, or naming two issues, is not supported)."
        )
        return 2, None, None
    if issue_targets and state["mode"] not in ("--correct", "--append"):
        err(
            "Refuse: an issue:<N> (issue body) target is only accepted with --correct or --append "
            "(#347). --replace and --prepend-note do not take an issue body."
        )
        return 2, None, None
    if state["mode"] == "--correct":
        if state["override"] == "true":
            err(
                "Refuse: --correct cannot override user-authored content. It rewrites only "
                "your own content; for anyone else's comment, the OWNER's and a bot's "
                "included, propose the correction with /idd-comment --type errata (#351)."
            )
            return 2, None, None
        if not state["scope_flag"] and not state["section_flag"]:
            err(CORRECT_SCOPE_MSG)
            return 3, None, None
        if state["scope_flag"] and state["section_flag"]:
            err("Refuse: --correct takes exactly one of --scope whole-comment or --section <heading>.")
            return 3, None, None
        if not state["body_input"].strip():
            err(
                "Refuse: --correct needs the corrected text (--body or --body-file); "
                "without it the region would be emptied (#351)."
            )
            return 2, None, None
        if issue_targets and state["scope_flag"]:
            err(
                "Refuse: an issue-body correction requires --section <heading>; "
                "replacing the whole body would also overwrite the Original text "
                "quotation and the sections owned by idd-update and idd-clarify."
            )
            return 3, None, None

    if not targets:
        err("ERROR: no target given (comment:<id>, #<issue> or issue:<N>); nothing to edit")
        return 2, None, None

    # ── R5-pair guard: --override-user-content requires --reason ──
    if state["override"] == "true" and not state["reason"]:
        err(
            "ERROR: --override-user-content requires "
            '--reason="<rationale>" (spec Requirement 5 audit)'
        )
        return 2, None, None

    return 0, state, targets


def parse_args_subcmd(argv):
    rc, state, targets = _parse_args(argv)
    if rc != 0:
        return rc
    # ── Emit eval-friendly output ──
    emit_assignment("MODE", state["mode"])
    emit_assignment("SCOPE_FLAG", state["scope_flag"])
    emit_assignment("SECTION_FLAG", state["section_flag"])
    emit_assignment("REASON", state["reason"])
    emit_assignment("BODY_INPUT", state["body_input"])
    emit_assignment("BODY_FILE", state["body_file"])
    emit_assignment("REPO", state["repo"])
    emit_assignment("CWD", state["cwd"])
    emit_assignment("LAST", state["last"])
    emit_assignment("OVERRIDE_USER_CONTENT", state["override"])
    targets_quoted = " ".join(_shell_word(t) for t in targets)
    print(f"TARGETS=( {targets_quoted} )" if targets_quoted else "TARGETS=(  )")
    return 0


# ───────────────────────────────────────────────────────────────────────
# Subcommand: validate-target (R5 author check)
# ───────────────────────────────────────────────────────────────────────
def _load_author_data(comment_id, repo, issue=False):
    """Return (ok, exit_code, author_dict).

    In test mode (IDD_EDIT_HELPER_TEST_MODE=1) reads the mock JSON named by
    IDD_EDIT_HELPER_GH_MOCK. The mock is *only* honored in test mode — a
    security property: an attacker-supplied env var must never override the
    real author check in production. Otherwise calls `gh api`.
    """
    mock = os.environ.get("IDD_EDIT_HELPER_GH_MOCK")
    if mock:
        if os.environ.get("IDD_EDIT_HELPER_TEST_MODE") != "1":
            err("ERROR: IDD_EDIT_HELPER_GH_MOCK is a test-only hook; refuses in production.")
            err("       Pair with IDD_EDIT_HELPER_TEST_MODE=1 if invoking from test runner.")
            return False, 1, None
        if not os.path.isfile(mock) or not os.access(mock, os.R_OK):
            err(f"ERROR: IDD_EDIT_HELPER_GH_MOCK file not readable: {mock}")
            return False, 1, None
        try:
            with open(mock, "r", encoding="utf-8") as fh:
                raw = fh.read()
        except OSError:
            err(f"ERROR: IDD_EDIT_HELPER_GH_MOCK file not readable: {mock}")
            return False, 1, None
    else:
        import subprocess

        try:
            proc = subprocess.run(
                [
                    "gh",
                    "api",
                    f"repos/{repo}/issues/{comment_id}" if issue else f"repos/{repo}/issues/comments/{comment_id}",
                    "--jq",
                    "{login: .user.login, assoc: .author_association, body: .body}",
                ],
                capture_output=True,
                text=True,
            )
        except FileNotFoundError:
            err(f"ERROR: gh api fetch failed for comment {comment_id}: gh not found")
            return False, 1, None
        if proc.returncode != 0:
            err(
                f"ERROR: gh api fetch failed for comment {comment_id}: "
                f"{proc.stderr.strip() or proc.stdout.strip()}"
            )
            return False, 1, None
        raw = proc.stdout

    try:
        data = json.loads(raw)
    except (ValueError, TypeError):
        data = {}
    if not isinstance(data, dict):
        data = {}
    return True, 0, data


def _current_gh_login():
    """Login of the authenticated gh user, or "" when unknown. In test mode
    IDD_EDIT_HELPER_GH_USER stands in for `gh api user` (ignored otherwise)."""
    if os.environ.get("IDD_EDIT_HELPER_TEST_MODE") == "1":
        # Test mode never reaches the network: the current user is whatever the
        # fixture says, or unknown (verify #351 round 2 — R5 fixtures ran gh).
        # The stand-in counts only when the author data is mocked too, so a
        # real author is never paired with a fake identity (round 3).
        if os.environ.get("IDD_EDIT_HELPER_GH_MOCK"):
            return os.environ.get("IDD_EDIT_HELPER_GH_USER", "")
        return ""
    try:
        proc = subprocess.run(["gh", "api", "user", "--jq", ".login"], capture_output=True, text=True)
    except FileNotFoundError:
        return ""
    return proc.stdout.strip() if proc.returncode == 0 else ""


def _is_verify_report(body):
    """True when the first line of a comment is `## Verify: #N`, blank lines and lines of one HTML comment (the
    `<!-- idd:comment … -->` marker) left out, as `opening_line` in scripts/close-stage.py reads it."""
    for line in str(body or "").lstrip("\ufeff").splitlines():
        if line.strip() and not re.match(r"\s*<!--(?:(?!-->).)*-->\s*$", line):
            return bool(re.match(r"## Verify: #[0-9]", line.lstrip()))
    return False


def validate_target_subcmd(argv):
    comment_id = argv[0] if len(argv) >= 1 else ""
    repo = argv[1] if len(argv) >= 2 else ""
    override = argv[2] if len(argv) >= 3 else "false"
    mode = argv[3] if len(argv) >= 4 else ""

    if not comment_id or not repo:
        err("ERROR: validate-target requires <comment-id> <repo> <override>")
        return 2
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        err(f"ERROR: repo must be owner/repo (got: {repo})")
        return 2

    # `issue:<N>` checks the issue author (issue-body corrections, #351).
    is_issue = comment_id.startswith("issue:")
    target_num = comment_id[len("issue:"):] if is_issue else comment_id
    if not re.fullmatch(r"[0-9]+", target_num):
        err(f"ERROR: comment-id must be numeric (got: {comment_id})")
        return 2

    ok, code, data = _load_author_data(target_num, repo, issue=is_issue)
    if not ok:
        return code

    login = data.get("login")
    assoc = data.get("assoc")

    # Fail-closed: refuse if either required field is missing/empty.
    if not login or not assoc:
        err(
            "ERROR: gh api response missing or unparseable required fields "
            f"(login/author_association) for comment {comment_id}"
        )
        return 1

    # Known-bot allowlist: any *[bot] suffix matches — except for --correct. A
    # review bot's comment is a third party's words; it is answered with an
    # errata comment, never rewritten (verify #351 round 2).
    if login.endswith("[bot]"):
        if mode == "--correct":
            err(
                f"Refuse: {comment_id} was written by {login}, a bot; --correct only "
                "rewrites your own content. Propose the correction with "
                + ("/idd-comment --type correction (an issue body has no comment id for --type errata)"
                   if is_issue else "/idd-comment --type errata") + " instead (#351)."
            )
            return 4
        err(f"✓ Bot author: {login} (skip R5 gate)")
        return 0

    # OWNER passes — except for --correct, which rewrites only your own words:
    # when someone else is the OWNER, the OWNER's comment is a third party's
    # too (user decision 2026-10-17, verify #351 round 6).
    if assoc == "OWNER" and mode != "--correct":
        err(f"✓ OWNER author: {login} (skip R5 gate)")
        return 0

    # The authenticated user's own content passes whatever the association —
    # in an organization repository a maintainer's own comment is MEMBER, and
    # an OWNER-only gate made --correct unusable there (verify #351 round 1).
    me = _current_gh_login()
    if me and login == me:
        if mode == "--correct" and not is_issue and _is_verify_report(data.get("body")):
            # The gate that merges and closes reads only a report nobody changed (close-stage.py, judge_report).
            err(
                f"Refuse: {comment_id} is a verify report. A report that was edited after it was posted is not read "
                "any more, and its verdict would need a whole new round of verify. Leave it as it is, add no note to "
                "it, and post the correction with /idd-comment --type errata instead (#538)."
            )
            return 4
        err(f"✓ Own content: {login} ({assoc})")
        return 0

    # --correct has no override (checked before it — verify #351 round 3), and
    # an unknown current user is not a verdict: idd-comment routes errata on
    # this answer, so guessing "someone else" sent your own comment to errata.
    if mode == "--correct":
        if not me:
            err(
                f"ERROR: cannot determine the authenticated gh user, so whether {comment_id} "
                "is your own content is unknown; nothing was changed (check `gh auth status`)."
            )
            return 1
        err(
            f"Refuse: {comment_id} was written by {login} ({assoc}); --correct only "
            "rewrites your own content. If you wrote it under another GitHub account, "
            + ("correct it from a local session of that account" if cloudsession.is_cloud()   # one account here (#958)
               else "switch to it (`gh auth switch`) and run again") + "; otherwise propose the correction with "
            + ("/idd-comment --type correction (an issue body has no comment id for --type errata)"
               if is_issue else "/idd-comment --type errata") + " instead (#351)."
        )
        return 4

    # Neither OWNER, a bot, nor you: require override.
    if override == "true":
        err(f"⚠ Override active: editing {login} ({assoc}) content")
        return 0
    err(R5_MSG_TEMPLATE.format(cid=comment_id, login=login, assoc=assoc))
    return 4


# ───────────────────────────────────────────────────────────────────────
# Subcommand: section-replace (level-aware, CRLF-safe)
# ───────────────────────────────────────────────────────────────────────
def _heading_level(line):
    """Count leading '#' chars (markdown heading level), 0 if not a heading."""
    n = 0
    for ch in line:
        if ch == "#":
            n += 1
        else:
            break
    return n


EXIT_PARSER = 8
EXIT_AMBIGUOUS = 9   # the --section heading occurs more than once (round 5)


class ParserUnavailable(Exception):
    """The pinned Markdown parser is missing or a different version."""


# HTML elements whose effect does not end with the Markdown block they are
# written in (#409). The names are a closed list; a name that is not here is
# not tracked, whatever it does when rendered. `details`: left open, it folds
# everything after it, to the end of the body, into a collapsed region.
_FOLD_TAG = "details"
# Inline formatting elements (#441): one left open is opened again in every
# block after it (HTML's "active formatting elements"), so `foo <s>bar` strikes
# through every section below. Closed list, HTML's own; not extended by analogy.
_FORMAT_TAGS = ("s", "strike", "b", "i", "u", "em", "strong", "code", "tt",
                "small", "big", "font", "nobr", "a")
_TRACKED_TAGS = (_FOLD_TAG,) + _FORMAT_TAGS
# A tag: its name ends at whitespace, `/` or `>`, so <detailsx> is not
# <details>. Every tag is scanned, not only those of the list, because a quoted
# attribute value may hold `<` and `>` (#800): `<details title="a < b">` is one
# tag, and the `<s>` in `<span title="<s>">` is none. The second form is a tag
# of the list whose quotes do not pair; it counts as a tag, as it always did.
# A comment is the first form: scanned in the same pass, so a `<!--` inside a
# quoted value opens none.
_TAG_RE = re.compile(
    r"""<!--[\s\S]*?-->|<(?P<close>/?)(?P<name>[a-z][^\s/>]*)(?P<attrs>(?:=\s*"[^"]*"|=\s*'[^']*'|=(?!\s*["'])|[^=>])*)>"""
    r"|<(?P<close2>/?)(?P<name2>%s)(?=[\s/>])(?P<attrs2>[^<>]*)>" % "|".join(_TRACKED_TAGS), re.IGNORECASE
)
_ATTR_VALUE_RE = re.compile(r"""=\s*(?:"[^"]*"|'[^']*'|[^\s"'>]+)""")


def _tags_in(html, first_line):
    """(line, name, closing, expanded) for each tracked tag in one piece of HTML
    the parser found; expanded = a <details> with the `open` attribute. A tag
    inside an HTML comment is not a tag."""
    found = []
    for m in _TAG_RE.finditer(html):
        if m.group(0).startswith("<!--"):
            continue
        second = m.group("name") is None
        name = m.group("name2" if second else "name").lower()
        if name not in _TRACKED_TAGS:
            continue
        closing = bool(m.group("close2" if second else "close"))
        words = _ATTR_VALUE_RE.sub("", m.group("attrs2" if second else "attrs")).replace("/", " ").lower().split()
        expanded = name == _FOLD_TAG and not closing and "open" in words
        found.append((first_line + html.count("\n", 0, m.start()), name, closing, expanded))
    return found


class _Blocks:
    """The parser's view of a body, by line index (verify #351 rounds 2–3).

    - opaque:   lines inside a fenced or indented code block or an HTML block;
                nothing there is a heading or a rule.
    - code:     the fenced and indented code lines alone.
    - html_starts: first line of each HTML block (an IDD marker is one).
    - headings: line of each top-level heading → its level, setext included.
    - rules:    lines of top-level thematic breaks (a setext underline is not one).
    - tags:     (line, name, closing) for each tracked HTML tag (_TRACKED_TAGS),
                in order. Read from the parser's HTML tokens only: a tag in a
                code span, a code block or an autolink is text (#409).
    - expanded: the positions in tags of the <details open> ones (#800).

    Section boundaries come from here, never from `#` at the start of a line:
    the line view ended a section at a `# comment` inside a fence (round 2),
    and at a `## x` inside an HTML comment or a setext underline (round 3).
    The ranges come from the same pinned CommonMark parser gh-egress uses
    (scripts/requirements-egress.txt)."""

    def __init__(self, lines):
        try:
            from markdown_it import MarkdownIt, __version__ as markdown_version
        except ImportError:
            raise ParserUnavailable(
                "markdown-it-py is not installed; install scripts/requirements-egress.txt"
            )
        if markdown_version != "4.0.0":
            raise ParserUnavailable(
                f"markdown-it-py {markdown_version} is not the pinned 4.0.0 "
                "(scripts/requirements-egress.txt)"
            )
        self.opaque, self.code, self.html_starts = set(), set(), set()
        self.headings, self.rules = {}, set()
        self.atx, self.setext = set(), set()
        self.setext_spans = {}   # first line → (text lines…, underline) as a tuple
        self.tags, self.expanded = [], set()
        self.html_inline = False   # some inline HTML, of any name
        # Tables on, like the gh-egress scanner: without the rule a GFM table
        # followed by `---` reads as one setext heading (verify #351 round 4).
        at = 0   # the line of the last token that carried one
        for token in MarkdownIt("commonmark").enable("table").parse("\n".join(lines)):
            if token.map is not None:
                at = token.map[0]
            if token.type == "inline":
                # An inline token without a line (a table cell, in parsers that
                # give cells none) is still read: its tags count at the line of
                # the token before it that had one — the row. Skipping it left
                # the HTML of a table unchecked (review of PR #799).
                line = at
                for child in token.children or ():
                    if child.type in ("softbreak", "hardbreak"):
                        line += 1
                    elif child.type == "html_inline":
                        self.html_inline = True
                        self._add_tags(child.content, line)
            if token.map is None:
                continue
            if token.type == "html_block":
                self._add_tags(token.content, token.map[0])
            if token.type in ("fence", "code_block", "html_block"):
                self.opaque.update(range(*token.map))
                if token.type == "html_block":
                    self.html_starts.add(token.map[0])
                else:
                    self.code.update(range(*token.map))
            elif token.type == "heading_open" and token.level == 0:
                self.headings[token.map[0]] = int(token.tag[1])
                (self.atx if token.markup.startswith("#") else self.setext).add(token.map[0])
                if not token.markup.startswith("#"):
                    self.setext_spans[token.map[0]] = tuple(lines[token.map[0]:token.map[1]])
            elif token.type == "hr" and token.level == 0:
                self.rules.add(token.map[0])


    def _add_tags(self, html, line):
        for at, name, closing, expanded in _tags_in(html, line):
            if expanded:
                self.expanded.add(len(self.tags))
            self.tags.append((at, name, closing))


def _folds(blocks, count, initial=()):
    """The <details> elements open at the start of each line, outermost first,
    for lines 0..count (the last entry is the end of the text): a tuple with
    True for one that starts expanded. A closing tag with nothing open closes
    nothing, as in HTML."""
    by_line = {}
    for k, (line, name, closing) in enumerate(blocks.tags):
        if name == _FOLD_TAG:
            by_line.setdefault(line, []).append(None if closing else k in blocks.expanded)
    now, out = tuple(initial), []
    for i in range(count + 1):
        out.append(now)
        for expanded in by_line.get(i, ()):
            now = now[:-1] if expanded is None else now + (expanded,)
    return out


def _unpaired_format_tags(blocks):
    """Names of the inline formatting tags (_FORMAT_TAGS) that do not pair in
    this text, sorted: more opening than closing tags, or a closing tag met
    while none of its name is open (#441)."""
    depth, unpaired = {}, set()
    for _, name, closing in blocks.tags:
        if name not in _FORMAT_TAGS:
            continue
        depth[name] = depth.get(name, 0) + (-1 if closing else 1)
        if depth[name] < 0:
            unpaired.add(name)
            depth[name] = 0
    unpaired.update(name for name, n in depth.items() if n)
    return sorted(unpaired)


def _find_heading(lines, heading_line, blocks):
    """Index of the first line equal to heading_line that the parser reads as a
    top-level heading, else None."""
    for i, line in enumerate(lines):
        if line == heading_line and i in blocks.atx:
            return i
    return None


def _heading_count(lines, heading_line, blocks):
    """How many top-level ATX headings equal heading_line. More than one means
    --section cannot say which section it names (round 5: the first one was
    corrected silently)."""
    return sum(1 for i, line in enumerate(lines) if line == heading_line and i in blocks.atx)


def _section_end(lines, start, blocks, stop_at_rule):
    """End (exclusive) of the section headed at `start`: the next top-level
    heading of the same or a higher level; with stop_at_rule also a thematic
    break or a heading managed by another skill."""
    # Only ATX headings delimit sections — the only form --section can name.
    # A setext heading ("text" over "---") would end a section before the text
    # it underlines, leaving that text in place while the run reports success
    # (round 5); check-correction refuses a range that holds one instead.
    level = blocks.headings[start]
    for i in range(start + 1, len(lines)):
        if i in blocks.atx and blocks.headings[i] <= level:
            return i
        if stop_at_rule and (
            i in blocks.rules
            or (i not in blocks.opaque and (lines[i] == _CURRENT_STATUS or lines[i].startswith(_CLARITY_PREFIX)))
        ):
            return i
    return len(lines)


def section_replace_subcmd(argv):
    stop_at_rule = "--stop-at-rule" in argv
    argv = [a for a in argv if a != "--stop-at-rule"]
    input_file = argv[0] if len(argv) >= 1 else ""
    heading_line = argv[1] if len(argv) >= 2 else ""
    replacement_file = argv[2] if len(argv) >= 3 else ""

    if not input_file or not heading_line or not replacement_file:
        err(
            "ERROR: section-replace requires <input-file> <heading-line> "
            "<replacement-file>"
        )
        return 2
    if not os.path.isfile(input_file) or not os.access(input_file, os.R_OK):
        err(f"ERROR: input-file not readable: {input_file}")
        return 5
    if not os.path.isfile(replacement_file) or not os.access(replacement_file, os.R_OK):
        err(f"ERROR: replacement-file not readable: {replacement_file}")
        return 5

    # Strip CRLF: normalize \r\n and lone \r to \n (closes the CRLF exact-match
    # break — `## Foo\r` != `## Foo`).
    input_text = _read_normalized(input_file)
    repl_text = _read_normalized(replacement_file)

    input_lines = input_text.split("\n")
    # split() yields a trailing "" when the file ends with a newline; track it
    # so the output's trailing-newline shape is preserved.
    trailing_newline = input_text.endswith("\n")
    if trailing_newline and input_lines and input_lines[-1] == "":
        input_lines = input_lines[:-1]

    if not _ATX_HEADING_RE.fullmatch(heading_line):
        err(f"ERROR: not a markdown heading line: {heading_line}")
        return 2
    try:
        blocks = _Blocks(input_lines)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was replaced")
        return EXIT_PARSER
    if _heading_count(input_lines, heading_line, blocks) > 1:
        err(f"Refuse: '{heading_line}' occurs more than once; nothing was replaced (#351).")
        return EXIT_AMBIGUOUS
    start = _find_heading(input_lines, heading_line, blocks)
    if start is None:
        err(f"ERROR: heading not found in input: {heading_line}")
        return 1
    end = _section_end(input_lines, start, blocks, stop_at_rule)

    # Replacement body lines (preserve internal newlines; drop the trailing
    # empty produced by a final newline so we don't inject a blank line).
    repl_lines = repl_text.split("\n")
    if repl_text.endswith("\n") and repl_lines and repl_lines[-1] == "":
        repl_lines = repl_lines[:-1]

    out = input_lines[: start + 1] + repl_lines + input_lines[end:]
    result = "\n".join(out)
    if trailing_newline:
        result += "\n"
    sys.stdout.write(result)
    return 0


# ───────────────────────────────────────────────────────────────────────
# Subcommand: emit-audit-marker (safe HTML-comment audit marker)
# ───────────────────────────────────────────────────────────────────────
# Escape values safely so attacker-controlled --reason cannot break out of the
# HTML comment or forge attributes:
#   - `"`  → `&quot;`  (prevent attribute-quote breakout)
#   - `-->`→ `--\>`    (prevent early HTML-comment termination)
#   - control chars \x00-\x1f and newlines → stripped/spaced (single-line)
# No regex back-reference traps (fixture 20): plain string replaces only.
_CONTROL_CHARS = "".join(chr(c) for c in range(0x00, 0x20))


def _sanitize_marker_value(val):
    # Quote-escape first (prevents attribute injection). Use explicit replace
    # of `"` → `&quot;` — NOT a regex with `&` in the replacement (that is the
    # bash back-reference trap; in Python re.sub `\g<0>`/`&` differ, but we
    # avoid regex entirely here).
    val = val.replace('"', "&quot;")
    # Collapse `-->` so the comment cannot be terminated early.
    val = val.replace("-->", "--\\>")
    # Strip newlines (markers are single-line).
    val = val.replace("\r", " ").replace("\n", " ")
    # Strip all remaining control characters.
    val = "".join(ch for ch in val if ch not in _CONTROL_CHARS)
    return val


def _sanitize_marker_key(key):
    # Keys: remove `"` and `-->` entirely (no current caller threads user
    # input into keys; defense in depth).
    key = key.replace('"', "")
    key = key.replace("-->", "")
    key = "".join(ch for ch in key if ch not in _CONTROL_CHARS)
    return key


BACKUP_ID_RE = re.compile(
    r"(comment-[0-9]+|issue-[0-9]+-body)-[0-9]{8}T[0-9]{6}Z(-[0-9]+)?"
)


def emit_audit_marker_subcmd(argv):
    rc, marker = _audit_marker(argv)
    if rc == 0:
        print(marker)
    return rc


def _audit_marker(argv):
    """(exit code, marker line) — emit-audit-marker and the run's composer."""
    if not argv:
        err("ERROR: emit-audit-marker requires <kind> arg")
        return 2, None
    kind = argv[0]
    rest = argv[1:]

    if kind not in ("edit", "override"):
        err(f"ERROR: emit-audit-marker kind must be 'edit' or 'override' (got: {kind})")
        return 2, None

    marker = "<!-- idd:edit"
    if kind == "override":
        marker += " override-user-content"

    has_date = False
    for kv in rest:
        if "=" not in kv:
            err(f"ERROR: emit-audit-marker arg must be key=value (got: {kv})")
            return 2, None
        key, _, val = kv.partition("=")
        key = _sanitize_marker_key(key)
        if key == "backup-id":
            m = BACKUP_ID_RE.fullmatch(val)
            if not m:
                err(f"ERROR: backup-id is not a correction backup id (got: {val})")
                return 2, None
        val = _sanitize_marker_value(val)
        marker += f' {key}="{val}"'
        if key == "date":
            has_date = True

    if not has_date:
        # The local date, as the --correct write uses; the backup id keeps its
        # UTC time with Z (verify #351 round 11, #406).
        marker += f' date="{datetime.date.today().isoformat()}"'

    marker += " -->"
    return 0, marker


# ───────────────────────────────────────────────────────────────────────
# Subcommand: check-correction (protected regions for --correct, #351)
# ───────────────────────────────────────────────────────────────────────
# Closed list of protected regions — do not extend by analogy (spec
# `in-place-correction`, Requirement "Protected regions SHALL NOT be corrected"):
#   1. `## Current Status` and every heading nested inside it  → idd-update
#   2. a heading beginning with `### Clarity Surface`          → idd-clarify
#   (either one as the target, or contained in the target section)
#   3. verbatim blocks: a maximal run of lines starting with `>` in which some
#      line contains `Original text`; it must survive byte-identical.
_CURRENT_STATUS = "## Current Status"
# Closed list of seven labels (spec in-place-correction; not extended by
# analogy). A quote is a verbatim block when one of its lines holds one of them:
#   `Original text`  the idd-issue template
#   `**Original`     a bold label that starts with Original: the idd-comment
#                    decision template's `**Original**`, and `**Original
#                    observation**`, `**Original request (…)**` and the like
#   `**Point `       the idd-comment reply template's `**Point i**` (a reviewer's
#                    words quoted verbatim — verify #351 round 7)
#   `**原始`, `**原文`  bold labels such as `**原始需求（逐字）**`, `**原文（…）**`
#   `(verbatim)`, `（逐字）`  the two parenthesised marks, as written
# #410: with the first three alone, 187 of the 213 labelled quotations in this
# repository's issues were protected; with the seven, 211 (the frozen corpus is
# scripts/tests/in-place-correction/verbatim-corpus.tsv). The bare words
# `verbatim`, `逐字`, `原文` are not labels, and neither is `**Quoted residue**`
# (an AI quoting its own diagnosis). A label on the line before the quote does
# not count: the label is read inside the quote only.
_VERBATIM_LABELS = ("Original text", "**Original", "**Point ", "**原始", "**原文", "(verbatim)", "（逐字）")
_CLARITY_PREFIX = "### Clarity Surface"


def _read_normalized(path):
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read().replace("\r\n", "\n").replace("\r", "\n")


def _lines_of(text):
    lines = text.split("\n")
    if text.endswith("\n"):
        lines = lines[:-1]
    return lines


def _raw_lines(path):
    """The file's lines with their own endings, one per _lines_of line, so the
    text outside a corrected section is written back byte for byte (CRLF from
    the web editor, no final newline — verify #351 round 6)."""
    with open(path, "r", encoding="utf-8", errors="replace", newline="") as fh:
        raw = fh.read()
    return re.findall(r"[^\r\n]*(?:\r\n|\r|\n)|[^\r\n]+$", raw) or [""], raw


def _section_range(lines, heading_line, stop_at_rule=False, blocks=None):
    """(start, end) of the section headed by heading_line, end exclusive, or
    None when absent. Same boundary rule as section-replace."""
    start = _find_heading(lines, heading_line, blocks)
    if start is None:
        return None
    return start, _section_end(lines, start, blocks, stop_at_rule)


def _strip_target_heading(lines, heading):
    """A replacement may start with the target heading; it is the same line, not
    a new heading (check and compose agree on this — round 5)."""
    if heading != "-" and lines and lines[0] == heading:
        return lines[1:]
    return lines


def _line_heading(line):
    """Level of an ATX heading line by plain text, else 0 — the way idd-update
    and idd-clarify find their sections."""
    lvl = _heading_level(line)
    return lvl if 1 <= lvl <= 6 and len(line) > lvl and line[lvl].isspace() else 0


def _managed_ranges(lines):
    """(start, end, owner, heading) for each region another skill owns, found by
    exact line match — fenced or not — because that is how idd-update and
    idd-clarify find them. A region runs to the next ATX heading of the same or
    a higher level (verify #351 round 3: a code-aware view here let an unclosed
    fence hide ## Current Status from the check)."""
    ranges = []
    for i, line in enumerate(lines):
        if line == _CURRENT_STATUS:
            owner = "idd-update"
        elif line.startswith(_CLARITY_PREFIX):
            owner = "idd-clarify"
        else:
            continue
        level = _line_heading(line) or 3
        end = len(lines)
        if owner == "idd-update":
            # idd-update rewrites from its heading to the end of the body.
            ranges.append((i, end, owner, line))
            continue
        for j in range(i + 1, len(lines)):
            lvl = _line_heading(lines[j])
            if lvl and lvl <= level:
                end = j
                break
        ranges.append((i, end, owner, line))
    return ranges


def _verbatim_spans(lines):
    """(first, end) of each verbatim block, end exclusive: a maximal run of
    lines starting with `>` in which some line holds one of _VERBATIM_LABELS."""
    spans, first = [], None
    for idx, line in enumerate(lines + [None]):
        if line is not None and line.startswith(">"):
            if first is None:
                first = idx
            continue
        if first is not None and any(label in l for l in lines[first:idx] for label in _VERBATIM_LABELS):
            spans.append((first, idx))
        first = None
    return spans


def _verbatim_runs(lines, opaque=frozenset(), offset=0, fold=()):
    """(block text, the line after it or None, hidden) for each verbatim block;
    hidden = some line of it sits in a code or HTML block (index + offset), or
    starts inside an open <details> element (fold: _folds, #409)."""
    return [
        ("\n".join(lines[first:end]), lines[end] if end < len(lines) else None,
         any((k + offset) in opaque or (fold and fold[k + offset]) for k in range(first, end)))
        for first, end in _verbatim_spans(lines)
    ]


def _region_text(region, originals):
    """region's lines, each ending in LF, except an Original text quotation the
    replaced region held: that is written with the original's own bytes. The
    check compares quotations with line endings normalised, so a CRLF quotation
    copied into an LF replacement passes it (verify #351 round 10)."""
    spans, out, i = dict(_verbatim_spans(region)), [], 0
    while i < len(region):
        own = originals.get("\n".join(region[i:spans[i]])) if i in spans else None
        # A lone \r ending the quotation would join the next LF line into one
        # CRLF and swallow the blank line after it: such a quotation is written
        # with LF (verify #351 round 11).
        if own and not any(r.endswith("\r") for r in own[0]):
            out.extend(r if r.endswith(("\n", "\r")) else r + "\n" for r in own.pop(0))
            i = spans[i]
            continue
        out.append(region[i] + "\n")
        i += 1
    return "".join(out)


def _is_marker(line):
    return bool(IDD_MARKER_LINE_RE.fullmatch(line))


def _opening_line(lines):
    """The line readers identify a comment by: the first non-blank line that is
    not an IDD marker (dashboard comments put the marker on line 1)."""
    return next((l for l in lines if l.strip() and not _is_marker(l)), "")


def _top_markers(old_lines):
    """The IDD marker lines at the top of a comment (a dashboard's line 1)."""
    lead = 0
    while lead < len(old_lines) and (_is_marker(old_lines[lead]) or not old_lines[lead].strip()):
        lead += 1
    return [l for l in old_lines[:lead] if _is_marker(l)]


def _drop_top_markers(old_lines, new_lines):
    """The replacement without its copies of the original's top markers
    (outside code), leading blank lines trimmed."""
    head = _top_markers(old_lines)
    if not head:
        return new_lines
    try:
        code = _Blocks(new_lines).code
    except ParserUnavailable:
        code = set()
    kept = [l for i, l in enumerate(new_lines) if i in code or l not in head]
    while kept and not kept[0].strip():
        kept.pop(0)
    return kept


def _adds_setext(old_lines, blocks, start, end, new_lines, new_blocks):
    """A correction must not create the setext shape it refuses: the next
    correction of the section would be refused (verify #351 round 6)."""
    # Whole headings, text and underline, counted: a changed underline or a
    # second copy is a setext heading the correction adds (round 7).
    old_setext = Counter(span for i, span in blocks.setext_spans.items() if start <= i < end)
    new_setext = Counter(new_blocks.setext_spans.values())
    if any(n > old_setext[span] for span, n in new_setext.items()):
        err("Refuse: the replacement adds a setext heading (a line of text over '---' or '==='); "
            "use an ATX heading or put a blank line before the '---' (#351).")
        return True
    return False


def check_correction_subcmd(argv):
    return _check_correction(argv)[0]


def _check_correction(argv):
    """(exit code, refusal reason) — the reason feeds correct-prepare/apply's
    REASON=; the CLI keeps the exit code only."""
    if len(argv) != 3:
        err("ERROR: check-correction requires <old-file> <section-heading|-> <new-file>")
        return 2, "check-failed"
    old_file, heading, new_file = argv
    for f in (old_file, new_file):
        if not os.path.isfile(f) or not os.access(f, os.R_OK):
            err(f"ERROR: file not readable: {f}")
            return 5, "check-failed"
    old_lines = _lines_of(_read_normalized(old_file))
    new_lines = _strip_target_heading(_lines_of(_read_normalized(new_file)), heading)
    if heading == "-":
        # compose keeps the original's top markers on top and drops a copy of
        # them from the replacement; check what compose will write (round 7).
        new_lines = _drop_top_markers(old_lines, new_lines)
    try:
        blocks = _Blocks(old_lines)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; the correction was not checked")
        return EXIT_PARSER, "parser-unavailable"
    if heading != "-" and _heading_count(old_lines, heading, blocks) > 1:
        err(f"Refuse: '{heading}' occurs more than once, so it does not name one section (#351).")
        return EXIT_AMBIGUOUS, "section-ambiguous"

    # Line view, fenced or not: idd-update and idd-clarify find their heading by
    # exact line match, so even a fenced copy could be taken for the real one.
    for line in new_lines:
        if line.startswith(_CURRENT_STATUS) or line.startswith(_CLARITY_PREFIX):
            err(
                f"Refuse: the replacement introduces '{line}', a heading managed by "
                f"{'idd-update' if line.startswith(_CURRENT_STATUS) else 'idd-clarify'} (#351)."
            )
            return 6, "protected"
    try:
        new_blocks = _Blocks(new_lines)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; the correction was not checked")
        return EXIT_PARSER, "parser-unavailable"

    if heading == "-":
        start, end = 0, len(old_lines)
        if _adds_setext(old_lines, blocks, start, end, new_lines, new_blocks):
            return 6, "setext"
    else:
        rng = _section_range(old_lines, heading, stop_at_rule=True, blocks=blocks)
        if rng is None:
            err(f"ERROR: heading not found in input: {heading}")
            return 1, "section-not-found"
        start, end = rng
        if any(i in blocks.setext for i in range(start + 1, end)):
            err(
                "Refuse: the section holds a setext heading (a line of text over '---' or "
                "'==='), so where it ends is ambiguous; put a blank line before the '---' or "
                "make it an ATX heading, then correct (#351)."
            )
            return 6, "setext"
        if _adds_setext(old_lines, blocks, start, end, new_lines, new_blocks):
            return 6, "setext"
        # A heading of the target's level or higher, or a thematic break, would
        # split the section: the next correction would reach only part of it.
        level = blocks.headings[start]
        if any(lvl <= level for lvl in new_blocks.headings.values()) or new_blocks.rules:
            err(
                "Refuse: the replacement adds a heading of the section's level or higher, "
                "or a thematic break, which would split the corrected section (#351)."
            )
            return 6, "protected"
    # The protection scan reads lines the way the owners do. A whole-comment
    # target contains every managed region in it (round 2); a nested heading
    # under Clarity Surface belongs to idd-clarify (round 3).
    managed = _managed_ranges(old_lines)
    for idx in range(start, end):
        for m_start, m_end, who, m_heading in managed:
            if m_start <= idx < m_end:
                what = "comment" if heading == "-" else "section"
                where = "is" if idx == m_start == start else ("is inside" if idx == start else "contains")
                err(
                    f"Refuse: the target {what} {where} '{m_heading}', which is managed by "
                    f"{who}; update it with {who} instead of --correct (#351)."
                )
                return 6, "protected"

    if heading == "-":
        # Other skills find a comment by its opening heading (## Diagnosis,
        # ## Implementation Complete, …); a whole-comment correction keeps it.
        old_first = _opening_line(old_lines)
        new_first = _opening_line(new_lines)
        if _line_heading(old_first) and new_first != old_first:
            err(
                f"Refuse: the comment opens with '{old_first}', which other skills use "
                "to recognise it; keep it as the first line of the replacement (#351)."
            )
            return 6, "protected"
    else:
        start += 1  # the heading line itself is kept

    # The replacement starts inside the <details> elements the original has there, so
    # a quotation the original already kept folded may stay folded (#409).
    old_fold = _folds(blocks, len(old_lines))
    new_fold = _folds(new_blocks, len(new_lines), old_fold[start])
    old_runs = _verbatim_runs(old_lines[start:end], blocks.opaque, start, old_fold)
    new_runs = _verbatim_runs(new_lines, new_blocks.opaque, 0, new_fold)
    # Multiset equality, not substring: appending to a quote, adding a quote
    # line, or un-quoting it all used to pass (verify #351 round 1).
    old_count, new_count = (Counter(b for b, _, _ in runs) for runs in (old_runs, new_runs))
    lost, added = old_count - new_count, new_count - old_count
    for block in lost:
        first = block.split("\n", 1)[0]
        err(
            "Refuse: the replacement does not preserve an Original text quotation "
            f"byte-for-byte (block starting '{first[:60]}'). Original-source "
            "quotations are verbatim-preserve; keep the block and correct the "
            "text around it (#351)."
        )
        return 6, "protected"
    for block in added:
        # Every quotation of the original is there: saying one was not preserved
        # sent the reader looking for a change nobody made (#788).
        first = block.split("\n", 1)[0]
        err(
            "Refuse: the replacement adds an Original text quotation the section does "
            f"not have (block starting '{first[:60]}'). The quotations it has are all "
            "kept; a correction adds none. Record the new words in a decision comment "
            "(idd-comment, --type decision --quote) and write them in the section as "
            "ordinary text (#788)."
        )
        return 6, "protected"
    # A non-blank line right after the quotation joins it as a lazy
    # continuation, so the rendered quote changes while the bytes match
    # (verify #351 round 3). Allowed only where the original already had it.
    old_follow = {(b, f) for b, f, _ in old_runs}
    # Counted, not looked up: of two quotations with the same text, one that was
    # already folded does not let the other be folded too (#800).
    old_hidden, new_hidden = (Counter(b for b, _, h in runs if h) for runs in (old_runs, new_runs))
    for block in new_hidden:
        if new_hidden[block] > old_hidden[block]:
            err(
                "Refuse: the replacement moves an Original text quotation into a code "
                "block, an HTML comment or a <details> element, where it no longer "
                "shows (#351, #409)."
            )
            return 6, "protected"
    for block, follow, _ in new_runs:
        if follow is not None and follow.strip() and (block, follow) not in old_follow:
            err(
                "Refuse: the line after an Original text quotation would join the "
                "quotation when rendered; leave a blank line after it (#351)."
            )
            return 6, "protected"
    return 0, None


# The marker emit-audit-marker writes for --correct. Earlier markers in the
# replaced region are carried forward, so a second correction of the same
# section keeps the first backup id reachable (verify #351 round 2).
CORRECT_MARKER_RE = re.compile(
    r'<!-- idd:edit mode="correct" backup-id="[^"]*"(?: [a-z-]+="[^"]*")* -->'
)
# Any whole-line IDD marker (idd:edit, idd:comment, idd:dashboard, …). Other
# skills find comments by these, so a correction carries them forward.
IDD_MARKER_LINE_RE = re.compile(r"<!-- idd:[^\n]*-->")


def _compose(old_file, heading, body_file, marker):
    """Print the full corrected body: the section (or whole comment) replaced
    by the new text, the IDD markers it held, and the new marker last. The
    skill shows this exact text at confirmation and PATCHes it afterwards, so
    the preview is the write (verify #351 round 2)."""
    for f in (old_file, body_file):
        if not os.path.isfile(f) or not os.access(f, os.R_OK):
            err(f"ERROR: file not readable: {f}")
            return 5, None
    if not CORRECT_MARKER_RE.fullmatch(marker):
        err("ERROR: the marker must be one emit-audit-marker wrote for mode=correct")
        return 2, None
    old_lines = _lines_of(_read_normalized(old_file))
    body_lines = _read_normalized(body_file).split("\n")
    while body_lines and body_lines[-1].strip() == "":
        body_lines.pop()
    try:
        blocks = _Blocks(old_lines)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was composed")
        return EXIT_PARSER, None

    if heading == "-":
        # Markers at the top stay at the top: a dashboard comment's first line
        # is its marker (verify #351 round 4).
        lead = 0
        while lead < len(old_lines) and (_is_marker(old_lines[lead]) or not old_lines[lead].strip()):
            lead += 1
        head = [l for l in old_lines[:lead] if _is_marker(l)]
        start, end = lead - 1, len(old_lines)
        tail = []
    else:
        if _heading_count(old_lines, heading, blocks) > 1:
            err(f"Refuse: '{heading}' occurs more than once (#351).")
            return EXIT_AMBIGUOUS, None
        rng = _section_range(old_lines, heading, stop_at_rule=True, blocks=blocks)
        if rng is None:
            err(f"ERROR: heading not found in input: {heading}")
            return 1, None
        start, end = rng
        # A replacement that starts with the target heading would print it twice.
        body_lines = _strip_target_heading(body_lines, heading)
        head, tail = old_lines[: start + 1], old_lines[end:]
    # Line view, like the owners of these markers: every IDD marker line in the
    # replaced region is kept once, before the new marker.
    try:
        body_blocks = _Blocks(body_lines)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was composed")
        return EXIT_PARSER, None
    # A marker inside a fenced example is text, not a marker (round 4): it is
    # neither carried nor allowed to stand in for a live one.
    if heading == "-" and head:
        # The original's top markers stay on top (a dashboard comment is found
        # by its first line); a copy in the replacement is dropped, wherever the
        # replacement put it (verify #351 round 6).
        body_lines = [l for i, l in enumerate(body_lines) if i in body_blocks.code or l not in head]
        while body_lines and not body_lines[0].strip():
            body_lines.pop(0)
        try:
            body_blocks = _Blocks(body_lines)
        except ParserUnavailable as e:
            err(f"ERROR: {e}; nothing was composed")
            return EXIT_PARSER, None
    # The replacement's own inline formatting tags pair (#441). Only the
    # replacement is judged: what the rest of the original holds is not.
    unpaired = _unpaired_format_tags(body_blocks)
    if unpaired:
        names = ", ".join(f"<{name}>" for name in unpaired)
        err(
            f"Refuse: the replacement does not pair its {names} tags. An inline formatting "
            "element left open is applied to everything after it when rendered, the "
            "sections below included. Give each opening tag its closing tag, in that "
            "order, and try again (#441)."
        )
        return 6, None
    # A copy in the replacement stands in for a live marker only where it is
    # still one: outside code and the first line of its own HTML block. A copy
    # moved inside a <script> or <div> block is text there (verify #351 round 10).
    present = [i for i, l in enumerate(body_lines)
               if _is_marker(l) and i not in body_blocks.code and i in body_blocks.html_starts]
    in_body = {body_lines[i] for i in present}
    carried = []
    for i in range(start + 1, end):
        line = old_lines[i]
        if (_is_marker(line) and i not in blocks.code and line not in in_body
                and line not in carried and line != marker and line not in head):
            carried.append(line)
    region = body_lines + [""] + carried + [marker]
    out = head + region + ([""] + tail if tail else [])

    # Invariant: nothing outside the replaced region may change how it parses,
    # and every marker must still be a marker — outside code, and the first line
    # of its own HTML block (a marker is an HTML comment, so an unclosed `<!--`
    # before it would swallow it). A replacement that leaves a fence or an HTML
    # comment open fails this (verify #351 round 3).
    try:
        new_blocks = _Blocks(out)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was composed")
        return EXIT_PARSER, None
    # Every marker the body keeps, carried or standing in, is checked where it
    # ends up in the composed body.
    marker_lines = [len(head) + i for i in present]
    marker_lines += range(len(head) + len(body_lines) + 1, len(head) + len(region))
    broken = any(i in new_blocks.code or i not in new_blocks.html_starts for i in marker_lines)
    tail_at = len(head) + len(region) + 1
    for k in range(len(tail)):
        o, n = end + k, tail_at + k
        if (o in blocks.opaque) != (n in new_blocks.opaque) or (o in blocks.headings) != (n in new_blocks.headings):
            broken = True
            break
    if broken:
        err(
            "Refuse: the replacement leaves a code block or an HTML comment open, so "
            "the marker or the text after the corrected region would render as code. "
            "Close it and try again (#351)."
        )
        return 6, None
    # A <details> element does not change how the lines after it parse, so the
    # check above does not see it; when rendered, one left open folds everything
    # after it away (#409). For --section the open <details> elements are the same
    # before and after, each starting expanded or not as it did (#800), at every
    # line that follows the region and at the end of the body.
    if heading != "-":
        old_fold = _folds(blocks, len(old_lines))
        new_fold = _folds(new_blocks, len(out))
        after = [(end + k, tail_at + k) for k in range(len(tail))] + [(len(old_lines), len(out))]
        if any(old_fold[o] != new_fold[n] for o, n in after):
            err(
                "Refuse: the replacement changes which <details> elements are open "
                "after the corrected section, or whether they start expanded, so the "
                "text below it would be folded away or unfolded. Give every <details> in "
                "the replacement its </details>, keep a </details> that closed an element "
                "opened above the section, keep the `open` attribute of one that stays "
                "open below it, and try again (#409, #800)."
            )
            return 6, None
    raw_lines, raw = _raw_lines(old_file)
    ends_open = raw.endswith(("\n", "\r"))
    originals = {}
    for first, stop in _verbatim_spans(old_lines[start + 1:end]):
        first, stop = first + start + 1, stop + start + 1
        originals.setdefault("\n".join(old_lines[first:stop]), []).append(raw_lines[first:stop])
    region_text = _region_text(region, originals)
    if heading == "-":
        text = "".join(l + "\n" for l in head) + region_text
        return 0, text if ends_open else text[:-1]
    # Head and tail are the original's own bytes; only the region is new.
    head_text = "".join(raw_lines[: start + 1])
    if not head_text.endswith(("\n", "\r")):
        head_text += "\n"
    tail_text = "".join(raw_lines[end:])
    if not (tail_text or ends_open):
        region_text = region_text[:-1]
    return 0, head_text + region_text + ("\n" + tail_text if tail_text else "")



def compose_correction_subcmd(argv):
    if len(argv) != 4:
        err("ERROR: compose-correction requires <old-file> <section-heading|-> <body-file> <marker>")
        return 2
    rc, text = _compose(*argv)
    if rc == 0:
        sys.stdout.write(text)
    return rc

def existing_mentions_subcmd(argv):
    """Logins the target already mentions, found exactly the way gh-egress finds
    them (its parser, then its token pattern). They were published already, so
    keeping them in an edit notifies no one new; the skill attests them and
    gh-egress still refuses any mention the correction adds (round 3)."""
    if len(argv) != 1 or not os.path.isfile(argv[0]):
        err("ERROR: existing-mentions requires <file>")
        return 2
    ok, logins = _existing_mentions(argv[0])
    if not ok:
        return 1
    print(logins)
    return 0


def _existing_mentions(path):
    """(True, "a,b") with the logins `path` already mentions, or (False, "")."""
    scanner = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib", "mention_scan_text.py")
    with open(path, "rb") as fh:
        data = fh.read()
    proc = subprocess.run([sys.executable, scanner], input=data, capture_output=True)
    try:   # when this python3 cannot scan, the first one on PATH that has the parser does, as for gh-egress.sh (#580)
        text = (proc.stdout.decode("utf-8", errors="replace") if proc.returncode == 0
                else parser_python.call("mention_scan_text", "scan_text", data.decode("utf-8")))
    except (ImportError, ValueError, subprocess.CalledProcessError) as exc:
        err(f"ERROR: the mention scan failed: {exc}")
        return False, ""
    logins = sorted({m for m in re.findall(r"(?:^|[^A-Za-z0-9_])@([A-Za-z0-9][A-Za-z0-9-]*)", text)})
    return True, ",".join(logins)


# ───────────────────────────────────────────────────────────────────────
# Subcommands: correct-prepare / correct-apply / correct-discard (#351)
# ───────────────────────────────────────────────────────────────────────
# The whole --correct flow lives here, not in SKILL.md bash: four verify rounds
# kept finding defects in a bash flow whose only tests were string contracts
# (same class as #154 → #155). The skill now runs prepare, shows the preview,
# then runs apply or discard; scripts/tests/correct-flow runs it end to end.
#
# stdout carries only KEY=value lines: WORK / PREVIEW / STATE from prepare;
# RESULT (edited | refused | write-failed | unverified), REASON, BACKUP_ID, URL
# from apply. Exit codes: 0 done, 2 usage, 3 scope error (prepare), 4 not done
# (RESULT/REASON say why; a failed write too), 5 body file refused, 7 written
# but not confirmed on read-back.
CORRECT_WORK_PREFIX = "idd-correct-"
PLACEHOLDER_MARKER = '<!-- idd:edit mode="correct" backup-id="(assigned after confirmation)" -->'
_TARGET_RE = re.compile(r"(comment|issue):([0-9]+)")
_SCRUB_LEVELS = ("enforce", "warn", "light")


def _sha256(path):
    import hashlib
    with open(path, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def _gh(args):
    try:
        return subprocess.run(["gh"] + args, capture_output=True)
    except FileNotFoundError:
        return None


def _endpoint(kind, num, repo):
    return f"repos/{repo}/issues/comments/{num}" if kind == "comment" else f"repos/{repo}/issues/{num}"


def _fetch_body(endpoint, dest):
    """The target's body, byte for byte. `--jq .body` prints text plus a
    newline, so the archive and restore were not exact (round 5); the JSON is
    decoded here instead. A response without a body field, or a null comment
    body, is a failed read, not an empty one (round 6); an issue body may be
    null, which is empty."""
    proc = _gh(["api", endpoint])
    if proc is None or proc.returncode != 0:
        return False
    try:
        record = json.loads(proc.stdout.decode("utf-8"))
    except ValueError:
        return False
    if not isinstance(record, dict) or "body" not in record:
        return False
    body = record["body"]
    if body is None and "/issues/comments/" not in endpoint:
        body = ""
    if not isinstance(body, str):
        return False
    with open(dest, "w", encoding="utf-8", newline="") as fh:
        fh.write(body)
    return True


def _egress(args):
    """Run gh-egress.sh and return its exit code. Our stdout keeps only the
    KEY=value lines, so its stdout never goes there.

    When it succeeds its stdout is dropped (#567): on a write that is gh's whole
    API response — the edited comment as JSON, body included — and nothing here
    reads it. Whether the write landed is checked by reading the body back, and
    the address is printed as URL=. When it fails the output goes to our stderr,
    next to gh-egress's own messages, which were never captured."""
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "gh-egress.sh")
    proc = subprocess.run(["bash", script] + args, stdout=subprocess.PIPE)
    if proc.returncode != 0 and proc.stdout:
        sys.stderr.write(proc.stdout.decode("utf-8", errors="replace"))
    return proc.returncode


HISTORY = ("the text from before is in the edit history on GitHub (the \"edited\" menu), for everyone who can read the "
           "repository, until someone who can write to it deletes that revision")


def _lib(function, *args):
    """(exit code, what it printed) of a function of lib/cloud-session.sh."""
    lib = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib", "cloud-session.sh")
    proc = subprocess.run(["bash", "-c", '. "$1" || exit 1; shift; "$@"', "bash", lib, function] + list(args),
                          stdout=subprocess.PIPE)
    return proc.returncode, proc.stdout.decode("utf-8", errors="replace").strip()


def _unattended_cloud():
    return cloudsession.is_cloud() and _lib("idd_cloud_interaction") != (0, "attended")


def _cloud_may_post(path, shown=""):
    """(0, "") when this text may be sent, (3, digest) when a person has to see
    all of it first, (1, reason) when it is not sent: the session's hold and
    the privacy line, asked before anything is archived or written (#778,
    #958). gh-egress.sh asks them again on what it sends. Any other answer of
    the check is a refusal. Outside a cloud session always 0."""
    if not cloudsession.is_cloud():
        return 0, ""
    code, said = _lib("idd_cloud_may_post", path, shown or "")
    if code == 3 and re.fullmatch(r"[0-9a-f]{64}", said):
        return 3, said
    return (0, "") if code == 0 else (1, said if code == 1 and said else "the check of the cloud session could not run")


def _shown_ready(target, preview, shown, again):
    """(False, "") when the person has to see this preview first: nothing is
    recorded or removed, so the same call can be made again with the digest.
    Else (True, the digest to pass on): "" when none is needed (#958)."""
    code, said = _cloud_may_post(preview, shown)
    if code == 3:
        err(f"ERROR: {target}: the person has to see the whole text first. Show them all of {preview}; after they "
            f"agree, run {again} again with --shown {said}" + (" (the digest that was passed names another text)" if shown else ""))
        return False, ""
    if shown and (not cloudsession.is_cloud() or _lib("idd_cloud_shown_sum", os.devnull, preview) != (0, shown)):
        shown = ""   # not needed here, and it does not name this text: nothing is claimed with it
    return True, shown


def _shown_args(digest):
    return [f"--shown={digest}"] if digest else []


def _print_shown(digest):
    """SHOWN= in a cloud session, when the person has to see the whole text
    before it is written; apply takes it back as --shown (#958)."""
    if digest:
        err("Cloud session: show the person the whole PREVIEW, not a part of it. After they agree, pass this digest to apply:")
        print(f"SHOWN={digest}")


NOTE_MAX = 200
# The label of the visible line (#531). A closed list of two; --note-label names
# one, and without it _label_for chooses. idd-close Step 3.6 skips both shapes
# when it reads a section.
NOTE_LABELS = {"zh": ("_更正於 ", "："), "en": ("_Corrected ", ": ")}


# The line this helper writes, with either label. Only a line of exactly one of
# these shapes counts as an earlier visible line, whichever label is written
# now; prose that merely starts with a prefix is the user's text.
NOTE_LINE_RE = re.compile(
    r"_更正於 \d{4}-\d{2}-\d{2}(?:：.*)?_|_Corrected \d{4}-\d{2}-\d{2}(?:: .*)?_"
)
CORRECT_MARKER_PREFIX = '<!-- idd:edit mode="correct"'
IDD_MARKER_RE = re.compile(r"<!--\s*idd:(?:(?!-->).)*-->")


# A Han character: the CJK unified and compatibility ideographs, and the signs 々 and 〇.
HAN_RE = re.compile("[\u3005\u3007\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\U00020000-\U000323af]")


def _label_for(lines, note):
    """The label when --note-label is not given (#531, #804): zh when the
    corrected text or the --note, which stands on the same line as the label,
    holds a Han character; en otherwise. Fenced blocks and inline code do not
    count: an English text that quotes a Chinese string is still English.
    Chinese punctuation, bopomofo and kana are not Han characters. Kanji are the
    same code points, so Japanese with kanji gets zh and Japanese in kana only
    gets en; neither label is Japanese, and the flag overrides both."""
    prose, fence = [], ""
    for line in lines:
        m = re.match(r" {0,3}(`{3,}|~{3,})(.*)$", line)
        if fence:
            if m and m.group(1).startswith(fence) and not m.group(2).strip():
                fence = ""
        elif m and not (m.group(1)[0] == "`" and "`" in m.group(2)):
            fence = m.group(1)
        else:
            prose.append(line)
    # left to right: an escaped character, a code span, or a run of backticks nothing closes. An escaped backtick
    # does not open a span; inside one a backslash is an ordinary character.
    text = re.sub(r"\\.|(`+)(?!`).+?(?<!`)\1(?!`)|`+", lambda m: " " if m.group(1) else m.group(0),
                  "\n".join(prose), flags=re.S)
    return "zh" if HAN_RE.search(text) or HAN_RE.search(note) else "en"


def _correct_note_line(note, label):
    """The line a reader sees: the marker is an HTML comment and an edit sends
    no notification (#424 verify round 1)."""
    day = datetime.date.today().isoformat()
    prefix, colon = NOTE_LABELS[label]
    return f"{prefix}{day}{colon}{note}_" if note else f"{prefix}{day}_"


def _correct_marker(backup_id):
    # The local date, as the other modes' markers have; the backup id keeps
    # UTC with its Z (verify #351 round 10, #406).
    return f'<!-- idd:edit mode="correct" backup-id="{backup_id}" date="{datetime.date.today().isoformat()}" -->'


def _floor(scrub, *paths):
    """The least tier a body may go out at. A reply quoting user-pasted points
    carries both markers of idd-comment's reply template, and gh-egress refuses
    it at light (#272). prepare checks at the floor and prints FLOOR=272; the
    agent asks the #272 question and attests warn itself — apply refuses light
    for such a body and never raises the tier on the agent's behalf (verify
    #351 rounds 10–11)."""
    return "warn" if scrub == "light" and _reply_272(*paths) else scrub


def _reply_272(*paths):
    """A body quotes user-pasted points: both markers of idd-comment's reply
    template. The #272 question is asked at every tier, as idd-comment asks it
    (rules/privacy-scrubbing.md; verify #351 round 12). The old body counts
    too: a --replace that drops the marker must not skip the question (round 14)."""
    for path in paths:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        if "type=reply" in text and "points-from=user-pasted" in text:
            return True
    return False


def _refused(reason, work=None, extra=()):
    if work:
        shutil.rmtree(work, ignore_errors=True)
    print("RESULT=refused")
    print(f"REASON={reason}")
    for line in extra:
        print(line)
    return 4


def _mention_args(mentions):
    return [f"--mention-attested={mentions}"] if mentions else []


def correct_prepare_subcmd(argv):
    target, rest = _take_flag(argv, "--target")
    repo, rest = _take_flag(rest, "--repo")
    section, rest = _take_flag(rest, "--section")
    scope, rest = _take_flag(rest, "--scope")
    body_file, rest = _take_flag(rest, "--body-file")
    scrub, rest = _take_flag(rest, "--scrub-attested")
    m = _TARGET_RE.fullmatch(target or "")
    # The privacy self-review is attested by the caller, never assumed here:
    # gh-egress refuses a missing attestation (D2), and a default would defeat
    # it (verify #351 round 6).
    if rest or not m or not repo or not body_file or not scrub or not _REPO_RE.fullmatch(repo) or ".." in repo:
        err("ERROR: correct-prepare requires --target comment:<id>|issue:<n> --repo <owner/repo> "
            "(--section <heading> | --scope whole-comment) --body-file <path> --scrub-attested <level>")
        return 2
    kind, num = m.group(1), m.group(2)
    if bool(section) == bool(scope) or (scope and scope != "whole-comment"):
        err("Refuse: pass exactly one of --section <heading> or --scope whole-comment")
        return 3
    if kind == "issue" and scope:
        err("Refuse: an issue-body correction requires --section <heading> (#351).")
        return 3
    if section and not _ATX_HEADING_RE.fullmatch(section):
        err(f"ERROR: --section must be a markdown heading line (got: {section})")
        return 2
    if scrub not in _SCRUB_LEVELS:
        err(f"ERROR: --scrub-attested must be one of {', '.join(_SCRUB_LEVELS)}")
        return 2
    ok, code, content = read_body_file(body_file)
    if not ok:
        return code
    return _correct_prepare_text(target, kind, num, repo, section, scrub, content)


def _correct_prepare_text(target, kind, num, repo, section, scrub, content, keep=None):
    """correct-prepare once the corrected text is in hand. A run passes the
    text of its own body.md here instead of a path: the body-file gate only
    admits the temp dir of the current call, and a run may move between a
    sandboxed and an unsandboxed one (verify #351 round 9)."""
    if not content.strip() or not "\n".join(_strip_target_heading(
            _lines_of(content.replace("\r\n", "\n").replace("\r", "\n")), section or "-")).strip():
        # Only the target heading is no text either: it would empty the section.
        err("Refuse: --correct needs the corrected text; the body file is empty (#351).")
        return 2

    _remove_stale_work_dirs(keep=keep)
    work = tempfile.mkdtemp(prefix=CORRECT_WORK_PREFIX)   # mode 0700
    try:
        return _correct_prepare(work, target, kind, num, repo, section, scrub, content)
    except Exception as exc:   # noqa: BLE001 — never leave the wrong text behind
        err(f"✗ {target}: {type(exc).__name__}: {exc} — nothing was prepared")
        return _refused("check-failed", work)


def _correct_prepare(work, target, kind, num, repo, section, scrub, content):
    backup, body, preview = (os.path.join(work, n) for n in ("backup.md", "body.md", "preview.md"))
    with open(body, "w", encoding="utf-8") as fh:
        fh.write(content)
    endpoint = _endpoint(kind, num, repo)
    # Read first: a target that cannot be read is fetch-failed, not an author
    # question.
    if not _fetch_body(endpoint, backup):
        err(f"✗ cannot read {target} — nothing changed")
        return _refused("fetch-failed", work)
    rc = validate_target_subcmd([num if kind == "comment" else f"issue:{num}", repo, "false", "--correct"])
    if rc != 0:
        return _refused({4: "R5", 1: "author-unknown"}.get(rc, "check-failed"), work)
    # The archive must be writable before the user is asked to confirm (round
    # 5); checked after the read and the author gate, so a target that will be
    # refused anyway leaves nothing behind in the repository (round 7).
    problem = _archive_preflight()
    if problem:
        err(f"Refuse: {problem}; nothing was prepared (#351).")
        return _refused("archive", work)
    heading = section or "-"
    if heading == "-":
        with open(backup, encoding="utf-8", errors="replace") as fh:
            old_lines = _lines_of(fh.read().replace("\r\n", "\n").replace("\r", "\n"))
        if not "\n".join(_drop_top_markers(old_lines, _lines_of(content.replace("\r\n", "\n")))).strip():
            # Only a copy of the top marker is no text either (round 7).
            err("Refuse: --correct needs the corrected text; the replacement holds only the comment's marker (#351).")
            return _refused("empty", work)
    rc, reason = _check_correction([backup, heading, body])
    if rc != 0:
        return _refused(reason or "check-failed", work)
    rc, text = _compose(backup, heading, body, PLACEHOLDER_MARKER)
    if rc != 0:
        # compose's own exit 6 is a block the replacement leaves open (round 7)
        return _refused("unclosed-block" if rc == 6 else _CHECK_REASONS.get(rc, "check-failed"), work)
    with open(preview, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)
    ok, mentions = _existing_mentions(backup)
    if not ok:
        return _refused("egress", work)
    # The egress gates run before the preview, so a body gh-egress would refuse
    # is never confirmed or archived (round 3). Mentions the target already had
    # were published already; a mention the correction adds is still refused.
    floor = _floor(scrub, preview, backup)
    asked = scrub == "enforce" or _reply_272(preview, backup)   # what Step 3 asks about a --correct
    if asked and _unattended_cloud():
        err(f"✗ {target}: this correction is written after a person agreed to it, and nobody attends this cloud session — nothing was prepared")
        return _refused("unattended", work)
    code, said = _cloud_may_post(preview)
    if code == 1:
        err(f"✗ {target}: {said} — nothing was prepared (#778)")
        return _refused("egress", work)
    if _egress(["check", "--body-file", preview, "--scrub-attested", floor]
               + _mention_args(mentions) + _shown_args(said)) != 0:
        return _refused("egress", work)
    state = {
        "target": target, "kind": kind, "num": num, "repo": repo, "heading": heading,
        "scrub": scrub, "mentions": mentions,
        "sha": {n: _sha256(os.path.join(work, n)) for n in ("backup.md", "body.md", "preview.md")},
    }
    state_path = os.path.join(work, "state.json")
    with open(state_path, "w", encoding="utf-8") as fh:
        json.dump(state, fh)
    diff = os.path.join(work, "diff.txt")
    _write_diff(backup, preview, diff)
    print(f"WORK={work}")
    print(f"PREVIEW={preview}")
    print(f"DIFF={diff}")
    _print_floor(preview, backup)
    _print_shown(said)
    if cloudsession.is_cloud():
        # said before the write, not after it (#958, proposal A)
        err(f"⚠ {target}: this is a cloud session. The archive of the replaced text goes away with this container, so "
            f"`restore` works only while it lives; afterwards {HISTORY}. Tell the person before you apply.")
        print("ARCHIVE=container-only")
    # The caller keeps this hash and hands it back to apply: the binding to what
    # the user confirmed lives outside the working directory (round 5).
    print(f"STATE={_sha256(state_path)}")
    return 0


_CHECK_REASONS = {6: "protected", 1: "section-not-found", EXIT_PARSER: "parser-unavailable",
                  EXIT_AMBIGUOUS: "section-ambiguous"}


def _archive_preflight():
    """Why the archive could not be written from here, or None."""
    root, why = _main_worktree()
    if root is None:
        return f"the correction archive is kept in the repository's main working tree, and {why}; run from inside that one"
    problem = _archive_path_problem(root) or _tracks_archive(root)
    if problem:
        return problem
    # Every existing component must be a directory and the deepest one
    # writable, or the archive write fails after confirmation (round 6).
    path = root
    for part in ARCHIVE_REL.split(os.sep):
        path = os.path.join(path, part)
        if not os.path.exists(path):
            path = os.path.dirname(path)
            break
        if not os.path.isdir(path):
            return f"cannot create the archive directory: {os.path.relpath(path, root)} is not a directory"
    if not os.access(path, os.W_OK | os.X_OK):
        return f"cannot create the archive directory: {os.path.relpath(path, root)} is not writable"
    return _ensure_ignored(root, os.path.join(ARCHIVE_REL, "preflight.md"))


def _remove_stale_work_dirs(max_age=86400, keep=None):
    """Working directories left by a run that never reached apply or discard
    (a closed session) hold the uncorrected text; drop those older than a day.
    `keep` holds the run being served and its working copies: a user may
    answer the next day (verify #351 rounds 10–11)."""
    tmp = os.path.realpath(tempfile.gettempdir())
    try:
        names = os.listdir(tmp)
    except OSError:
        return
    now = datetime.datetime.now().timestamp()
    for name in names:
        # a --correct working copy or an abandoned run: both hold the old text
        if not name.startswith((CORRECT_WORK_PREFIX, RUN_PREFIX)):
            continue
        path = os.path.join(tmp, name)
        if keep and os.path.realpath(path) in keep:
            continue
        try:
            st = os.lstat(path)
        except OSError:
            continue
        if st.st_uid == os.getuid() and not os.path.islink(path) and now - st.st_mtime > max_age:
            shutil.rmtree(path, ignore_errors=True)


def _state_problem(state):
    """Why a state.json cannot be trusted as prepare wrote it, or None."""
    m = _TARGET_RE.fullmatch(str(state.get("target", "")))
    if not m or m.group(1) != state.get("kind") or m.group(2) != state.get("num"):
        return "the prepared target is malformed"
    repo = str(state.get("repo", ""))
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        return "the prepared repository is malformed"
    heading = state.get("heading")
    if heading != "-" and not _ATX_HEADING_RE.fullmatch(str(heading)):
        return "the prepared section is malformed"
    if state.get("scrub") not in _SCRUB_LEVELS or not re.fullmatch(r"[A-Za-z0-9,-]*", str(state.get("mentions", ""))):
        return "the prepared egress settings are malformed"
    sha = state.get("sha")
    if (not isinstance(sha, dict) or set(sha) != {"backup.md", "body.md", "preview.md"}
            or not all(isinstance(v, str) and re.fullmatch(r"[0-9a-f]{64}", v) for v in sha.values())):
        return "the prepared file hashes are malformed"
    return None


def _own_work_dir(work, any_parent=False):
    """The working directory prepare made, else None: a direct child of this
    user's temp directory with the prefix, a real directory owned by this user
    and closed to others, holding state.json. Within a run (any_parent), the
    path comes from the run's own ledger and may sit in another call's temp
    dir (round 8)."""
    if not work:
        return None
    real = os.path.realpath(work)
    if ((not any_parent and os.path.dirname(real) != os.path.realpath(tempfile.gettempdir()))
            or not os.path.basename(real).startswith(CORRECT_WORK_PREFIX)
            or os.path.islink(work)):
        return None
    try:
        st = os.lstat(real)
    except OSError:
        return None
    if st.st_uid != os.getuid() or st.st_mode & 0o077 or not os.path.isfile(os.path.join(real, "state.json")):
        return None
    return real


def correct_discard_subcmd(argv):
    work, rest = _take_flag(argv, "--work")
    real = _own_work_dir(work)
    if rest or real is None:
        err("ERROR: correct-discard requires --work <the WORK directory correct-prepare printed>")
        return 2
    shutil.rmtree(real, ignore_errors=True)
    return 0


def correct_apply_subcmd(argv):
    work, rest = _take_flag(argv, "--work")
    state_sha, rest = _take_flag(rest, "--state")
    shown, rest = _take_flag(rest, "--shown")
    real = _own_work_dir(work)
    if rest or real is None or not state_sha or not re.fullmatch(r"[0-9a-f]{64}", state_sha):
        err("ERROR: correct-apply requires --work <WORK> --state <STATE>, and --shown <SHOWN> when there is one, all as "
            "correct-prepare printed them")
        return 2
    ready, shown = _shown_ready("the prepared correction", os.path.join(real, "preview.md"), shown or "", "correct-apply")
    if not ready:
        return 2
    try:
        return _correct_apply(real, state_sha, shown=shown)
    finally:
        # The working copies hold the wrong text; nothing of them outlives apply.
        shutil.rmtree(real, ignore_errors=True)


def _correct_apply(work, state_sha, scrub=None, shown=""):
    import hashlib
    state_path = os.path.join(work, "state.json")
    # One read: the bytes that are hashed are the bytes that are used (round 6).
    with open(state_path, "rb") as fh:
        state_bytes = fh.read()
    if hashlib.sha256(state_bytes).hexdigest() != state_sha:
        err("✗ the prepared state changed after the preview — nothing archived or written")
        return _refused("differs-from-preview")
    try:
        state = json.loads(state_bytes.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        state = {}
    problem = _state_problem(state) if isinstance(state, dict) else "the prepared state is malformed"
    if problem:
        err(f"✗ {problem} — nothing archived or written")
        return _refused("differs-from-preview")
    backup, body, preview = (os.path.join(work, n) for n in ("backup.md", "body.md", "preview.md"))
    for name in ("backup.md", "body.md", "preview.md"):
        path = os.path.join(work, name)
        if not os.path.isfile(path) or _sha256(path) != state["sha"][name]:
            err(f"✗ {name} changed after the preview — nothing archived or written")
            return _refused("differs-from-preview")
    kind, num, repo, heading = state["kind"], state["num"], state["repo"], state["heading"]
    # The gates run again before anything is written — on the previewed copy,
    # which the re-fetch below must still equal — so the network round-trips
    # they need sit before the re-fetch, not between it and the write (round 6).
    rc = validate_target_subcmd([num if kind == "comment" else f"issue:{num}", repo, "false", "--correct"])
    if rc != 0:
        return _refused({4: "R5", 1: "author-unknown"}.get(rc, "check-failed"))
    rc, reason = _check_correction([backup, heading, body])
    if rc != 0:
        return _refused(reason or "check-failed")
    rc, text = _compose(backup, heading, body, PLACEHOLDER_MARKER)
    with open(preview, encoding="utf-8", newline="") as fh:
        if rc != 0 or text != fh.read():
            return _refused("differs-from-preview")
    endpoint = _endpoint(kind, num, repo)
    current = os.path.join(work, "current.md")
    if not _fetch_body(endpoint, current):
        err(f"✗ cannot re-read {state['target']} — nothing archived or written")
        return _refused("fetch-failed")
    if _sha256(current) != state["sha"]["backup.md"]:
        err(f"✗ {state['target']} changed since the preview — nothing archived or written; run again to see the new version")
        return _refused("changed-since-preview")
    attested = scrub or state["scrub"]
    if _floor(attested, preview, backup) != attested:
        # before the archive: the write would be refused anyway (#272, round 12)
        err(f"✗ {state['target']} quotes user-pasted points (#272): prepare it again with --scrub-attested warn "
            "after the #272 question — nothing archived or written")
        return _refused("egress")
    code, said = _cloud_may_post(preview, shown)
    if code != 0:
        # before the archive: the write would be refused anyway (#778)
        err(f"✗ {state['target']}: {said if code == 1 else 'the person has to see the whole text first'} — nothing archived or written")
        return _refused("egress")
    with open(backup, "rb") as fh:
        rc, backup_id = _archive_write(kind, num, fh.read(), repo)
    if rc != 0:
        return _refused("archive")
    if scrub:
        # the tier the privacy review attested at apply, at least the prepared one (round 9)
        state = dict(state, scrub=scrub)
    try:
        return _correct_write(work, state, endpoint, backup, body, backup_id, shown)
    except Exception as exc:   # noqa: BLE001 — after the archive, report honestly
        # The write may or may not have happened; "nothing changed" would be a
        # guess. The archive exists, so its id is printed (round 6).
        err(f"⚠ {state['target']}: {type(exc).__name__}: {exc} after archiving — check it by hand")
        print("RESULT=unverified")
        print("REASON=exception")
        print(f"BACKUP_ID={backup_id}")
        return 7


def _correct_write(work, state, endpoint, backup, body, backup_id, shown=""):
    kind, num, repo, heading = state["kind"], state["num"], state["repo"], state["heading"]
    marker = _correct_marker(backup_id)
    rc, new_text = _compose(backup, heading, body, marker)
    if rc != 0:
        return _refused("replace", extra=(f"BACKUP_ID={backup_id}",))
    new_file = os.path.join(work, "new.md")
    with open(new_file, "w", encoding="utf-8", newline="") as fh:
        fh.write(new_text)
    digest = ""
    if shown:
        # The person saw the preview, whose marker says "(assigned after
        # confirmation)"; the text that is sent has the backup id there and
        # nothing else may differ (#958). Then its own digest names what they saw.
        with open(os.path.join(work, "preview.md"), encoding="utf-8", newline="") as fh:
            same = new_text.count(marker) == 1 and new_text.replace(marker, PLACEHOLDER_MARKER) == fh.read()
        code, digest = _lib("idd_cloud_shown_sum", os.devnull, new_file)
        if not same or code != 0 or not digest:
            err(f"✗ {state['target']}: the text to write is not the one the person saw — nothing was written")
            return _refused("differs-from-preview", extra=(f"BACKUP_ID={backup_id}",))
    print(f"SCRUB={state['scrub']}")   # the tier the write goes out at
    # A correction may drop a heading of the comment on purpose: the person saw both versions, and the bytes it replaces
    # were just read and compared with the previewed ones, so the wrapper's own look (#858) has nothing to add.
    verb = ["edit-comment", num, "--allow-heading-loss"] if kind == "comment" else ["edit", num]
    rc = _egress(verb + ["--repo", repo, "--body-file", new_file, "--scrub-attested", state["scrub"]]
                 + _mention_args(state["mentions"]) + _shown_args(digest))
    if rc >= 10:
        return _refused("egress", extra=(f"BACKUP_ID={backup_id}",))
    if rc != 0:
        # A failed call does not prove nothing was written: read it back (round 5).
        after = os.path.join(work, "after-failure.md")
        readable = _fetch_body(endpoint, after)
        if readable and _sha256(after) == state["sha"]["backup.md"]:
            err(f"✗ gh failed the write for {state['target']} (rc={rc}); re-read shows it unchanged. The archive {backup_id} stays.")
            print("RESULT=write-failed")
            print(f"RC={rc}")
            print(f"BACKUP_ID={backup_id}")
            return 4
        why = "no longer reads as before" if readable else "could not be read again"
        err(f"⚠ gh reported a failed write for {state['target']} (rc={rc}), but the target {why} — check it by hand")
        print("RESULT=unverified")
        print(f"BACKUP_ID={backup_id}")
        return 7
    # Byte for byte: a body with extra newlines or other line endings is not
    # what was sent (round 6).
    readback = os.path.join(work, "readback.md")
    confirmed = _fetch_body(endpoint, readback)
    if confirmed:
        with open(readback, "rb") as fh:
            confirmed = fh.read() == new_text.encode("utf-8")
    if not confirmed:
        err(f"⚠ {state['target']} was written but does not read back as sent — check it by hand")
        print("RESULT=unverified")
        print(f"BACKUP_ID={backup_id}")
        return 7
    proc = _gh(["api", endpoint, "--jq", ".html_url"])
    url = proc.stdout.decode("utf-8", errors="replace").strip() if proc is not None and proc.returncode == 0 else ""
    print("RESULT=edited")
    print(f"BACKUP_ID={backup_id}")
    print(f"URL={url}")
    return 0



# ───────────────────────────────────────────────────────────────────────
# One /idd-edit run: run-start → prepare → apply | discard → finish (#351)
# ───────────────────────────────────────────────────────────────────────
# The preview, the user's confirmation and the write are separate tool calls,
# and shell state does not survive them: verify rounds 6 and 7 found a skill
# whose post-confirmation blocks read variables, arrays, a loop and an exit
# code that a new call no longer had. The run's state lives here instead, in a
# private run directory; every skill block is one command that takes only the
# values an earlier block printed (RUN, TARGET, SCRUB, and STATE for
# --correct). The run's exit code comes from `finish`.
RUN_PREFIX = "idd-run-"
BACKUP_DIR_NAME = "idd-edit-backup"
BACKUP_DAYS = 7   # a backup is for putting an edit back; an older one only keeps replaced text readable (#378)
BACKUP_FILE_RE = re.compile(r"(?:comment-[0-9]+|issue-[0-9]+-body)-([0-9]{9,12})(?:-[0-9]+)?\.md")
_OUTCOMES = ("prepared", "edited", "refused", "declined", "write-failed", "unverified", "egress-refused")


def _write_diff(old_path, new_path, dest):
    import difflib
    # Lines end at \r\n, \r or \n, as CommonMark and GitHub read them:
    # splitlines also breaks at \x0c, \x85 and the like and marked those as
    # the end of the file (rounds 10–11).
    split = re.compile(r"[^\r\n]*(?:\r\n|\r|\n)|[^\r\n]+$")
    with open(old_path, encoding="utf-8", errors="replace", newline="") as fh:
        old = split.findall(fh.read())
    with open(new_path, encoding="utf-8", errors="replace", newline="") as fh:
        new = split.findall(fh.read())
    with open(dest, "w", encoding="utf-8", newline="") as fh:
        for line in difflib.unified_diff(old, new, "current", "after this edit"):
            if line.endswith("\r"):
                # a lone \r would put the next record on the same screen line (round 12)
                line = line[:-1] + "\n"
            # as diff(1) does: a last line without a newline would otherwise be
            # glued to the next one on screen (verify #351 round 9)
            fh.write(line if line.endswith(("\n", "\r")) else line + "\n\\ No newline at end of file\n")


def _captured(fn, *args):
    """(exit code, stdout) of a subcommand function, its stdout replayed."""
    import contextlib
    import io
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = fn(*args)
    out = buf.getvalue()
    sys.stdout.write(out)
    return rc, out


def _kv(text):
    out = {}
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        if sep and re.fullmatch(r"[A-Z_]+", key) and key not in out:
            out[key] = value
    return out


def _scrub_tier(repo):
    """rules/privacy-scrubbing.md: third-party → enforce, own public → warn,
    own private → light. A failed probe is third-party (fail-safe). In a cloud
    session, where `gh repo view` is GraphQL and blocked, the same fields come
    over REST (#958)."""
    if cloudsession.is_cloud():
        rest = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib", "gh-rest.sh")
        proc = subprocess.run(["bash", rest, "repo-view", "--repo", repo, "--json", "viewerPermission,isPrivate"], capture_output=True)
    else:
        proc = _gh(["repo", "view", repo, "--json", "viewerPermission,isPrivate"])
    data = {}
    if proc is not None and proc.returncode == 0:
        try:
            data = json.loads(proc.stdout.decode("utf-8"))
        except ValueError:
            data = {}
    if isinstance(data, dict) and data.get("viewerPermission") in ("WRITE", "MAINTAIN", "ADMIN"):
        return "light" if data.get("isPrivate") is True else "warn"
    return "enforce"


def scrub_tier_subcmd(argv):
    if len(argv) != 1 or not _REPO_RE.fullmatch(argv[0]) or ".." in argv[0]:
        err("ERROR: scrub-tier requires <owner/repo>")
        return 2
    print(_scrub_tier(argv[0]))
    return 0


def _cloud_ready(repo):
    """The privacy tier once this cloud session can post (scripts/cloud-post-prep.sh:
    the hold, the repository, the packages of the comment check), or None when it
    says why it cannot (#958). Its lines go to stderr: stdout is KEY=value."""
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cloud-post-prep.sh")
    proc = subprocess.run(["bash", script, "--repo", repo, "--for", "idd-edit"], stdout=subprocess.PIPE)
    lines = proc.stdout.decode("utf-8", errors="replace").splitlines()
    for line in lines:
        if not line.startswith("SCRUB="):
            err(line)
    if proc.returncode != 0:
        return None
    tier = lines[-1][len("SCRUB="):] if lines and lines[-1].startswith("SCRUB=") else ""
    return tier if tier in _SCRUB_LEVELS else "enforce"


def _own_run_dir(run):
    """The run directory run-start made, else None: named idd-run-*, a real
    directory owned by this user and closed to others, holding run.json. Not
    tied to this call's temp dir: a sandboxed call and an unsandboxed one see
    different TMPDIRs, and a run must survive both (verify #351 round 8)."""
    if not run:
        return None
    real = os.path.realpath(run)
    if not os.path.basename(real).startswith(RUN_PREFIX) or os.path.islink(run):
        return None
    try:
        st = os.lstat(real)
    except OSError:
        return None
    if st.st_uid != os.getuid() or st.st_mode & 0o077 or not os.path.isfile(os.path.join(real, "run.json")):
        return None
    # What run-start writes, and nothing else: a run directory is found by its
    # path alone, so its contents are checked as run-start would have made
    # them — the same gates (R5's reason pair, the repo shape, the tier), and a
    # body that is a plain file, not a link to one (verify #351 round 9).
    body = os.path.join(real, "body.md")
    if os.path.islink(body) or not os.path.isfile(body):
        return None
    try:
        meta = _run_meta(real)
    except (OSError, ValueError):
        return None
    if _run_meta_problem(meta):
        return None
    return real


def _run_meta(real):
    with open(os.path.join(real, "run.json"), encoding="utf-8") as fh:
        return json.load(fh)


def _run_meta_problem(meta):
    if not isinstance(meta, dict) or meta.get("mode") not in _MODE_FLAGS:
        return "mode"
    repo = str(meta.get("repo", ""))
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        return "repo"
    if meta.get("scrub") not in _SCRUB_LEVELS or meta.get("override") not in ("true", "false"):
        return "settings"
    if meta["override"] == "true" and not meta.get("reason"):
        return "override without reason"
    if meta.get("scope") not in ("", "whole-comment"):
        return "scope"
    if meta.get("section") and not _ATX_HEADING_RE.fullmatch(str(meta["section"])):
        return "section"
    targets, picks = meta.get("targets"), meta.get("picks")
    if (not isinstance(targets, list) or not all(isinstance(x, str) and _TARGET_RE.fullmatch(x) for x in targets)
            or not isinstance(picks, list) or not all(isinstance(x, str) and re.fullmatch(r"[0-9]{1,18}", x) for x in picks)):
        return "targets"
    return None


def _comment_issue(repo, num):
    """(True, the issue number a comment belongs to, or None), or (False, None)
    when the comment cannot be read."""
    proc = _gh(["api", f"repos/{repo}/issues/comments/{num}", "--jq", ".issue_url"])
    if proc is None or proc.returncode != 0:
        return False, None
    m = re.search(r"/issues/([0-9]+)$", proc.stdout.decode("utf-8", errors="replace").strip())
    return True, (m.group(1) if m else None)


def _record(real, target, outcome, **extra):
    rec = {"target": target, "outcome": outcome}
    rec.update({k: v for k, v in extra.items() if v})
    with open(os.path.join(real, "ledger.jsonl"), "a", encoding="utf-8") as fh:
        fh.write(json.dumps(rec) + "\n")
    os.utime(real)   # a run in use is not stale: the sweep reads the directory's mtime


def _latest(real):
    """[(target, its last record)] in the order targets first appeared."""
    order, last = [], {}
    try:
        with open(os.path.join(real, "ledger.jsonl"), encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                rec = json.loads(line)
                if rec["target"] not in last:
                    order.append(rec["target"])
                elif last[rec["target"]].get("pick") and not rec.get("pick"):
                    rec["pick"] = last[rec["target"]]["pick"]   # which #N it came from stays known
                last[rec["target"]] = rec
    except FileNotFoundError:
        pass
    return [(t, last[t]) for t in order]


def run_start_subcmd(argv):
    default_repo, rest = _take_flag(argv, "--default-repo")
    if not rest or rest[0] != "--":
        err("ERROR: run-start requires [--default-repo owner/repo] -- <the /idd-edit arguments>")
        return 2
    rc, state, targets = _parse_args(rest[1:])
    if rc != 0:
        return rc
    if not state["mode"]:
        # without one, prepare treated the run as a --replace (round 8)
        err("ERROR: give a mode: --append, --replace, --prepend-note or --correct")
        return 2
    if state["mode"] == "--correct" and state["reason"]:
        err("Note: --correct does not publish --reason (its marker carries only the backup id "
            "and the date); say why in the conversation, or add an --append note (#351).")
    if state["mode"] == "--correct" and not "\n".join(_strip_target_heading(
            _lines_of(state["body_input"].replace("\r\n", "\n")), state["section_flag"] or "-")).strip():
        err("Refuse: --correct needs the corrected text; the body holds only the target heading (#351).")
        return 2
    if state["note"] and state["mode"] != "--correct":
        err("ERROR: --note belongs to --correct; the other modes say why with --reason")
        return 2
    # Whether the flag was given decides, not whether its value is empty:
    # `--note-label=` is a value outside the list, not the default (review of PR #799).
    if state["note_label"] is not None and state["mode"] != "--correct":
        err("ERROR: --note-label belongs to --correct; the other modes write no visible correction line")
        return 2
    if state["note_label"] is not None and state["note_label"] not in NOTE_LABELS:
        err(f"ERROR: --note-label must be zh or en (got: '{state['note_label']}'); without the flag the label follows the corrected text")
        return 2
    if state["mode"] == "--correct":
        note = state["note"]
        if len(note) > NOTE_MAX or any(ch in "<>" or unicodedata.category(ch) in ("Cc", "Cf", "Zl", "Zp") for ch in note):
            err(f"ERROR: --note must be one line of at most {NOTE_MAX} characters, without <, >, control or "
                "bidirectional characters")
            return 2
        # A line from an earlier correction at the end of the replacement would
        # stand next to the new one and may state what is now wrong (round 2).
        # Only the trailing group a copied section or comment ends with is
        # touched: the earlier visible line, its correct marker (round 3), and
        # other IDD markers the comment carries between them (round 5). The
        # visible line and the correct marker are dropped, other markers kept.
        # Anything before that group is the user's text and stays as it is:
        # stripping it rewrote text nobody reviews (round 6), refusing it blocked
        # corrections main accepts (round 7).
        lines = state["body_input"].replace("\r\n", "\n").replace("\r", "\n").rstrip("\n").split("\n")
        tail = []
        while lines and (not lines[-1].strip() or NOTE_LINE_RE.fullmatch(lines[-1].rstrip())
                         or IDD_MARKER_RE.fullmatch(lines[-1].rstrip())):
            tail.insert(0, lines.pop().rstrip())
        lines += [l for l in tail if IDD_MARKER_RE.fullmatch(l) and not l.startswith(CORRECT_MARKER_PREFIX)]
        text = [l for l in _strip_target_heading(lines, state["section_flag"] or "-")
                if l.strip() and not IDD_MARKER_RE.fullmatch(l.strip())]
        if not text:
            err("Refuse: --correct needs the corrected text; the body holds only the target heading, IDD markers "
                "or earlier visible lines (#351, #424).")
            return 2
        state["body_input"] = "\n".join(lines) + "\n\n" + _correct_note_line(note, state["note_label"] or _label_for(text, note)) + "\n"
    repo = state["repo"] or default_repo or ""
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        err("ERROR: no repository: pass --repo owner/repo, or --default-repo from the IDD config")
        return 2
    tier = None
    if cloudsession.is_cloud():
        tier = _cloud_ready(repo)
        if tier is None:
            return 1
    resolved, picks = [], []
    for target in targets:
        if target.startswith(("comment:", "issue:")):
            if not _TARGET_RE.fullmatch(target):
                err(f"ERROR: invalid target (the id must be numeric): {target}")
                return 2
            resolved.append(target)
            continue
        number = target[1:]
        if not re.fullmatch(r"[0-9]{1,18}", number):
            err(f"ERROR: invalid issue number: {target}")
            return 2
        number = str(int(number))   # #007 is #7 (verify #351 round 10)
        if state["last"] != "true":
            picks.append(number)
            continue
        # every page: the newest comment is on the last one (round 4)
        proc = _gh(["api", f"repos/{repo}/issues/{number}/comments", "--paginate", "--jq", ".[-1].id"])
        if proc is None or proc.returncode != 0:
            err(f"✗ cannot read the comments of #{number}; nothing was changed")
            return 1
        ids = proc.stdout.decode("utf-8", errors="replace").split()
        if not ids or not re.fullmatch(r"[0-9]+", ids[-1]):
            err(f"ERROR: #{number} has no comments; nothing to edit")
            return 2
        resolved.append(f"comment:{ids[-1]}")
    resolved = list(dict.fromkeys(resolved))   # a target named twice is edited once
    picks = list(dict.fromkeys(picks))
    _remove_stale_work_dirs()   # every mode, not only --correct, leaves runs holding old text
    scrub = tier or _scrub_tier(repo)
    _prune_backups()
    run = tempfile.mkdtemp(prefix=RUN_PREFIX)   # mode 0700
    with open(os.path.join(run, "body.md"), "w", encoding="utf-8", newline="") as fh:
        fh.write(state["body_input"])
    meta = {"mode": state["mode"], "scope": state["scope_flag"], "section": state["section_flag"],
            "reason": state["reason"], "override": state["override"], "repo": repo, "scrub": scrub,
            "targets": resolved, "picks": picks}
    with open(os.path.join(run, "run.json"), "w", encoding="utf-8") as fh:
        json.dump(meta, fh)
    print(f"RUN={run}")
    print(f"REPO={repo}")
    print(f"SCRUB={scrub}")
    for target in resolved:
        print(f"TARGET={target}")
    for number in picks:
        print(f"PICK=#{number}")
    return 0


def _run_args(argv, *flags):
    """(run dir, target, {flag: value}) or None when the call is malformed."""
    run, rest = _take_flag(argv, "--run")
    target, rest = _take_flag(rest, "--target")
    values = {}
    for flag in flags:
        values[flag], rest = _take_flag(rest, flag)
    real = _own_run_dir(run)
    if rest or real is None or not _TARGET_RE.fullmatch(target or ""):
        return None
    return real, target, values


def prepare_subcmd(argv):
    parsed = _run_args(argv, "--pick")
    if parsed is None:
        err("ERROR: prepare requires --run <RUN> --target <TARGET> [--pick <N>], as run-start printed them")
        return 2
    real, target, values = parsed
    meta = _run_meta(real)
    pick = values["--pick"] or ""
    if pick and not re.fullmatch(r"[0-9]{1,18}", pick):
        err(f"ERROR: --pick takes an issue number (got: {pick})")
        return 2
    if pick:
        pick = str(int(pick))   # #007 is #7 (verify #351 round 10)
    rows = dict(_latest(real))
    if pick:
        # A PICK is settled by its own record: which #N chose which comment,
        # checked to be that issue's comment (verify #351 round 9: counting
        # extra targets named the wrong #N, or let a wrong one through).
        if pick not in meta["picks"] or f"#{pick}" in rows or any(r.get("pick") == pick for r in rows.values()):
            err(f"ERROR: #{pick} is not an open PICK of this run")
            return 2
        readable, issue = (_comment_issue(meta["repo"], target.split(":", 1)[1])
                           if target.startswith("comment:") else (True, None))
        if not readable:
            # not recorded: the PICK stays open for a retry (verify #351 round 10)
            err(f"✗ cannot read {target} — nothing changed; #{pick} can be prepared again")
            print("RESULT=refused")
            print("REASON=fetch-failed")
            return 4
        if issue != pick:
            err(f"✗ {target} is not a comment of #{pick} — nothing changed")
            _record(real, f"#{pick}", "refused", reason="not-in-pick")
            print("RESULT=refused")
            print("REASON=not-in-pick")
            return 4
        if target in rows:
            # the pick names a target this run already has: settled by it
            _record(real, f"#{pick}", "merged", via=target)
            print(f"RESULT=merged")
            return 0
    elif target not in meta["targets"]:
        err(f"ERROR: {target} is not a target of this run; run-start printed its targets "
            "(a comment chosen for a PICK=#N is prepared with --pick N)")
        return 2
    if target in rows:
        err(f"ERROR: {target} was already prepared in this run")
        return 2
    if meta["mode"] == "--correct":
        with open(os.path.join(real, "body.md"), encoding="utf-8", newline="") as fh:
            content = fh.read()
        kind, num = target.split(":", 1)
        # the run and the working copies its ledger names are the run's own
        keep = {real} | {os.path.realpath(r["work"]) for r in rows.values() if r.get("work")}
        rc, out = _captured(_correct_prepare_text, target, kind, num, meta["repo"],
                            meta["section"] or None, meta["scrub"], content, keep)
        result = _kv(out)
        if rc == 0:
            _record(real, target, "prepared", work=result.get("WORK"), pick=pick)
        elif not (pick and result.get("REASON") in _UNREAD):
            # a PICK whose comment could not be read stays open (round 11)
            _record(real, target, "refused", reason=result.get("REASON") or "check-failed", pick=pick)
        return rc
    kind, num = target.split(":", 1)
    if kind != "comment" and meta["mode"] != "--append":
        err("Refuse: an issue:<N> target is only accepted with --correct or --append (#347)")
        return 2
    return _edit_prepare(real, meta, target, num, pick)


# a read that failed: a PICK it happened on stays open for a retry (rounds 11–12)
_UNREAD = ("fetch-failed", "author-unknown")


def _edit_refused(real, target, reason, pick=""):
    if not (pick and reason in _UNREAD):
        # a PICK whose comment could not be read stays open (round 11)
        _record(real, target, "refused", reason=reason, pick=pick)
    print("RESULT=refused")
    print(f"REASON={reason}")
    return 4


def _work_name(target):
    """The run's folder for one target: comment-<id>, or issue-<n> (#347)."""
    return target.replace(":", "-")


def _edit_backup(num, text, kind="comment"):
    """A copy of the comment or issue body before the edit, kept after the run
    so it can be put back: <temp dir>/idd-edit-backup/comment-<id>-<unix time>.md,
    or issue-<n>-body-<unix time>.md."""
    base = _backup_dir()
    if base is None:
        return None
    stem = f"{'comment-' + num if kind == 'comment' else 'issue-' + num + '-body'}-{int(datetime.datetime.now().timestamp())}"
    for k in range(1, 100):
        path = os.path.join(base, stem + ("" if k == 1 else f"-{k}") + ".md")
        try:
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        except OSError:
            return None
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as fh:
            fh.write(text)
        return path
    return None


def _prune_backups():
    """Delete the backups older than BACKUP_DAYS, by the time in their own names; every run does it, whatever its mode.
    Only files with a name this helper writes, owned by this user; a symbolic link is left. A file that cannot be
    deleted does not stop the edit."""
    limit = datetime.datetime.now().timestamp() - BACKUP_DAYS * 86400
    found = []
    for base in (BACKUP_DIR_NAME, f"{BACKUP_DIR_NAME}-{os.getuid()}"):
        base = os.path.join(os.path.realpath(tempfile.gettempdir()), base)
        try:
            found += [] if os.path.islink(base) else [os.path.join(base, name) for name in os.listdir(base)]
        except OSError:
            continue
    for path in found:
        m = BACKUP_FILE_RE.fullmatch(os.path.basename(path))
        try:
            st = os.lstat(path)
            if m and int(m.group(1)) < limit and stat.S_ISREG(st.st_mode) and st.st_uid == os.getuid():
                os.unlink(path)
        except OSError:
            continue


def _backup_dir():
    """<temp dir>/idd-edit-backup, private to this user. 3.4.0 made it with
    `mkdir -p` (0755): ours, so it is tightened rather than refused, which
    failed every edit after an upgrade on Linux (verify #351 round 8). One
    owned by someone else, or a symlink, is not used; a per-user name is."""
    root = os.path.realpath(tempfile.gettempdir())
    for name in (BACKUP_DIR_NAME, f"{BACKUP_DIR_NAME}-{os.getuid()}"):
        base = os.path.join(root, name)
        try:
            os.makedirs(base, mode=0o700, exist_ok=True)
            st = os.lstat(base)
        except OSError:
            continue
        if os.path.islink(base) or not os.path.isdir(base) or st.st_uid != os.getuid():
            continue
        if st.st_mode & 0o077:
            try:
                os.chmod(base, 0o700)
            except OSError:
                continue
        return base
    # Both names taken by someone else (a shared /tmp): a fresh private one,
    # printed as BACKUP= like any other (verify #351 round 9).
    try:
        return tempfile.mkdtemp(prefix=f"{BACKUP_DIR_NAME}-")
    except OSError:
        return None


def _backup_ref(path):
    """How a --replace marker names its backup: the directory and file name,
    not the machine's temp path (it was published, and refused by egress when
    the temp dir sits under /Users — verify #351 round 8)."""
    return os.path.join(os.path.basename(os.path.dirname(path)), os.path.basename(path))


def _issue_append(old_text, block):
    """(reason or None, new body): `block` (lines) put into an issue body right
    above its Current Status block, or at the end when the body has none (#347).

    idd-update rewrites the body from `## Current Status` (with the `---` right
    above it) to the end, so text added below that line would be lost at the
    next update (#345). The anchor is found the way idd-update's splice finds
    it (scripts/lib/current_status_splice.py): the top-level ATX heading whose
    line is `## Current Status`, read with the pinned parser. Everything that
    was in the body stays byte for byte, above and below the new block."""
    if "\r" in old_text.replace("\r\n", ""):
        err("Refuse: the issue body has a carriage return that is not part of a CRLF line break, so where "
            "Current Status begins cannot be told; nothing was changed (#347).")
        return "protected", None
    eol = "\r\n" if "\r\n" in old_text else "\n"
    lines = old_text.split("\n")
    ends_open = bool(lines) and lines[-1] == ""
    if ends_open:
        lines.pop()
    plain = [l[:-1] if l.endswith("\r") else l for l in lines]

    def anchors_of(rows):
        blocks = _Blocks(rows)
        return [i for i in sorted(blocks.atx) if blocks.headings[i] == 2 and rows[i] == _CURRENT_STATUS], blocks

    for line in block:
        if line.startswith(_CURRENT_STATUS) or line.startswith(_CLARITY_PREFIX):
            err(f"Refuse: the text to append holds '{line}', a heading managed by "
                f"{'idd-update' if line.startswith(_CURRENT_STATUS) else 'idd-clarify'}; nothing was changed (#347).")
            return "protected", None
    try:
        anchors, blocks = anchors_of(plain)
        added = _Blocks(block)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was composed")
        return "parser-unavailable", None
    if len(anchors) > 1:
        err("Refuse: the issue body has more than one '## Current Status' heading, so which one idd-update "
            "owns cannot be told; nothing was changed (#347).")
        return "protected", None
    # HTML other than the edit markers (one-line comments, each its own block):
    # idd-update does not rebuild a body that has HTML above Current Status,
    # because where GitHub ends such a block cannot be told from the parse.
    if any(i not in added.html_starts or not _is_marker(block[i]) for i in added.opaque - added.code) or added.html_inline:
        err("Refuse: the text to append holds HTML. idd-update does not rebuild Current Status in a body that "
            "has HTML above it, so the issue's status would stop being updated. Write the text in Markdown "
            "and try again (#347).")
        return "protected", None
    if anchors:
        m = anchors[0]
        # the `---` idd-update writes right above the heading goes with its block
        for rule in sorted(blocks.rules):
            if rule < m and plain[rule].strip(" \t") == "---" and all(not plain[k].strip(" \t") for k in range(rule + 1, m)):
                m = rule
    else:
        m = len(plain)
    # No line of the body is dropped: the blank lines that stand above the
    # Current Status block (or at the end of a body without one) stay where
    # they are, and the section goes in after them. A blank line is added
    # before the section only where the line above it is not blank already.
    head, tail = lines[:m], lines[m:]
    gap = [eol[:-1]] if head and plain[m - 1].strip(" \t") else []
    new_lines = head + gap + [l + eol[:-1] for l in block] + ([eol[:-1]] + tail if tail else [])
    # What was composed is read again: the block must not have changed what
    # follows it (a fence left open would swallow Current Status), and the
    # anchor must be the one heading it was, at the line it now stands on.
    new_plain = [l[:-1] if l.endswith("\r") else l for l in new_lines]
    try:
        new_anchors, new_blocks = anchors_of(new_plain)
    except ParserUnavailable as e:
        err(f"ERROR: {e}; nothing was composed")
        return "parser-unavailable", None
    shift = len(new_lines) - len(tail) - m
    moved = [(m + k, m + k + shift) for k in range(len(tail))]
    marker_at = [len(head) + len(gap) + i for i, l in enumerate(block) if _is_marker(l)]
    if (new_anchors != [a + shift for a in anchors]
            or any((o in blocks.opaque) != (n in new_blocks.opaque) or (o in blocks.headings) != (n in new_blocks.headings)
                   or (o in blocks.rules) != (n in new_blocks.rules) for o, n in moved)
            or any(i in new_blocks.code or i not in new_blocks.html_starts for i in marker_at)):
        err("Refuse: with the text appended, the lines below it would no longer read as they did (the text "
            "leaves a code block open, or ends in a line that joins the next one); nothing was changed. "
            "Close the block and try again (#347).")
        return "protected", None
    return None, "\n".join(new_lines) + ("\n" if ends_open or not tail else "")


# What an IDD comment opens with (#365). Both lists are closed: they name what the readers that look at the first
# line look for, and are extended only together with such a reader, not by analogy. Each entry is at least as wide
# as the widest reader of it (case, number of #, what stands between # and the word): a comment a reader would
# recognise and this does not would get its note on top, and be lost to that reader.
#   Diagnosis                       idd-close Step 3.6; lib/ghread.py and the actionability gate read any line
#   Implementation Complete         spec-change.py ic (idd-close Step 1.57, idd-verify)
#   Implementation Plan             spec-change.py plan
#   Meeting Plan, Strategy (meeting deliberation)   idd-close, meeting close
#   Verify                          close-stage.py (the report of a round)
#   Closing Summary                 check-closed-without-summary.sh, close-stage.py confirm-close
#   Decision                        lib/intent.py
#   Spec tasks (change              idd-implement Step 2
#   Follow-up Findings Filed        followup-ledger.py, comments from before its marker
IDD_OPENING_HEADING_RE = re.compile(
    r"\s*#{1,6}[\W_]*(?:diagnosis|implementation complete|implementation plan|meeting plan"
    r"|strategy\s*\(meeting deliberation\)|verify\b|closing[\s\u200b]+summary|decision\b|spec tasks \(change"
    r"|follow-up findings filed)", re.IGNORECASE)
#   idd:comment                     spec-change.py ic (type=implementation-complete), idd-comment's types
#   idd:dashboard                   references/dashboard-comment.md
#   idd:followup-ledger             followup-ledger.py
IDD_OPENING_MARKER_RE = re.compile(r"\s*<!-- idd:(?:comment|dashboard|followup-ledger)\b.*-->")


def _opening_end(lines):
    """How many lines at the top of a comment a prepended note must stay below; 0 when it does not open as an IDD
    comment. Counted are the markers and, after them, one heading: one of the list, or any heading below an IDD
    marker. Blank lines and lines that begin with another HTML comment are stepped over, as the readers do."""
    end = 0
    for i, line in enumerate(lines):
        text = line.lstrip("\ufeff") if i == 0 else line
        if IDD_OPENING_MARKER_RE.match(text):
            end = i + 1
        elif text.strip() and not re.match(r"\s*<!--.*-->", text):
            return i + 1 if IDD_OPENING_HEADING_RE.match(text) or (end and re.match(r" {0,3}#{1,6}(?:\s|$)", text)) else end
    return end


def _prepend_note(old, today, reason):
    """The comment `old` with the note of --prepend-note: below the heading or marker an IDD comment opens with, so
    that the first line stays what it was for everything that recognises the comment by it (#365); on top otherwise.
    Below a heading there is no `---`: it would end the section of that heading for --correct --section."""
    note = f"> ⚠️ **Edit {today}**: {reason}"
    lines = old.split("\n")
    end = _opening_end(lines)
    if not end:
        return f"{note}\n\n---\n\n{old}"
    eol = "\r\n" if lines[0].endswith("\r") else "\n"
    # every line quoted: an unquoted `**Spec**: …` of the reason would read as a line of the comment
    note = eol.join(f"> {l}".rstrip() if i else l for i, l in enumerate(note.replace("\r\n", "\n").split("\n")))
    rest = lines[end:]
    while rest and not rest[0].strip():
        rest.pop(0)
    return "\n".join(lines[:end]).rstrip("\r") + eol + eol + note + (eol + eol + "\n".join(rest) if rest else "")


def _edit_compose(meta, old_text, body_path, backup, work, kind="comment"):
    """(reason or None, new body) for --append / --replace / --prepend-note —
    the text the skill's Step 4 built in bash before (#351 round 9)."""
    with open(body_path, encoding="utf-8", newline="") as fh:
        body_input = fh.read()
    mode, reason = meta["mode"], meta["reason"]
    today = datetime.date.today().isoformat()   # local date, as `date +%Y-%m-%d`
    old = old_text.rstrip("\n")                  # as $(cat file) read it
    if kind == "issue":
        # An issue body takes --append only, and the text goes above Current
        # Status under a heading of its own: the heading ends a Clarity Surface
        # block that stands right above, so the text is in no managed region.
        rc, marker = _audit_marker(["edit", "mode=append", "target=issue-body"])
        if rc != 0:
            return "check-failed", None
        block = [f"## Edit {today}", "", f"**Edit {today}**: {reason}", ""]
        block += body_input.replace("\r\n", "\n").replace("\r", "\n").strip("\n").split("\n") + ["", marker]
        if meta["override"] == "true":
            rc, override = _audit_marker(["override", "mode=append", f"reason={reason}"])
            if rc != 0:
                return "check-failed", None
            block += ["", override]
        return _issue_append(old_text, block)
    if mode == "--append":
        rc, marker = _audit_marker(["edit", "mode=append"])
        text = f"{old}\n\n---\n\n**Edit {today}**: {reason}\n\n{body_input}\n\n{marker}"
    elif mode == "--prepend-note":
        rc, marker = _audit_marker(["edit", "mode=prepend-note"])
        text = f"{_prepend_note(old, today, reason)}\n\n{marker}"
    elif meta["scope"] == "whole-comment":
        rc, marker = _audit_marker(["edit", "mode=replace", "scope=whole-comment", f"backup={_backup_ref(backup)}"])
        text = f"{body_input}\n\n{marker}"
    else:
        repl = os.path.join(work, "replacement.md")
        old_file = os.path.join(work, "old.md")
        with open(repl, "w", encoding="utf-8", newline="") as fh:
            fh.write(body_input + "\n")
        import contextlib
        import io
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            src = section_replace_subcmd([old_file, meta["section"], repl])
        if src != 0:
            return {8: "parser-unavailable", EXIT_AMBIGUOUS: "section-ambiguous"}.get(src, "section-not-found"), None
        rc, marker = _audit_marker(["edit", "mode=replace", f"section={meta['section']}", f"backup={_backup_ref(backup)}"])
        text = f"{buf.getvalue().rstrip(chr(10))}\n\n{marker}"
    if rc != 0:
        return "check-failed", None
    if meta["override"] == "true":
        rc, override = _audit_marker(["override", f"mode={mode[2:]}", f"reason={reason}"])
        if rc != 0:
            return "check-failed", None
        text += f"\n\n{override}"
    return None, text + "\n"


def _edit_prepare(real, meta, target, num, pick=""):
    repo = meta["repo"]
    kind = target.split(":", 1)[0]
    if _unattended_cloud():
        # Step 3 asks about every edit of these modes, and here nobody answers (#958)
        err(f"✗ {target}: {meta['mode']} is written after a person agreed to the preview, and nobody attends this cloud session — nothing was prepared")
        return _edit_refused(real, target, "unattended", pick)
    rc = validate_target_subcmd([num if kind == "comment" else f"issue:{num}", repo, meta["override"], meta["mode"]])
    if rc == 4:
        return _edit_refused(real, target, "R5", pick)
    if rc != 0:
        return _edit_refused(real, target, "author-unknown" if rc == 1 else "check-failed", pick)
    work = os.path.join(real, _work_name(target))
    # the target has no record yet: a copy here is from a PICK attempt whose
    # read failed and was not recorded (round 11)
    shutil.rmtree(work, ignore_errors=True)
    os.mkdir(work, 0o700)
    old = os.path.join(work, "old.md")
    if not _fetch_body(_endpoint(kind, num, repo), old):
        err(f"✗ cannot read {target} — nothing changed")
        return _edit_refused(real, target, "fetch-failed", pick)
    ok, mentions = _existing_mentions(old)
    if not ok:
        return _edit_refused(real, target, "egress", pick)
    with open(old, encoding="utf-8", newline="") as fh:
        old_text = fh.read()
    backup = _edit_backup(num, old_text, kind)
    if backup is None:
        err(f"✗ cannot write the backup of {target} — nothing changed")
        return _edit_refused(real, target, "stage-failed", pick)
    reason, new_text = _edit_compose(meta, old_text, os.path.join(real, "body.md"), backup, work, kind)
    if reason:
        return _edit_refused(real, target, reason, pick)
    new = os.path.join(work, "new.md")
    with open(new, "w", encoding="utf-8", newline="") as fh:
        fh.write(new_text)
    diff = os.path.join(work, "diff.txt")
    _write_diff(old, new, diff)
    # The egress gates run before the preview, so a body gh-egress would refuse
    # is never shown for confirmation (round 9; --correct did this since round 3).
    floor = _floor(meta["scrub"], new, old)
    code, said = _cloud_may_post(new)
    if code == 1:
        err(f"✗ {target}: {said} — nothing was prepared (#778)")
        return _edit_refused(real, target, "egress", pick)
    if _egress(["check", "--body-file", new, "--scrub-attested", floor]
               + _mention_args(mentions) + _shown_args(said)) != 0:
        return _edit_refused(real, target, "egress", pick)
    with open(os.path.join(work, "state.json"), "w", encoding="utf-8") as fh:
        json.dump({"sha": _sha256(new), "old_sha": _sha256(old), "mentions": mentions}, fh)
    _record(real, target, "prepared", backup=backup, pick=pick)
    print(f"PREVIEW={new}")
    print(f"DIFF={diff}")
    print(f"BACKUP={backup}")
    _print_floor(new, old)
    _print_shown(said)
    if cloudsession.is_cloud():
        err(f"⚠ {target}: the backup is in this cloud container and goes away with it; afterwards {HISTORY}.")
    return 0


def _print_floor(*paths):
    """FLOOR=272 when the body falls under #272, at any tier. No SCRUB= line:
    the agent copies SCRUB= into apply, and a printed warn would skip the
    question (verify #351 round 12); it attests warn itself once asked."""
    if _reply_272(*paths):
        print("FLOOR=272")


def apply_subcmd(argv):
    parsed = _run_args(argv, "--scrub-attested", "--state", "--shown")
    if parsed is None:
        err("ERROR: apply requires --run <RUN> --target <TARGET> --scrub-attested <SCRUB> [--state <STATE>] [--shown <SHOWN>]")
        return 2
    real, target, values = parsed
    meta = _run_meta(real)
    attested = values["--scrub-attested"]
    if attested not in _SCRUB_LEVELS or _SCRUB_LEVELS.index(attested) > _SCRUB_LEVELS.index(meta["scrub"]):
        # _SCRUB_LEVELS runs strictest first; a review may raise the tier, never lower it (round 8)
        err(f"ERROR: --scrub-attested must be this run's tier ({meta['scrub']}) or stricter, given after "
            "the privacy self-review of the preview (rules/privacy-scrubbing.md)")
        return 2
    meta = dict(meta, scrub=attested)
    last = dict(_latest(real)).get(target)
    if not last or last["outcome"] != "prepared":
        err(f"ERROR: {target} has no prepared edit in this run")
        return 2
    folder = last.get("work") or os.path.join(real, _work_name(target))
    bodies = [os.path.join(folder, n) for n in (("preview.md", "backup.md") if last.get("work") else ("new.md", "old.md"))]
    present = [b for b in bodies if os.path.isfile(b)]   # one missing must not skip the check (round 15)
    if present and _floor(attested, *present) != attested:
        # Not recorded: retried with --scrub-attested warn once the user has
        # answered the #272 question (verify #351 round 11).
        err(f"ERROR: {target} quotes user-pasted points (#272): ask the user whether that third-party "
            "text may be posted, then pass --scrub-attested warn (or enforce)")
        return 2
    shown = values["--shown"] or ""
    if present:
        ready, shown = _shown_ready(target, present[0], shown, "apply")
        if not ready:
            return 2
    if meta["mode"] == "--correct":
        work = _own_work_dir(last.get("work"), any_parent=True)
        if work is None:
            err(f"ERROR: the working copy of {target} is gone; run /idd-edit again")
            return 2
        state = values["--state"] or ""
        if _sha256(os.path.join(work, "state.json")) != state:
            # A mistyped STATE is retried, not recorded: the preview the user
            # confirmed is still there (round 8).
            err(f"ERROR: --state is not the STATE= prepare printed for {target}; copy it again")
            return 2
        try:
            rc, out = _captured(_correct_apply, work, state, attested, shown)
        except Exception as exc:   # noqa: BLE001 — before the archive (after it, _correct_apply reports)
            err(f"✗ {target}: {type(exc).__name__}: {exc} — nothing archived or written")
            rc, out = 4, "RESULT=refused\nREASON=check-failed\n"
            print(out, end="")
        finally:
            shutil.rmtree(work, ignore_errors=True)
        result = _kv(out)
        outcome = result.get("RESULT") if result.get("RESULT") in ("edited", "write-failed", "unverified") else "refused"
        _record(real, target, outcome, reason=result.get("REASON"), backup_id=result.get("BACKUP_ID"), url=result.get("URL"))
        return rc
    stage = {"writing": False}
    try:
        return _edit_apply(real, meta, target, stage, shown)
    except Exception as exc:   # noqa: BLE001 — report what is known
        if not stage["writing"]:
            err(f"✗ {target}: {type(exc).__name__}: {exc} — nothing written")
            return _edit_refused(real, target, "check-failed")
        err(f"⚠ {target}: {type(exc).__name__}: {exc} — the write may have happened; check it by hand")
        _record(real, target, "unverified", reason="exception")
        print("RESULT=unverified")
        return 7


def _edit_apply(real, meta, target, stage, shown=""):
    kind, num = target.split(":", 1)
    work = os.path.join(real, _work_name(target))
    with open(os.path.join(work, "state.json"), encoding="utf-8") as fh:
        st = json.load(fh)
    new = os.path.join(work, "new.md")
    if _sha256(new) != st["sha"]:
        err(f"✗ the prepared body of {target} changed after the preview — nothing written")
        return _edit_refused(real, target, "differs-from-preview")
    # What prepare checked, checked again right before the write, as --correct
    # does: the author gate, then the target itself — an edit made after the
    # preview would otherwise be overwritten with the old text (round 9).
    rc = validate_target_subcmd([num if kind == "comment" else f"issue:{num}", meta["repo"], meta["override"], meta["mode"]])
    if rc != 0:
        return _edit_refused(real, target, "R5" if rc == 4 else ("author-unknown" if rc == 1 else "check-failed"))
    endpoint = _endpoint(kind, num, meta["repo"])
    current = os.path.join(work, "current.md")
    if not _fetch_body(endpoint, current):
        err(f"✗ cannot re-read {target} — nothing written")
        return _edit_refused(real, target, "fetch-failed")
    if _sha256(current) != st["old_sha"]:
        err(f"✗ {target} changed since the preview — nothing written; run again to see the new version")
        return _edit_refused(real, target, "changed-since-preview")
    code, said = _cloud_may_post(new, shown)
    if code != 0:
        err(f"✗ {target}: {said if code == 1 else 'the person has to see the whole text first'} — nothing written")
        return _edit_refused(real, target, "egress")
    tier = meta["scrub"]
    print(f"SCRUB={tier}")   # the tier the write goes out at
    stage["writing"] = True
    args = ["--repo", meta["repo"], "--body-file", new, "--scrub-attested", tier] + _mention_args(st["mentions"]) + _shown_args(shown)
    if kind == "comment" and meta["mode"] == "--replace":   # rewriting is what it is for (#858); --append and --prepend-note keep the check
        args.append("--allow-heading-loss")
    rc = _egress(["edit-comment", num] + args) if kind == "comment" else _egress(["edit", num] + args)
    if rc >= 10:
        # wrapper refusal band (#227): its own bucket, warn-continue (#273).
        # The run's exit is idd-edit's own space (any refusal = 4); the band
        # (10–15) is consumed per comment — per-comment 分類消費 band（10–15）.
        _record(real, target, "egress-refused", reason=f"rc={rc}")
        print("RESULT=refused")
        print("REASON=egress")
        return 4
    if rc != 0:
        after = os.path.join(work, "after.md")
        readable = _fetch_body(endpoint, after)
        if readable and _sha256(after) == st["old_sha"]:
            err(f"✗ gh failed the write for {target} (rc={rc}); re-read shows it unchanged")
            _record(real, target, "write-failed", reason=f"rc={rc}")
            print("RESULT=write-failed")
            return 4
        why = "no longer reads as before" if readable else "could not be read again"
        err(f"⚠ gh reported a failed write for {target} (rc={rc}), but the target {why} — check it by hand")
        _record(real, target, "unverified")
        print("RESULT=unverified")
        return 7
    readback = os.path.join(work, "readback.md")
    confirmed = _fetch_body(endpoint, readback)
    if confirmed:
        with open(readback, "rb") as fh, open(new, "rb") as fn:
            confirmed = fh.read() == fn.read()
    if not confirmed:
        err(f"⚠ {target} was written but does not read back as sent — check it by hand")
        _record(real, target, "unverified")
        print("RESULT=unverified")
        return 7
    proc = _gh(["api", endpoint, "--jq", ".html_url"])
    url = proc.stdout.decode("utf-8", errors="replace").strip() if proc is not None and proc.returncode == 0 else ""
    _record(real, target, "edited", url=url)
    print("RESULT=edited")
    print(f"URL={url}")
    return 0


def discard_subcmd(argv):
    parsed = _run_args(argv)
    if parsed is None:
        err("ERROR: discard requires --run <RUN> --target <TARGET>, as run-start printed them")
        return 2
    real, target, _ = parsed
    last = dict(_latest(real)).get(target)
    if not last or last["outcome"] != "prepared":
        err(f"ERROR: {target} has no prepared edit in this run")
        return 2
    if last.get("work"):
        work = _own_work_dir(last["work"], any_parent=True)
        if work:
            shutil.rmtree(work, ignore_errors=True)
    else:
        shutil.rmtree(os.path.join(real, _work_name(target)), ignore_errors=True)
    _record(real, target, "declined")
    print("RESULT=declined")
    return 0


def finish_subcmd(argv):
    run, rest = _take_flag(argv, "--run")
    real = _own_run_dir(run)
    if rest or real is None:
        err("ERROR: finish requires --run <RUN>, as run-start printed it")
        return 2
    rows = _latest(real)
    meta = _run_meta(real)
    # A target run-start listed but nobody prepared, or a #N nobody picked, is
    # not a success (round 8: a half-done batch reported 0).
    seen = {t for t, _ in rows}
    settled = {r.get("pick") for _, r in rows if r.get("pick")} | {t[1:] for t in seen if t.startswith("#")}
    rows += [(t, {"target": t, "outcome": "refused", "reason": "not-prepared"})
             for t in meta["targets"] if t not in seen]
    rows += [(f"#{n}", {"target": f"#{n}", "outcome": "refused", "reason": "not-picked"})
             for n in meta["picks"] if n not in settled]
    for target, rec in rows:
        if rec["outcome"] == "prepared":
            # Prepared but neither applied nor discarded: nothing was written,
            # and a --correct working copy holds the wrong text — remove it.
            work = _own_work_dir(rec.get("work"), any_parent=True) if rec.get("work") else None
            if work:
                shutil.rmtree(work, ignore_errors=True)
            # Never confirmed: counted with the declines (9), so a caller such
            # as idd-comment does not act on an abandoned preview (round 11).
            rec.update(outcome="declined", reason="not-applied")
    shutil.rmtree(real, ignore_errors=True)
    count = {o: sum(1 for _, r in rows if r["outcome"] == o) for o in _OUTCOMES}
    refused = count["refused"] + count["egress-refused"]
    print("── idd-edit batch outcome ──")
    print(f"edited: {count['edited']} / refused: {refused}")
    for target, rec in rows:
        o, why = rec["outcome"], rec.get("reason", "")
        if o == "merged":
            print(f"  = {target} → {rec.get('via', '')}（已在這次執行裡）")
        elif o == "edited":
            print(f"  ✓ EDITED {target}" + (f"  {rec['url']}" if rec.get("url") else "")
                  + (f"（#{rec['pick']}）" if rec.get("pick") else ""))
        elif o == "refused":
            hint = ""
            if why == "R5" and meta["mode"] != "--correct":
                hint = "（override: --override-user-content --reason='...'）"   # --correct has none
            print(f"  ✗ REFUSED({why or 'check-failed'}) {target}{hint}")
        elif o == "egress-refused":
            print(f"  ✗ REFUSED(egress) {target} {why} — band 語意見 #227（10 privacy / 11 mention / 13 tier-floor #272 / 15 empty-body #275）")
        elif o == "declined" and why == "not-applied":
            print(f"  – DECLINED {target}（預覽後沒有寫入：沒有完成 apply，也沒有 discard）")
        elif o == "declined":
            print(f"  – DECLINED {target}（使用者在預覽時拒絕，未寫入）")
        elif o == "write-failed":
            print(f"  ✗ FAILED(write) {target}（gh 自身錯誤，重讀確認未寫入）")
        elif o == "unverified":
            print(f"  ⚠ UNVERIFIED {target}（已寫入，但重讀失敗或內容不符 — 請手動確認）")
        if rec.get("backup_id"):
            print(f"    backup id: {rec['backup_id']}"
                  + ("（歸檔只在這個雲端 container；之後要看舊版，到 GitHub 的編輯紀錄）" if cloudsession.is_cloud() else ""))
    if not rows:
        print("  nothing was prepared")
        return 4
    # First match wins. idd-comment's errata path routes on these; none
    # overlaps an argument error (2 / 3 / 5 come from run-start).
    if refused or count["write-failed"]:
        return 4
    if count["unverified"]:
        return 7
    if count["declined"]:
        return 9
    return 0


def _main_worktree():
    """(the main working tree's root, None), so that an archive written from a
    linked worktree survives `git worktree remove`; (None, why) when it cannot
    be told. The archive is the only copy of the replaced text, so a linked
    worktree is never used instead (#875)."""
    try:
        return mainworktree.find(os.getcwd(), mainworktree._git), None
    except mainworktree.NoMain as why:
        return None, str(why)
    except OSError as e:
        return None, f"the current directory cannot be read ({e.strerror})"


def _old_places(main):
    """The linked worktrees that hold an archive directory of their own. Before
    #875 the helper wrote there when the common git directory was not named
    `.git` (a submodule, a bare repository, a separate git directory). Only
    restore reads them; nothing is written to them."""
    proc = _git(["worktree", "list", "--porcelain"])
    if proc is None or proc.returncode != 0:
        return []
    seen, places = {os.path.realpath(main)} if main else set(), []
    for line in proc.stdout.split("\n"):
        path = line[len("worktree "):] if line.startswith("worktree ") else ""
        if path and os.path.realpath(path) not in seen and os.path.lexists(os.path.join(path, ARCHIVE_REL)):
            seen.add(os.path.realpath(path))
            places.append(path)
    return places


def _restore_places():
    """(exit code when restore stops here or 0, the main work tree or None, the
    work trees it looks in with the main one first, a note for "not found"). A
    _place_problem of the main working tree stops the restore; an old place
    with one is left out and named, so that one bad worktree does not shut off
    the entries of the others."""
    main, why = _main_worktree()
    if main is None and _git_toplevel() is None:
        err(f"Refuse: restore needs the git work tree that holds the archive: {why}.")
        return 7, None, [], ""
    problem = _place_problem(main) if main else None
    if problem:
        err(f"Refuse: {problem} (in {main}), so its entries are not this helper's; nothing was read and nothing is offered.")
        return 2, main, [], ""
    places, notes = [main] if main else [], []
    if main is None:
        notes.append(f"; only the linked worktrees were searched, because {why}")
    for place in _old_places(main):
        problem = _place_problem(place)
        if problem:
            notes.append(f"; {place} was left out: {problem}")
        else:
            places.append(place)
    return 0, main, places, "".join(notes)


# ───────────────────────────────────────────────────────────────────────
# Subcommands: archive / restore (correction archive, #351)
# ───────────────────────────────────────────────────────────────────────
# Prior versions of corrected targets live under ARCHIVE_REL in the git work
# tree. Three guarantees (spec `correction-archive`):
#   - never tracked: the dir is written to .git/info/exclude and checked with
#     `git check-ignore` before any write (exit 7 otherwise — a tracked archive
#     would ride into review diffs, where no hook can stop an AI reading it);
#   - unreadable at rest: files are chmod 0000 right after the write, so
#     recursive reads that never spell the path (`grep -r .`) get nothing;
#   - never displayed: archived bytes never reach stdout or stderr.
ARCHIVE_REL = os.path.join(".claude", ".idd", "archive", "edits")
ARCHIVE_IGNORE_PATTERN = ".claude/.idd/archive/"
ARCHIVE_EXCLUDE_MARKER = "IDD correction archive (#351)"
_REPO_RE = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+")
_MAX_COLLISIONS = 1000


def _git(args, cwd=None):
    """git about the repository of the directory, as lib/mainworktree.py asks: the ignore and tracked checks must be
    about the repository the archive is written in, not one a GIT_DIR in the environment names (#875)."""
    env = {k: v for k, v in os.environ.items() if k not in mainworktree.DROPPED}
    try:
        return subprocess.run(["git"] + args, cwd=cwd, capture_output=True, text=True, env=env)
    except FileNotFoundError:
        return None


def _git_toplevel():
    proc = _git(["rev-parse", "--show-toplevel"])
    if proc is None or proc.returncode != 0:
        return None
    return proc.stdout.strip() or None


def _now_utc():
    override = os.environ.get("IDD_EDIT_HELPER_NOW")
    if override:
        if os.environ.get("IDD_EDIT_HELPER_TEST_MODE") != "1":
            err("ERROR: IDD_EDIT_HELPER_NOW is a test-only hook; refuses in production.")
            return None
        try:
            return datetime.datetime.strptime(override, "%Y-%m-%dT%H:%M:%SZ")
        except ValueError:
            err(f"ERROR: IDD_EDIT_HELPER_NOW must be YYYY-MM-DDTHH:MM:SSZ (got: {override})")
            return None
    return datetime.datetime.now(datetime.timezone.utc)


def _take_flag(argv, flag):
    """Split `flag value` / `flag=value` out of argv → (value or None, rest).
    A missing value or a value starting with '--' yields value "" (usage error).
    An explicit empty word (`--state ""`) is the value "" and is consumed —
    before, it stayed in rest and the call was a usage error (verify #351 round 8)."""
    rest, value, i = [], None, 0
    while i < len(argv):
        a = argv[i]
        if a == flag:
            has_next = i + 1 < len(argv) and not argv[i + 1].startswith("--")
            value = argv[i + 1] if has_next else ""
            i += 2 if has_next else 1
            continue
        if a.startswith(flag + "="):
            value = a.partition("=")[2]
            i += 1
            continue
        rest.append(a)
        i += 1
    return value, rest


def _ensure_ignored(toplevel, rel_path):
    """Write the exclude block and confirm rel_path is ignored. Returns an
    error message, or None when the path is ignored."""
    proc = _git(["rev-parse", "--git-path", "info/exclude"], cwd=toplevel)
    if proc is None or proc.returncode != 0:
        return "cannot locate .git/info/exclude"
    exclude = proc.stdout.strip()
    if not os.path.isabs(exclude):
        exclude = os.path.join(toplevel, exclude)
    os.makedirs(os.path.dirname(exclude), exist_ok=True)
    block = os.path.join(os.path.dirname(os.path.abspath(__file__)), "git-ignore-block.sh")
    proc = subprocess.run(
        ["bash", block, "--target", exclude, "--marker", ARCHIVE_EXCLUDE_MARKER,
         "--direction", "exclude", "--", ARCHIVE_IGNORE_PATTERN],
        capture_output=True, text=True,
    )
    if proc.returncode != 0:
        return f"git-ignore-block failed: {proc.stderr.strip()}"
    proc = _git(["check-ignore", "-q", "--", rel_path], cwd=toplevel)
    if proc is None or proc.returncode != 0:
        return (
            f"{rel_path} is not ignored by git after writing .git/info/exclude "
            "(a .gitignore rule re-includes it?)"
        )
    return None


def _archive_path_problem(root):
    """A symlink on any directory between the work tree and the archive would
    let a cloned repository point restore at files it ships, or send an
    archive write elsewhere (verify #351 round 2: only the last component was
    checked). Returns a message, or None when every level is a real directory
    or absent."""
    cur = root
    for part in ARCHIVE_REL.split(os.sep):
        cur = os.path.join(cur, part)
        if os.path.islink(cur):
            return f"{os.path.relpath(cur, root)} is a symlink"
        # A nested repository (a submodule at .claude, say) tracks files that
        # the superproject's `git ls-files` never lists (round 3).
        if os.path.lexists(os.path.join(cur, ".git")):
            return f"{os.path.relpath(cur, root)} is inside a nested git repository"
    return None


def _tracks_archive(root):
    """A message when the repository tracks anything under the archive path in
    any letter case, else None. A case-insensitive filesystem resolves
    .claude/... to a tracked .CLAUDE/... that ls-files does not match by name
    (round 3); archive refuses too, or it would hand out an id restore rejects
    (round 4)."""
    listing = _git(["ls-files", "-z"], cwd=root)
    if listing is None or listing.returncode != 0:
        return "cannot list tracked files to confirm the archive path is untracked"
    prefix = ARCHIVE_IGNORE_PATTERN.casefold()
    if any(p.casefold().startswith(prefix) for p in listing.stdout.split("\0") if p):
        return "the repository tracks files under the archive path"
    return None


def _is_ignored(root, rel_path):
    proc = _git(["check-ignore", "-q", "--", rel_path], cwd=root)
    return proc is not None and proc.returncode == 0


def archive_subcmd(argv):
    from_file, rest = _take_flag(argv, "--from-file")
    repo, rest = _take_flag(rest, "--repo")
    if len(rest) != 2 or not from_file or not repo:
        err("ERROR: archive requires <comment|issue> <id> --from-file <path> --repo <owner/repo>")
        return 2
    kind, target_id = rest
    if kind not in ("comment", "issue"):
        err(f"ERROR: archive target kind must be 'comment' or 'issue' (got: {kind})")
        return 2
    if not re.fullmatch(r"[0-9]+", target_id):
        err(f"ERROR: archive target id must be numeric (got: {target_id})")
        return 2
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        err(f"ERROR: --repo must be <owner>/<repo> (got: {repo})")
        return 2
    # Same sensitive-path gate as --body-file (#155): archive + restore would
    # otherwise carry any readable local file to GitHub (verify #351 round 1).
    ok, code = validate_body_file_path(from_file)
    if not ok:
        return code
    if not os.path.isfile(from_file) or not os.access(from_file, os.R_OK):
        err(f"ERROR: --from-file not readable: {from_file}")
        return 5
    with open(from_file, "rb") as fh:
        data = fh.read()
    rc, backup_id = _archive_write(kind, target_id, data, repo)
    if rc == 0:
        print(backup_id)
    return rc


def _archive_write(kind, target_id, data, repo):
    """Write `data` as the archive entry for a target; (0, backup_id) or
    (code, None) after printing the reason. Called in-process by correct-apply,
    so the working copy never goes through the --from-file gate (round 4)."""
    now = _now_utc()
    if now is None:
        return 2, None

    root, why = _main_worktree()
    if root is None:
        err(f"Refuse: the correction archive is kept in the repository's main working tree, and {why}; run from inside "
            "that one; nothing was written (#351, #875).")
        return 7, None
    problem = _archive_path_problem(root) or _tracks_archive(root)
    if problem:
        err(f"Refuse: {problem}; nothing was written (#351).")
        return 7, None
    prefix = f"comment-{target_id}" if kind == "comment" else f"issue-{target_id}-body"
    base_id = f"{prefix}-{now.strftime('%Y%m%dT%H%M%SZ')}"
    problem = _ensure_ignored(root, os.path.join(ARCHIVE_REL, base_id + ".md"))
    if problem:
        err(f"Refuse: {problem}. The archive must never be tracked; nothing was written (#351).")
        return 7, None

    archive_dir = os.path.join(root, ARCHIVE_REL)
    try:
        os.makedirs(archive_dir, mode=0o700, exist_ok=True)
    except OSError as e:
        err(f"Refuse: cannot create the archive directory: {e.strerror}")
        return 7, None
    for n in range(1, _MAX_COLLISIONS + 1):
        backup_id = base_id if n == 1 else f"{base_id}-{n}"
        rel = os.path.join(ARCHIVE_REL, backup_id + ".md")
        path = os.path.join(root, rel)
        side = path[:-3] + ".repo"
        # Both names must be free: an orphan or symlinked sidecar is never
        # written through (verify #351 round 3).
        if os.path.lexists(path) or os.path.lexists(side):
            continue
        # Every name actually written is checked, not only the base name: a
        # rule can re-include `<id>-2.md` alone (verify #351 round 1).
        if not _is_ignored(root, rel) or not _is_ignored(root, rel[:-3] + ".repo"):
            err(f"Refuse: {rel} is not ignored by git. The archive must never be tracked; nothing was written (#351).")
            return 7, None
        try:
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        except OSError as e:
            err(f"Refuse: cannot create the archive file: {e.strerror}")
            return 7, None
        try:
            sfd = os.open(side, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            os.close(fd)
            os.remove(path)
            continue
        except OSError as e:
            os.close(fd)
            os.remove(path)
            err(f"Refuse: cannot create the archive sidecar: {e.strerror}")
            return 7, None
        try:
            with os.fdopen(fd, "wb") as out:
                out.write(data)
            with os.fdopen(sfd, "w", encoding="utf-8") as side_fh:
                side_fh.write(repo)
            os.chmod(path, 0)
        except OSError as e:
            for leftover in (path, side):
                try:
                    os.chmod(leftover, 0o600)
                    os.remove(leftover)
                except OSError:
                    pass
            err(f"Refuse: writing the archive file failed: {e.strerror}")
            return 7, None
        return 0, backup_id
    err(f"Refuse: more than {_MAX_COLLISIONS} archives share the id {base_id}")
    return 7, None


def _left_out(problems):
    return "".join(f"; left out: {problem}" for problem in problems)


def _archived_versions(target, repo, places, main):
    """([(backup id, whether the target still carries its marker)], why entries
    were left out): every archive entry of the target that `restore <id>` takes
    (_holders), oldest first; (None, []) when the target cannot be read. The
    archive is the source, not the markers: a --replace or a restore removes a correction's marker
    from GitHub while its archived text stays restorable (verify #351 round
    11). Nothing from GitHub reaches a shell; the markers only annotate."""
    kind, num = target.split(":", 1)
    work = tempfile.mkdtemp(prefix=CORRECT_WORK_PREFIX)
    try:
        body = os.path.join(work, "current.md")
        if not _fetch_body(_endpoint(kind, num, repo), body):
            return None, []
        with open(body, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    finally:
        shutil.rmtree(work, ignore_errors=True)
    marked = {found for m in CORRECT_MARKER_RE.finditer(text)
              for found in re.findall(r'backup-id="([^"]*)"', m.group(0))}
    want = f"comment-{num}" if kind == "comment" else f"issue-{num}-body"
    ids = set()   # one id in two places is one version (#875)
    for place in places:
        try:
            names = os.listdir(os.path.join(place, ARCHIVE_REL))
        except OSError:
            continue
        for name in names:
            idm = BACKUP_ID_RE.fullmatch(name[:-3]) if name.endswith(".md") else None
            if idm and idm.group(1) == want:
                ids.add(name[:-3])
    versions, problems = {}, []
    for bid in sorted(ids):
        good, bad = _holders(places, main, bid, repo)
        problems += bad
        if good:
            versions[bid] = bid in marked
    # oldest first: the time, then the -N a same-second write got (round 12)
    def order(version):
        suffix = BACKUP_ID_RE.fullmatch(version[0]).group(2) or ""
        return (version[0][: len(version[0]) - len(suffix)], int(suffix[1:]) if suffix else 1)
    return sorted(versions.items(), key=order), problems


def _place_problem(root):
    """Why no entry of this work tree is this helper's, or None."""
    return _archive_path_problem(root) or _tracks_archive(root)


def _entry_problem(root, backup_id, repo):
    """Why restore does not take this entry of a place that passed
    _place_problem, or None. Only entries this helper wrote are restored: a
    regular file, not a symlink, untracked, with a sidecar naming this repo. A
    cloned repository can ship a tracked symlink here (verify #351 round 1)."""
    rel = os.path.join(ARCHIVE_REL, backup_id + ".md")
    path = os.path.join(root, rel)
    if os.path.islink(path) or not os.path.isfile(path):
        return f"{backup_id} in {root} is not a regular archive file"
    side = path[:-3] + ".repo"
    try:
        if os.path.islink(side):
            raise OSError("symlinked sidecar")
        with open(side, "r", encoding="utf-8") as fh:
            recorded = fh.read().strip()
    except OSError:
        recorded = ""
    if recorded != repo:
        return f"{backup_id} in {root} belongs to '{recorded or 'unknown'}', not '{repo}'"
    return None


def _holders(places, main, backup_id, repo):
    """(the places whose entry of this id restore takes, why the others are
    not taken). The one judgement behind `restore <id>` and the lookup. An old
    place whose entry does not pass is left out; when the entry of the main
    working tree is the one that does not pass, no other place answers for it."""
    good, problems = [], []
    for place in places:
        if not os.path.lexists(os.path.join(place, ARCHIVE_REL, backup_id + ".md")):
            continue
        problem = _entry_problem(place, backup_id, repo)
        if problem is None:
            good.append(place)
        elif place == main:
            return [], [problem]
        else:
            problems.append(problem)
    return good, problems


def _entry_bytes(path):
    """The archived bytes; the file is mode 0000 before and after. OSError when it cannot be read."""
    try:
        os.chmod(path, 0o400)
        with open(path, "rb") as fh:
            return fh.read()
    finally:
        try:
            os.chmod(path, 0)
        except OSError:
            pass


def _restore_may_post(data, shown):
    """_cloud_may_post for the archived bytes. No line of them is printed: the
    archive is not read by an AI session (#351)."""
    if not cloudsession.is_cloud():
        return 0, ""
    work = tempfile.mkdtemp(prefix=CORRECT_WORK_PREFIX)   # mode 0700
    try:
        path = os.path.join(work, "restore.md")
        with open(path, "wb") as fh:
            fh.write(data)
        return _cloud_may_post(path, shown)
    finally:
        shutil.rmtree(work, ignore_errors=True)


def restore_subcmd(argv):
    repo, rest = _take_flag(argv, "--repo")
    shown, rest = _take_flag(rest, "--shown")
    target, rest = _take_flag(rest, "--target")
    # an archive made in another container is gone with it (#958)
    gone = f"; this is a cloud session, and an archive made in another container is gone with it: {HISTORY}" if cloudsession.is_cloud() else ""
    if target is not None:
        if rest or not _TARGET_RE.fullmatch(target) or not repo or not _REPO_RE.fullmatch(repo) or ".." in repo:
            err("ERROR: restore requires --target comment:<id>|issue:<n> --repo <owner/repo>")
            return 2
        # what restore <id> refuses, the lookup does not offer (round 12)
        code, main, places, note = _restore_places()
        if code:
            return code
        versions, problems = _archived_versions(target, repo, places, main)
        if versions is None:
            err(f"✗ cannot read {target}; nothing was restored")
            return 1
        if not versions:
            err(f"ERROR: this clone holds no archived version of {target} for {repo}{note}{_left_out(problems)}{gone}")
            return 2
        # A lookup, never a write: the user confirms the version (verify #351
        # round 10). Each id puts back the text from before that correction.
        err(f"{target}: {len(versions)} archived version(s), oldest first. Each puts back the text "
            "from before that correction (the id carries its UTC time). Show them to the user and run "
            "`restore '<BACKUP_ID>' --repo …` with the one they confirm:")
        for bid, marked in versions:
            print(f"BACKUP_ID={bid}")
            err(f"  {bid}  marker: {'on the target' if marked else 'gone'}")
        return 0
    if len(rest) != 1 or not repo:
        err("ERROR: restore requires <backup-id> --repo <owner/repo> (or --target <target> --repo <owner/repo>)")
        return 2
    backup_id = rest[0]
    m = BACKUP_ID_RE.fullmatch(backup_id)
    if not m:
        err(f"ERROR: not a correction backup id: {backup_id}")
        return 2
    if not _REPO_RE.fullmatch(repo) or ".." in repo:
        err(f"ERROR: --repo must be <owner>/<repo> (got: {repo})")
        return 2
    code, main, places, note = _restore_places()
    if code:
        return code
    rel = os.path.join(ARCHIVE_REL, backup_id + ".md")
    holders, problems = _holders(places, main, backup_id, repo)
    if not holders and problems:
        err(f"Refuse: {'; '.join(problems)}; nothing was sent{note}.")
        return 2
    if not holders:
        err(f"ERROR: no archive entry named {backup_id}{note}{gone}")
        return 2 if " was left out: " in note else 5
    if _unattended_cloud():
        # the whole target is replaced, what others wrote there since the correction included: only on a person's word (#958)
        err("Refuse: a restore replaces the whole text of today and is made after a person agreed to it, and nobody attends "
            "this cloud session; nothing was sent.")
        return 4
    if problems:
        err(f"note: restoring from {holders[0]}{_left_out(problems)}")

    target = m.group(1)
    num = re.search(r"[0-9]+", target).group(0)
    if target.startswith("comment-"):
        endpoint = f"repos/{repo}/issues/comments/{num}"
    else:
        endpoint = f"repos/{repo}/issues/{num}"

    try:
        texts = [_entry_bytes(os.path.join(place, rel)) for place in holders]
    except OSError as e:
        err(f"ERROR: cannot read the archive entry: {e.strerror}")
        return 5
    data = texts[0]
    if any(text != data for text in texts):
        err(f"Refuse: {backup_id} is kept in more than one folder with different texts ({', '.join(holders)}); a person "
            "decides which one is right and moves the other away. Nothing was sent (#875).")
        return 2

    code, said = _restore_may_post(data, shown)
    if code == 3:
        err(f"Refuse: this cloud session shows every text to the person before it is posted, or the archived text holds a "
            f"local path or an email address (#778). The text is not shown here. Ask the person to read it on GitHub: "
            f"{HISTORY}. After they agree to put exactly that version back, run this again with --shown and the digest "
            "below. Nothing was sent.")
        print(f"SHOWN={said}")
        return 4
    if code != 0:
        err(f"Refuse: {said} (#778); nothing was sent.")
        return 4

    try:
        proc = subprocess.run(
            ["gh", "api", "-X", "PATCH", endpoint, "-F", "body=@-", "--jq", ".html_url"],
            input=data, capture_output=True,
        )
    except FileNotFoundError:
        err("ERROR: gh not found")
        return 1
    if proc.returncode != 0:
        err(f"ERROR: gh api PATCH {endpoint} failed (rc={proc.returncode})")
        return proc.returncode
    url = proc.stdout.decode("utf-8", errors="replace").strip()
    print(f"restored {url} ({len(data)} bytes)")
    return 0


# ───────────────────────────────────────────────────────────────────────
# Dispatch
# ───────────────────────────────────────────────────────────────────────
HELP_TEXT = """idd-edit-helper.py — Runtime support for /idd-edit skill.

Subcommands:
  parse-args <args...>
      Parse /idd-edit flags, emit shell-eval'able assignments to stdout.

  validate-target <comment-id> <repo> <override-flag> [<mode>]
      Enforce R5: refuse an author who is not OWNER, a bot, or the gh user unless
      override flag is "true"; mode --correct passes only the gh user's own content.

  section-replace <input-file> <heading-line> <replacement-file>
      Replace named markdown section (level-aware, CRLF-safe).

  emit-audit-marker <kind> <key=value>...
      Emit HTML-comment audit marker with safe escaping. Kinds: edit / override.
      A backup-id value must be a correction backup id.

  check-correction <old-file> <section-heading|-> <new-file>
      Refuse (exit 6) a --correct replacement that touches a protected region.

  compose-correction <old-file> <section-heading|-> <body-file> <marker>
      Print the full corrected body (earlier correction markers kept, the new one last).

  archive <comment|issue> <id> --from-file <path> --repo <owner/repo>
      Archive the prior text (never tracked, mode 0000, <id>.repo sidecar); print the backup id.

  restore <backup-id> --repo <owner/repo> [--shown DIGEST]
      PATCH the target back to its archived text; print URL and byte count. In a cloud
      session exit 4, nothing sent, when nobody attends it, or the session's hold or the
      privacy line holds the text back; SHOWN= is the digest to pass once the person read
      that version on GitHub, and without it this restore cannot be released.
  restore --target comment:<id>|issue:<n> --repo <owner/repo>
      Look up only: print BACKUP_ID= for each version this clone archived for the
      target and repository, oldest first (stderr says whether its marker is still
      on the target; the user then confirms one); exit 1 when the target cannot be
      read, 2 when there is none, 7 outside the git work tree.

  scrub-tier <owner/repo>
      Print enforce, warn or light (rules/privacy-scrubbing.md); enforce when it cannot be told.

Exit codes:
  0=success, 1=generic, 2=usage, 3=R4-refuse, 4=R5-refuse (correct-*: not done),
  5=unreadable-file, 6=protected-region, 7=archive-refused (correct-apply:
  written but unverified), 8=markdown-parser-unavailable, 9=ambiguous-section

  existing-mentions <file>
      Print, comma-separated, the logins the file already mentions (gh-egress's scan).

  correct-prepare --target comment:<id>|issue:<n> --repo R (--section H | --scope whole-comment)
                  --body-file F --scrub-attested L
      The whole --correct flow up to the preview; prints WORK=, PREVIEW=, DIFF= and
      STATE= (the caller keeps WORK and STATE for the next call). Refusals print
      RESULT=refused and REASON= (archive, fetch-failed, R5, author-unknown, protected,
      setext, unclosed-block, empty, section-not-found, section-ambiguous,
      parser-unavailable, egress, check-failed).
  correct-apply --work <dir> --state <digest> [--shown SHOWN]
      Re-check, re-read, archive, write and read back byte for byte; prints RESULT=
      (edited | refused | write-failed | unverified), REASON=, BACKUP_ID=, URL=.
      Cloud session only: correct-prepare prints SHOWN= when the person has to see the
      whole preview; without it exit 2, and the same call can be made again with it.
  correct-discard --work <dir>   Throw the prepared correction away (the user declined).

One /idd-edit run, all modes (the skill calls only these; #351 round 9):
  run-start [--default-repo owner/repo] -- <the /idd-edit arguments>
      Parse (R4 and the other parse-args gates), resolve the targets and the privacy
      tier; prints RUN=, REPO=, SCRUB=, then TARGET= (and PICK=#N to choose from).
      In a cloud session scripts/cloud-post-prep.sh runs first; exit 1 when it stops.
  prepare --run RUN --target T [--pick N]
      Author gate, fetch, backup, compose, egress check; prints PREVIEW=, DIFF= and
      BACKUP= (or WORK=, PREVIEW=, DIFF=, STATE= for --correct), or RESULT=refused.
      Takes a target run-start listed, or with --pick N a comment of issue N chosen
      for PICK=#N (REASON=not-in-pick otherwise; RESULT=merged when it is a listed
      target; an unreadable comment is fetch-failed and the PICK stays open).
      Cloud session only (#958): SHOWN= when the person has to see the whole preview,
      ARCHIVE=container-only for --correct, REASON=unattended when a question would have
      nobody to answer it.
  apply --run RUN --target T --scrub-attested SCRUB [--state STATE] [--shown SHOWN]
      Write after the preview; prints RESULT= (edited | refused | write-failed |
      unverified). SCRUB is the run's tier or stricter, attested after the privacy
      review. A reply quoting user-pasted points (#272): prepare prints FLOOR=272 at
      any tier, the user answers the #272 question, and apply refuses light for it
      (exit 2) — attest warn instead. --shown is the SHOWN= prepare printed, passed after
      the person saw the whole preview; without it apply exits 2 and can be run again.
  discard --run RUN --target T   The user declined.
  finish --run RUN
      Print the outcome report, remove the run; exit 4 refused or failed, 7 unverified,
      9 declined (a prepared target never applied or discarded included), 0 otherwise.
"""


def main(argv):
    subcmd = argv[0] if argv else ""
    rest = argv[1:]

    if subcmd == "parse-args":
        return parse_args_subcmd(rest)
    if subcmd == "validate-target":
        return validate_target_subcmd(rest)
    if subcmd == "section-replace":
        return section_replace_subcmd(rest)
    if subcmd == "emit-audit-marker":
        return emit_audit_marker_subcmd(rest)
    if subcmd == "check-correction":
        return check_correction_subcmd(rest)
    if subcmd == "compose-correction":
        return compose_correction_subcmd(rest)
    if subcmd == "existing-mentions":
        return existing_mentions_subcmd(rest)
    if subcmd == "correct-prepare":
        return correct_prepare_subcmd(rest)
    if subcmd == "correct-apply":
        return correct_apply_subcmd(rest)
    if subcmd == "correct-discard":
        return correct_discard_subcmd(rest)
    if subcmd == "run-start":
        return run_start_subcmd(rest)
    if subcmd == "prepare":
        return prepare_subcmd(rest)
    if subcmd == "apply":
        return apply_subcmd(rest)
    if subcmd == "discard":
        return discard_subcmd(rest)
    if subcmd == "finish":
        return finish_subcmd(rest)
    if subcmd == "scrub-tier":
        return scrub_tier_subcmd(rest)
    if subcmd == "archive":
        return archive_subcmd(rest)
    if subcmd == "restore":
        return restore_subcmd(rest)
    if subcmd in ("-h", "--help", "help", ""):
        err(HELP_TEXT)
        return 2 if subcmd == "" else 0

    err(f"ERROR: unknown subcommand: {subcmd}")
    err("Run with --help for usage.")
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
