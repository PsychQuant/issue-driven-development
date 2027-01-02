#!/usr/bin/env python3
"""spec-change.py (#480) — the mechanical checks behind "every issue leaves a spec change".

Contract: capability spec-on-every-issue (openspec), design.md Implementation Contract.
Each subcommand prints one JSON line on stdout (except `declared` on an unreadable
file) and exits with a fixed code. A usage error prints to stderr and exits 64.

  declared  --file <comment>
      Read the `**Spec**:` line of an Implementation Complete comment.
      {"form": change|no-behaviour-change|third-party-clone|declined|legacy|invalid,
       "changes": [...], "reason": "..."}   exit 0, 1 (invalid), 2 (file unreadable, no JSON)

  archived  --file <comment> --cwd <dir> --ref <rev>
      Is every declared change archived at <rev>?
      {"status": pass|refuse|error, "not_archived": [...], "reason": "..."}   exit 0, 1, 2

  links     --base <rev> [--head <rev>] [--cwd <dir>] [--file <comment>]
      Does every requirement added or changed in base..head carry an executable check?
      A requirement is not changed when it differs only in trace comments, blank lines, separator lines or spaces at
      the end of a line, which is how archive-settle compares a delta with a main spec (#912).
      A test is tied to an Example by `spec-example: <capability> / <Example>` or by Spectra's own
      `spectra-scenario: <capability> / <Scenario> / <Example>`; a requirement without an Example also by
      `spectra-scenario: <capability> / <Scenario>` for one of its Scenarios (#754).
      An Example that is in a capability's spec at --base and not at --head, while a file that counts still
      carries its marker, is listed too (#760).
      --file <comment>: the issue's Implementation Complete. When it declares no change (no behaviour change,
      third-party clone, declined, or a comment from before the rule) and neither revision holds a spec, there is
      nothing to link: ok, with the form as the reason (#660). Otherwise a head without any spec is an error.
      Tracked files of submodules count, read at the commit the head revision records.
      Searching submodules requires git 2.45 or later.
      A submodule can be searched only when checked out (its directory holds its own .git
      entry and is the top of its own working tree) and its object store holds that commit.
      Its directory must be the top directory or lie under it (the top is met on the way up from
      it), and neither it, unless it is the top, nor a directory between it and the top may be one
      of the two directories git names at the top (rev-parse --absolute-git-dir and
      --git-common-dir): git is not run in such a directory. No other directory is excluded under
      that condition.
      Directories are compared by device and inode, not by name: a path that spells one of them
      in another way (another letter case on a volume that folds case) names the same directory.
      A submodule whose directory is the spec directory or lies under it is not searched and is
      not one that could not be searched, whatever its path is named (a link, or another
      spelling of the name, that leads there): none of its files could count.
      A file that counts settles the Example only when the search of its submodule ran to its end;
      an object of the recorded commit that is absent or cannot be opened makes the submodule one
      that could not be searched unless such a file was found.
      If an Example's marker is not found and a submodule could not be searched, answer error.
      A marker found in the main repository settles the Example without running git in any submodule.
      {"status": ok|missing|error, "missing": [{capability, requirement, example, why}],
       "reason": "..."}   exit 0, 1, 2

  preflight --cwd <dir> --can-write yes|no [--platform <system>-<processor>] [--appdir <dir>]
      May a wrapper start writing a spec change here? Spectra's command is `spectra` or `spxa` (#742).
      {"status": ready|third-party|declined|linked-worktree|install-spectra|init-openspec|error,
       "message": "..."}   exit 0 (ready, third-party, declined), 1 (no spec can be written here yet), 2 (error)
      declined (#626): the IDD configuration above the repository says `"spec": "none"`, its owner's decision to
      keep no specs. null counts as absent; any other value, or the field written twice, is an error. A file that
      cannot be read as a JSON object says nothing, so specs are kept.
      install-spectra also carries "install": "npm" when the npm package can be installed here, else "".
      --platform and --appdir replace the detected platform and /Applications; for tests only.

      install-spectra with "install": "" is also the answer when the command found cannot print the text of the
      skills the wrapper calls (`instructions --skill propose`, `apply`, `verify`): Spectra has to be updated (#648).

  init      --cwd <dir> --issue <N>                                             (#503)
      Make the spec directory of a repository that has none, and commit it on the current branch: `spectra init
      --tools claude` at the top level (without --tools when .claude/skills/spectra-* are there already, which
      Spectra would overwrite). .claude/settings.json is put back as it was, or removed when there was none. One
      commit holds the files made, and nothing else that was staged; a file that had uncommitted changes before
      and that Spectra also changed (CLAUDE.md, .gitignore) stays out of it and is named in `left`. With a spec
      directory present Spectra is not run: nothing happens when HEAD holds it, and when no commit does (an earlier
      init whose commit failed) the files Spectra made are committed now; the preflight answers init-openspec then.
      {"status": ok, "committed": [...], "left": [...]} or {"status": "error", "reason": "..."}
      exit 0 (ok), 2 (error: no command, a linked worktree, Spectra failed, git ignores the directory)

  ic        --comments <file> [--authors writers|writers-or-operator]
      Which comment is the issue's Implementation Complete? <file> holds the comments as the REST
      API returns them (`gh api --paginate` may print several arrays one after another). Prints the
      body of the newest one by an OWNER, MEMBER or COLLABORATOR, or nothing; not JSON.
      --authors writers-or-operator (#840): a comment by the account running this (`gh api user`, asked at
      most once and only when a candidate is by an author who cannot write) counts too; a lookup that fails
      leaves such comments out. The rule is lib/commentauthor.py. Without it, or with `writers`, as above:
      the close gate (idd-close Step 1.57) reads writers only.
      exit 0 (printed or nothing), 2 (unreadable, empty, or not such JSON; prints nothing)

  plan      --comments <file> [--spec-change <name>] [--authors writers|writers-or-operator]
      What does the newest Implementation Plan by a writer (with --authors writers-or-operator: or by the
      account running this, as for ic) say on its **Spec plan**: line?
      {"form": proposed|change|no-behaviour-change|third-party-clone|declined|none|invalid|mismatch, "change": "...",
       "approved_plan": true|false, "heading": "...", "reason": "..."}   exit 0, 1 (invalid, mismatch), 2 (unreadable; no JSON)
      heading (#510): the first line of the comment that was read, "" when there is none; comment_id: its id (null
      when there is none), which a caller that edits the plan uses.
      approved_plan (#500): that plan is the one idd-plan posted and the maintainer approved: its heading
      line is exactly `## Implementation Plan (Plan tier)` and its form is change, no-behaviour-change,
      third-party-clone or declined. idd-implement posts no plan of its own then.
      --spec-change <name>: the change name a caller handed over. When the plan line does not say
      `change <name>`, the form is `mismatch` (exit 1) and `change` is what the plan line names.

  open-change --cwd <dir> --issue <N>                                           (#500)
      Does issue N have an open change? Runs Spectra's `list --json` and `list --parked --json` in <dir> and
      names the change called idd-<N>-…; two or more such changes are an error that names them (#496). N is a decimal number
      without a leading zero. A list that cannot be read, is not JSON, or is not an object whose `changes`
      (`parked`) is an array of objects with a string `name` is an error: never "no change".
      {"status": none|open|error, "change": "...", "parked": true|false, "reason": "..."}
      exit 0 (none, open), 2 (error; no list command runs for a bad N)

  tasks     --cwd <dir> --change <name>                                         (#658)
      The tasks of a change, for the plan comment. spectra-propose ends by parking the change, and a parked
      change is not in the working tree: when the parked list names it, `spectra unpark <name>` runs first, at
      the top of the repository. Then <spec dir>/changes/<name>/tasks.md is read: every `- [ ]`, `- [x]` or
      `- [~]` item, in file order, without its checkbox.
      {"status": ok, "unparked": true|false, "tasks": ["1.1 …", …]}   exit 0
      {"status": stop, "reason": "..."}   exit 1: the parked list or the file could not be read, the unpark
      failed, or the file holds no task. A caller does not rewrite or post a task list then.

  delta-check --cwd <dir> --change <name>                                       (#557, #617)
      What would `spectra archive` drop from this open change, or not apply, without an error? Reads the deltas in
      <spec dir>/changes/<name>/specs/ and runs `spectra validate <name>`. Reported: a `##` section other than
      Purpose, Requirements and the four operations (the archive drops its text); a Purpose other than the one the
      main spec already has (the archive keeps the old one); a rename that is not written
      `- FROM: ### Requirement: <old>` with an indented `TO: ### Requirement: <new>` on the next line, without
      backticks; what validate says is not applied; a failed validate; and what `links` refuses whatever tests there
      are: a `No executable check:` line under an Example, an Example title used twice or empty (#657). It changes nothing.
      {"status": ok|fix|error, "fix": [{"file": "...", "what": "..."}], "reason": "..."}   exit 0, 1, 2

  archive-settle --cwd <dir> --change <name> --issue <N>                        (#557, #617, #664, #678, #913, #915)
      After `spectra archive <name>`, before its commit: do the main specs hold what the change said? mismatch,
      with nothing written, when the text of a `##` section of a delta, or of the main spec at HEAD, is not in the
      main spec, when an added or modified requirement is not there with the text of the delta, when a rename or a
      removal did not happen, when a code fence in the main spec never closes, or when a requirement holds lines of a
      trace block that cannot be read as one, because the name of a file broke it. Otherwise: a main spec that this
      change left without any requirement is removed (with its directory when that is empty; a `.gitkeep` keeps an empty
      specs/), and the trace blocks of this change keep only files changed by the commits that name the issue and are not
      on the remote's default branch (tracked files when no commit names it; the issue's own files, those git still
      tracks, when none of the listed ones is left).
      A requirement that the change modified or renamed gets back the trace blocks of earlier changes that it had at HEAD
      and lost in the archive, in front of the block of this change. An added one gets none, also under a name that was
      used before. An added or modified requirement without a block of this change gets one that lists the issue's own
      files. `trace_written` names the requirements that got a block, as `<capability> / <requirement>`, `trace_missing`
      the added and modified ones whose block is not there or lists nothing, because there is no file to list. When a code
      fence at HEAD never closes, it names as `<capability> / source: <change>` the earlier blocks that are gone as well.
      `.gitignore` is put back when the only change since HEAD is that Spectra took its own line out of it, and so is
      the newline at the end of a main spec (#789). `commit` lists the paths that belong to this archive, for `git add`;
      `outside` every other path git reports: work of somebody else, or something else the archive touched.
      {"status": ok, "removed": [...], "untraced": [...], "trace_written": [...], "trace_missing": [...],
       "restored": [...], "commit": [...], "outside": [...]}   exit 0
      {"status": mismatch, "mismatch": ["..."]}   exit 1
      {"status": error, "reason": "..."}   exit 2

  archive-ref --cwd <dir>                                                       (#547)
      Which branch do the spec checks read for this repository? The first IDD configuration walking up
      from the repository's main working tree may map its path (relative to the directory holding .claude/)
      in `spec_archive` to {"ref": "local", "branch": "<name>"}; accepted only without any remote (a url, pushurl
      or vcs, or a legacy remotes/branches file). A configuration that cannot be read as a JSON object, and
      `"spec_archive": null`, count as having no entry (remote, with a reason). A key written twice (spec_archive
      itself, a key of it, a key of the matching entry) is an error. Every remote answer carries has_remote;
      false means the repository has no remote at all, and callers stop instead of fetching.
      {"status": remote|local|error, "branch": "...", "ref": "<commit>", "config": "...", "key": "...",
       "has_remote": true|false, "reason": "..."}   exit 0 (remote, local), 2 (error)

  link-base --cwd <dir> --issue <N>                                             (#547)
      Where does the link check start in local mode? The baseline tag (auto_tag.baseline_format, default
      idd-<N>-baseline) when it is an ancestor of HEAD other than HEAD itself, else the parent of the oldest
      commit of HEAD's history naming the issue: #<N> (pr-issue-matching.md guards) or the configuration's
      github_repo as <owner>/<repo>#<N> (letter case ignored); for a root commit, git's empty tree, which `links`
      takes as --base (#563); neither → error. git log is read
      in UTF-8 with signatures off, and every id must be hexadecimal. The configuration is resolved as archive-ref
      does first: remote (with has_remote) and error never read --issue.
      {"status": remote|ok|error, "base": "<commit or empty tree>", "from": baseline-tag|first-commit, "reason": "..."}
      exit 0 (remote, ok), 2 (error)

  scrub-authors --cwd <dir>                                                     (#611)
      Remove the author's address from change metadata before it is committed. In every .openspec.yaml under
      openspec/changes/ that is untracked or differs from HEAD (staged or not; ignored files are not read), a
      `created_by:` or `archived_by:` line whose value ends in an angle-bracketed part holding an @ keeps the
      field and the name only. Other lines, and files without such a line, stay byte-identical; a file that is
      not a regular file (a symbolic link) is not read. The spec directory is read from the working tree.
      Every file is read and checked before any is rewritten, so an error found while reading leaves them all
      unchanged; an error while writing or staging names the files already rewritten. A file whose staged copy
      differs from HEAD is staged again after it is rewritten. Only the working copy is read: a staged copy
      whose working copy is deleted or already has no address is not checked, and a working copy that matches
      HEAD is left alone. Ignored files and symbolic links are not read, and neither is a file git status
      does not report (assume-unchanged, or equal to HEAD after line-ending conversion), since `git add`
      does not take it either. A missing or symlinked changes/ has nothing to scan. A file with a merge
      conflict, a directory under changes/ that cannot be read, or an unreadable HEAD copy is an error. A
      rewrite goes through a new file, so a hard link to the old one keeps its bytes. After staging again,
      the staged copy is read back and must hold no address.
      {"status": "ok", "cleaned": [<paths relative to the repository top, sorted>]} or
      {"status": "error", "reason": "..."}
      exit 0 (ok), 2 (error)

Paths named openspec/ above are relative to the spec directory Spectra uses: the `spec_dir:` line of
.spectra.yaml, or `openspec` when there is none (read at the revision checked; preflight reads the working tree).

Anything that cannot be read or decided is `error` (exit 2), never `ok` or `pass`.
"""
import json
import os
import platform
import re
import stat
import tempfile
import shlex
import shutil
import subprocess
import sys

MARKER = "<!-- idd:comment type=implementation-complete -->"
NAME_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
DECLINED = "declined by the repository owner"   # #626: what the two declaration lines say
NO_CHANGE_FORMS = ("no-behaviour-change", "third-party-clone", "declined", "legacy")   # nothing to link or archive
SPEC_LINE_RE = re.compile(r"^ {0,3}\*\*Spec\*\*:(.*)$")
ARCHIVE_DIR_RE = r"^\d{4}-\d{2}-\d{2}-%s$"
REQ_RE = re.compile(r"^ {0,3}### Requirement:\s*(.*?)\s*$")
EXAMPLE_RE = re.compile(r"^##### Example:(.*)$")
SCENARIO_RE = re.compile(r"^#### Scenario:(.*)$")
NO_CHECK_RE = re.compile(r"^\s*No executable check:(.*)$")
REQ_LIKE_RE = re.compile(r"^ {0,3}###\s*Requirement\b")   # a heading meant as a requirement
MARKER_REST = r"\s*(?:-->|\*/)?\s*"                        # what may follow an Example title on its line
IC_RE = re.compile(r"\s*(?:<!-- idd:comment type=implementation-complete -->|## Implementation Complete(?![A-Za-z0-9_-]))")   # not "## Implementation Completeness review" (#496)
FENCE_OPEN_RE = re.compile(r"^\s*(`{3,}|~{3,})(.*)$")   # any indentation: a fence inside a list item is a fence
LINE_SPLIT_RE = re.compile(r"\r\n|\r|\n")   # CommonMark line endings only (str.splitlines also breaks at U+2028 and others)
AUTHORS = ("writers", "writers-or-operator")   # --authors of plan and ic: whose comment counts (lib/commentauthor.py)
PLAN_RE = re.compile(r"\s*## Implementation Plan(?=[ \t(\r\n]|$)")   # not "## Implementation Planning notes"
SPEC_PLAN_RE = re.compile(r"^ {0,3}\*\*Spec plan\*\*:(.*)$")
PROPOSED_RE = re.compile(r"^proposed \(change ([a-z0-9]+(?:-[a-z0-9]+)*)\)$")
NPM_INSTALL = "npm install -g @kaochenlong/spxa@latest"   # the contract's install block runs this literally (#742)
SPXA_LICENCE = "https://github.com/kaochenlong/spectra-app/blob/main/npm/spxa/native/LICENSE"
NOT_OPTIONAL = "; the spec change is not optional in a repository you can write to"
DESKTOP_HINT = ("; on macOS the desktop app is the other way: `brew install --cask spectra-app` "
                "(https://github.com/kaochenlong/spectra-app), then link its command onto PATH")
NODE_MIN = (22, 14)
GIT_TIMEOUT = 600   # seconds for one git command (#558): a tree with millions of paths must not hold an unattended run


class Usage(Exception):
    pass


class Fail(Exception):
    """Something could not be read or decided: the subcommand answers error (exit 2)."""


def emit(obj, code):
    print(json.dumps(obj, ensure_ascii=False))
    return code


def parse(argv, allowed, required):
    out, i = {}, 0
    while i < len(argv):
        flag = argv[i]
        if flag not in allowed or flag in out or i + 1 >= len(argv) or argv[i + 1] == "":
            raise Usage(f"unexpected or incomplete argument: {flag}")
        out[flag] = argv[i + 1]
        i += 2
    missing = [f for f in required if f not in out]
    if missing:
        raise Usage("missing " + ", ".join(missing))
    for flag in ("--ref", "--base", "--head"):
        if out.get(flag, "").startswith("-"):
            raise Usage(f"{flag} must name a revision, not an option: {out[flag][:40]!r}")
    return out


def git(cwd, *args, check=True):
    env = dict(os.environ, GIT_LITERAL_PATHSPECS="1")   # a spec_dir is a path, never pathspec magic
    try:
        # core.quotePath=false: paths come back as stored, not quoted (a capability named 中文能力 was skipped)
        p = subprocess.run(["git", "-c", "core.quotePath=false", "-C", cwd, *args], capture_output=True, env=env,
                           timeout=GIT_TIMEOUT)
    except FileNotFoundError:
        raise Fail("git is not on PATH")
    except subprocess.TimeoutExpired:
        raise Fail(f"git {' '.join(args[:2])} did not end within {GIT_TIMEOUT} seconds")
    if check and p.returncode != 0:
        raise Fail(f"git {' '.join(args[:2])} failed: {p.stderr.decode('utf-8', 'replace').strip()[:200]}")
    return p


def git_text(cwd, *args):
    return git(cwd, *args).stdout.decode("utf-8")


def one_line(text):
    """A path git printed on one line: only the line ending git appends goes (a name may end in a space or a newline)."""
    return text[:-1] if text.endswith("\n") else text


def repo_top(cwd):
    if not os.path.isdir(cwd):
        raise Fail(f"{cwd} is not a directory")
    p = git(cwd, "rev-parse", "--show-toplevel", check=False)
    if p.returncode != 0:
        raise Fail(f"{cwd} is not inside a git repository")
    # A name may end in whitespace, or not be valid UTF-8: only git's line ending goes, and no byte is refused.
    return one_line(os.fsdecode(p.stdout))


SPEC_DIR_RE = re.compile(r"^spec_dir:(.*)$")


def spec_dir_of(text):
    """The spec directory named by .spectra.yaml text (None = no file): Spectra's own rule."""
    if text is None:
        return "openspec"
    values = [m.group(1) for m in (SPEC_DIR_RE.match(l) for l in lines_of(text)) if m]
    if not values:
        return "openspec"
    raw = values[-1].strip()
    if raw[:1] in ('"', "'"):   # a value in quotes is read whole; " #" starts a comment only outside quotes
        end = raw.find(raw[0], 1)
        if end == -1:
            raise Fail(f".spectra.yaml spec_dir {raw[:60]!r} has an unclosed quote")
        value, rest = raw[1:end], raw[end + 1:]
        # An escape, a doubled quote, a space at an end or text after the quote: not guessed at (#493). Each of them was
        # read as another path, so the checks looked in a directory that Spectra does not use.
        if raw[0] == '"' and "\\" in value or value != value.strip() or not re.fullmatch(r"\s*|\s+#.*", rest):
            raise Fail(f".spectra.yaml spec_dir {raw[:60]!r} cannot be read: write a plain relative path")
    elif raw.startswith("#"):   # "spec_dir: # a comment" names nothing
        value = ""
    else:
        value = raw.split(" #", 1)[0].strip()
    parts = value.replace("\\", "/").split("/")
    if not value or value.startswith(("/", "-", ":")) or ".." in parts or re.match(r"^[A-Za-z]:", value):
        raise Fail(f".spectra.yaml spec_dir {value[:60]!r} must be a relative path inside the repository")
    sd = "/".join(p for p in parts if p not in ("", "."))
    if not sd:
        raise Fail(f".spectra.yaml spec_dir {value[:60]!r} names the repository root, not a directory inside it")
    return sd


def spec_dir_at(top, rev):
    entry = git_text(top, "ls-tree", rev, "--", ".spectra.yaml").strip()
    if not entry:
        return spec_dir_of(None)
    mode, kind = entry.split(None, 2)[:2]
    if kind != "blob" or mode not in ("100644", "100755"):
        raise Fail(f".spectra.yaml at {rev[:12]} is not a regular file ({kind} {mode})")
    p = git(top, "show", f"{rev}:.spectra.yaml", check=False)
    if p.returncode != 0:
        raise Fail(f"cannot read .spectra.yaml at {rev[:12]}")
    return spec_dir_of(p.stdout.decode("utf-8", "replace"))


def spec_dir_worktree(top):
    path = os.path.join(top, ".spectra.yaml")
    if not os.path.lexists(path):
        return spec_dir_of(None)
    if os.path.islink(path) or not os.path.isfile(path):   # a directory or a symlink is not "no file", as at a revision
        raise Fail("cannot read .spectra.yaml: it is not a regular file")
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        raise Fail(f"cannot read .spectra.yaml: {exc.strerror or exc}")
    return spec_dir_of(text)


def resolve(cwd, rev):
    p = git(cwd, "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}", check=False)
    if p.returncode != 0:
        raise Fail(f"revision {rev!r} does not exist")
    return p.stdout.decode("utf-8").strip()


def empty_tree(top):
    """The id of git's empty tree in this repository (it depends on the object format). Git knows it without storing it."""
    return git_text(top, "hash-object", "-t", "tree", os.devnull).strip()


def resolve_base(top, rev):
    """A commit, or the empty tree: the base of work that starts in the root commit (#563)."""
    return rev if rev == empty_tree(top) else resolve(top, rev)


# ── declared ────────────────────────────────────────────────────────────────

def declared_of(text):
    """(form, changes, reason) for the text of an Implementation Complete comment."""
    has_marker, specs, fence = False, [], None
    for line in lines_of(text):
        inside_before = fence is not None
        fence, delimiter = fence_step(line, fence)
        if inside_before or delimiter:
            continue
        if MARKER in line:
            has_marker = True
        s = SPEC_LINE_RE.match(line)
        if s:
            specs.append(s.group(1).strip())
    if not specs:
        if has_marker:
            return "invalid", [], "the comment carries the marker but no **Spec**: line outside a code block"
        return "legacy", [], "no marker and no **Spec**: line: posted before this check existed"
    if len(specs) > 1:
        return "invalid", [], f"{len(specs)} **Spec**: lines; there must be exactly one"
    value = specs[0]
    if value == "no behaviour change":
        return "no-behaviour-change", [], ""
    if value == "third-party clone":
        return "third-party-clone", [], ""
    if value == DECLINED:
        return "declined", [], ""
    if value == "change" or value.startswith("change "):
        names = [n.strip() for n in value[len("change"):].split(",")]
        if not names or any(not n for n in names):
            return "invalid", [], "`change` needs one or more change names separated by commas"
        bad = [n for n in names if not NAME_RE.match(n)]
        if bad:
            return "invalid", [], f"not a change name (lower-case letters, digits, hyphens): {bad[0][:60]!r}"
        if len(set(names)) != len(names):
            return "invalid", [], "a change name is listed twice"
        return "change", names, ""
    return "invalid", [], f"unknown form {value[:60]!r}; expected `change <name>`, `no behaviour change`, `third-party clone` or `{DECLINED}`"


def read_comment(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return fh.read()
    except (OSError, UnicodeDecodeError) as exc:
        raise Fail(f"cannot read {path}: {exc.__class__.__name__}")


def cmd_declared(argv):
    a = parse(argv, {"--file"}, ["--file"])
    try:
        text = read_comment(a["--file"])
    except Fail as exc:
        print(f"spec-change: {exc}", file=sys.stderr)
        return 2
    form, changes, reason = declared_of(text)
    return emit({"form": form, "changes": changes, "reason": reason}, 1 if form == "invalid" else 0)


# ── archived ────────────────────────────────────────────────────────────────

def cmd_archived(argv):
    a = parse(argv, {"--file", "--cwd", "--ref"}, ["--file", "--cwd", "--ref"])
    try:
        form, changes, reason = declared_of(read_comment(a["--file"]))
        if form == "invalid":
            return emit({"status": "refuse", "not_archived": [], "reason": "the **Spec**: line is invalid: " + reason}, 1)
        if form != "change":
            return emit({"status": "pass", "not_archived": [], "reason": f"form {form}: nothing to archive"}, 0)
        top = repo_top(a["--cwd"])
        rev = resolve(top, a["--ref"])
        sd = spec_dir_at(top, rev)
        try:
            listing = git_text(top, "ls-tree", "-d", "-z", "--name-only", rev, "--", f"{sd}/changes/", f"{sd}/changes/archive/")
        except UnicodeDecodeError:   # exit 1 would read as refuse (#558)
            raise Fail(f"a path under {sd}/changes/ is not valid UTF-8")
        dirs = set(p for p in listing.split("\0") if p)
        archived = [d.rsplit("/", 1)[1] for d in dirs if d.startswith(f"{sd}/changes/archive/")]
        not_archived, why = [], []
        for name in changes:
            open_dir = f"{sd}/changes/{name}" in dirs
            hits = [d for d in archived if re.match(ARCHIVE_DIR_RE % re.escape(name), d)]
            if open_dir or len(hits) != 1:
                not_archived.append(name)
                why.append(f"{name}: " + (f"still under {sd}/changes/" if open_dir else
                                          "no archive directory" if not hits else f"{len(hits)} archive directories"))
        if not_archived:
            return emit({"status": "refuse", "not_archived": not_archived,
                         "reason": f"not archived at {rev[:12]}: " + "; ".join(why)}, 1)
        return emit({"status": "pass", "not_archived": [], "reason": f"archived at {rev[:12]}"}, 0)
    except Fail as exc:
        return emit({"status": "error", "not_archived": [], "reason": str(exc)}, 2)


# ── links ───────────────────────────────────────────────────────────────────

def spec_files(top, rev, sd):
    out = git_text(top, "ls-tree", "-r", "-z", "--name-only", rev, "--", f"{sd}/specs/")
    return [p for p in out.split("\0") if re.match(r"^%s/specs/[^/]+/spec\.md$" % re.escape(sd), p)]


def read_at(top, rev, path):
    raw = git(top, "show", f"{rev}:{path}").stdout
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        raise Fail(f"{path} at {rev[:12]} is not UTF-8 text")


THEMATIC_RE = re.compile(r"^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$")


def block_text(lines):
    """A requirement block without the blank lines and separators (---, ***, ___) at its end.

    Spectra's archive appends a requirement to an existing spec as "\\n\\n---\\n### Requirement: …".
    Those lines belong between blocks, not to the block before them; counting them made an untouched
    requirement read as changed (found on this repository's own idd-verify spec, #480).
    """
    lines = list(lines)
    while lines and (not lines[-1].strip() or THEMATIC_RE.match(lines[-1])):
        lines.pop()
    return "\n".join(lines).strip()


def lines_of(text):
    return LINE_SPLIT_RE.split(text)


def grep_records(out):
    """The (file, line) pairs in the output of `git grep -I -z`, which is a run of `<file>\0<line>\n` records.

    A file name can hold a newline and a matched line cannot, so the name ends at the first NUL and the line at
    the next newline. Cutting the output at every newline put a match in `a\nb.sh` under the path `b.sh`, and
    the checks that leave out the spec directory and `.md` files then read the wrong path (#495).
    """
    pos = 0
    while True:
        nul = out.find("\0", pos)
        if nul < 0:
            return
        end = out.find("\n", nul + 1)
        if end < 0:
            end = len(out)
        yield out[pos:nul], out[nul + 1:end]
        pos = end + 1


def fence_step(line, fence):
    """CommonMark fences: (fence after this line, whether this line is a fence delimiter).

    A fence opens on three or more backticks (whose info string has no backtick) or tildes, and closes
    only on a line of the same character, at least as long, with nothing but whitespace after it.
    """
    m = FENCE_OPEN_RE.match(line)
    if fence is None:
        if m and not (m.group(1)[0] == "`" and "`" in m.group(2)):
            return (m.group(1)[0], len(m.group(1))), True
        return None, False
    if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= fence[1] and not m.group(2).strip():
        return None, True
    return fence, False


def fence_after(text, fence=None):
    """The fence that is open at the end of a text, or None."""
    for line in lines_of(text):
        fence, _ = fence_step(line, fence)
    return fence


def requirements(text, strict=False, whole=False):
    """{name: (block text, lines of the block outside code fences)} for the `### Requirement:` blocks.

    whole: a block goes on to the next requirement or `##` heading, as Spectra's archive replaces it. Without it, as `links`
    reads a requirement, every heading up to the third level ends it.

    strict (the head revision): a heading meant as a requirement that does not parse as
    `### Requirement: <name>` is an error, not an absent requirement (verify round 1 of #480), and so is
    a name used twice in the capability (round 2: the second block silently replaced the first).
    """
    reqs, name, buf, plain, fence = {}, None, [], [], None

    def close():
        if name is None:
            return
        if name in reqs:
            if strict:
                raise Fail(f"the requirement {name!r} appears twice in one capability")
            return
        reqs[name] = (block_text(buf), list(plain))

    for line in lines_of(text):
        inside_before = fence is not None
        fence, delimiter = fence_step(line, fence)
        fenced = inside_before or delimiter
        if not fenced:
            r = REQ_RE.match(line)
            if strict and REQ_LIKE_RE.match(line) and not (r and r.group(1)):
                raise Fail(f"cannot parse the requirement heading {line.strip()!r}; "
                           "write it as `### Requirement: <name>`")
            if r or (H2_RE.match(line) if whole else re.match(r"^ {0,3}#{1,3} ", line)):
                close()
                name, buf, plain = (r.group(1), [line], []) if r else (None, [], [])
                continue
        if name is not None:
            buf.append(line)
            if not fenced:
                plain.append(line)
    if strict and fence is not None:
        raise Fail("a code fence opened in this spec never closes; the requirements after it would go unchecked")
    close()
    return reqs


def examples(lines):
    """Example titles among lines outside code fences."""
    return [m.group(1).strip() for m in (EXAMPLE_RE.match(l) for l in lines) if m]


def scenarios(lines):
    """Scenario titles among lines outside code fences, without the empty ones."""
    return [t for t in (m.group(1).strip() for m in (SCENARIO_RE.match(l) for l in lines) if m) if t]


def scenario_of_examples(lines):
    """{Example title: title of the Scenario it stands under} among lines outside code fences ("" for none)."""
    out, scenario = {}, ""
    for line in lines:
        m = SCENARIO_RE.match(line)
        if m:
            scenario = m.group(1).strip()
        m = EXAMPLE_RE.match(line)
        if m:
            out[m.group(1).strip()] = scenario
    return out


def example_markers(cap, scenario, title):
    """The two markers that tie a test to an Example, as (text, regex for the rest of its line): IDD's own, and
    Spectra's `spectra-scenario: <capability> / <Scenario> / <Example>`, with the Scenario it stands under (#754)."""
    out = [(f"spec-example: {cap} / {title}", re.compile(MARKER_REST))]
    if scenario:
        out.append((f"spectra-scenario: {cap} / {scenario} / {title}", re.compile(MARKER_REST)))
    return out


def scenario_markers(cap, titles):
    """Spectra's marker for a Scenario, for a requirement that has no Example (#754)."""
    return [(f"spectra-scenario: {cap} / {title}", re.compile(MARKER_REST)) for title in titles]


def submodule_git(cwd, *args, stdin=None):
    """Read a checkout without inheriting another repository or fetching missing objects."""
    env = dict(os.environ, GIT_LITERAL_PATHSPECS="1", GIT_NO_LAZY_FETCH="1")
    for name in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
                 "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_COMMON_DIR"):
        env.pop(name, None)
    command = ["git", "-c", "core.quotePath=false", "-c", "safe.bareRepository=explicit", "-C", cwd, *args]
    try:
        return subprocess.run(command, capture_output=True, env=env, input=stdin, timeout=GIT_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired):
        # A checkout that disappears, becomes unreadable or keeps git busy past the limit is also unavailable.
        return subprocess.CompletedProcess(command, 128, b"", b"")


def submodule_lacks_objects(directory, rev):
    """Does the object store of a submodule lack, or fail to open, an object of the recorded commit?"""
    p = submodule_git(directory, "rev-list", "--objects", "--no-walk", "--missing=print", rev)
    if p.returncode != 0:
        return True
    ids = []
    # git ends every record with a line feed and prints a file name only up to its first line feed (the rest of the
    # name is not printed), so split at line feeds only: a name can hold a carriage return, and "?" starts a record
    # only when an object id follows it.
    for record in p.stdout.split(b"\n"):
        if not record:
            continue
        if re.fullmatch(rb"\?[0-9a-f]+", record):
            return True
        ids.append(record.split(b" ", 1)[0])
    # rev-list asks only whether each object exists. An object file that is present but cannot be opened (an
    # empty file, for one) is listed as present; git 2.55 and older then skip the file in the search without failing
    # (2.56 ends the search with 128): --batch-check opens every object. One that opens and cannot be read to its
    # end is caught by the exit code of the search only when the search reads it: git grep reads the files of a
    # tree, not the target of a symbolic link, so a link whose object cannot be read to its end is not caught there.
    # It gets the ids alone (with the names, every named object would be answered as missing), and it runs
    # with lazy fetching off like every other command here.
    p = submodule_git(directory, "cat-file", "--batch-check", stdin=b"".join(i + b"\n" for i in ids))
    answers = [line for line in p.stdout.split(b"\n") if line]
    return p.returncode != 0 or len(answers) != len(ids) or any(a.endswith(b" missing") for a in answers)


def main_git_directories(top, cache):
    """The two directories git names at the top directory: the git directory of this working tree and the common
    git directory of the repository (in a linked worktree they differ). Asked once in a run, and only when a
    submodule's directory is examined. A relative answer is relative to the top directory, where git ran; an
    answer that names no directory ends the run (joined to the top directory it would be the top directory,
    which is never compared)."""
    if "main_git_dirs" not in cache:
        found = []
        for option in ("--absolute-git-dir", "--git-common-dir"):
            printed = one_line(os.fsdecode(git(top, "rev-parse", option).stdout))
            if not printed:
                raise Fail("the git directory of the repository cannot be read")
            found.append(printed if os.path.isabs(printed) else os.path.join(top, printed))
        cache["main_git_dirs"] = tuple(found)
    return cache["main_git_dirs"]


def directories_below_top(directory, top):
    """The directories passed on the way from directory, with symbolic links resolved, up to the top directory:
    the resolved directory itself, unless it is the top directory, and each directory between the two. None when
    the top directory is not met on the way up to the root.

    Directories are compared, not names: two paths name one directory when the operating system reports the same
    device and inode for both. A resolved path can spell the top directory otherwise than git does (another letter
    case on a volume that folds case; on macOS, with /System/Volumes/Data in front). A directory that cannot be
    examined (one that is not there, for one) is not the top directory."""
    try:
        top_stat = os.stat(top)
    except OSError:
        raise Fail("the top directory of the repository cannot be read")
    passed = []
    current = os.path.realpath(directory)
    while True:
        try:
            if os.path.samestat(os.stat(current), top_stat):
                return passed
        except OSError:
            pass
        parent = os.path.dirname(current)
        if parent == current:   # the root, and the top directory was not met
            return None
        passed.append(current)
        current = parent


def under_git_directory(passed, git_dirs):
    """Is one of the directories in passed (see directories_below_top) one of git_dirs?

    The top directory is not in passed, so it is never compared. Directories are compared, not names: a git
    directory made apart can have any name, and on a volume that folds case a path can spell `.git` in another
    case. A directory that cannot be examined is not one of them."""
    try:
        wanted = [os.stat(git_dir) for git_dir in git_dirs]
    except OSError:
        raise Fail("the git directory of the repository cannot be read")
    for current in passed:
        try:
            here = os.stat(current)
        except OSError:
            continue
        if any(os.path.samestat(here, one) for one in wanted):
            return True
    return False


def leaves_repository(directory, top, cache):
    """Condition 2 fails: the top directory is not met on the way up from the directory, or a directory passed
    on that way is one of the two that git names at the top directory. Git is asked for the two only when the
    top directory was met."""
    passed = directories_below_top(directory, top)
    if passed is None:
        return True
    return under_git_directory(passed, main_git_directories(top, cache))


def in_spec_directory(directory, top, sd):
    """Is the directory, with symbolic links resolved, the spec directory of the main repository or under it?
    Asked after condition 2 holds, so the top directory is met on the way up. Directories are compared, not
    names: a link, or another spelling of the name, can lead into the spec directory from a path that is not
    under it by name. A spec directory that cannot be examined (one that is not there) has nothing under it."""
    passed = directories_below_top(directory, top)
    if not passed:
        return False
    try:
        spec = os.stat(os.path.join(top, sd))
    except OSError:
        return False
    for current in passed:
        try:
            here = os.stat(current)
        except OSError:
            continue
        if os.path.samestat(here, spec):
            return True
    return False


def same_directory(one, other):
    """Do the two paths name one directory? Compared by device and inode, not by name."""
    try:
        return os.path.samefile(one, other)
    except OSError:
        return False


def marker_files(top, head, markers, sd, cache):
    """Tracked files at head, outside the spec directory and not .md, with a line that holds one of markers (a list
    of (text, regex)) and matches its regex after the text; also return submodules that could not be searched."""
    unavailable, visited = [], set()
    pending = [(top, head, "", None)]
    while pending:
        directory, rev, prefix, link = pending.pop()
        if link is not None:
            path = link["path"]
            if link["reason"] is None:   # Check a child only when the search reaches it.
                reason = ""
                if os.path.isabs(path) or any(p in ("", ".", "..") for p in path.split("/")):
                    reason = "path leaves the repository"
                elif leaves_repository(directory, top, cache):
                    # Condition 2: not under the top directory, or one of the two directories, or under one.
                    reason = "path leaves the repository"
                elif in_spec_directory(directory, top, sd):
                    # In the spec directory under another name: not searched, and not one that could not be.
                    link["in_spec"] = True
                elif not os.path.isdir(directory) or os.path.islink(directory) or not os.path.lexists(os.path.join(directory, ".git")):
                    reason = "not checked out"
                else:
                    if "git_supported" not in cache:
                        # Older git ignores GIT_NO_LAZY_FETCH, so do not open a submodule with it.
                        try:
                            p = subprocess.run(["git", "version"], capture_output=True, timeout=GIT_TIMEOUT)
                            version = re.match(rb"git version (\d+)\.(\d+)", p.stdout)
                            cache["git_supported"] = (p.returncode == 0 and version is not None
                                                      and tuple(map(int, version.groups())) >= (2, 45))
                        except (OSError, ValueError, subprocess.SubprocessError):
                            cache["git_supported"] = False
                    if not cache["git_supported"]:
                        reason = "git is older than 2.45"
                    else:
                        p = submodule_git(directory, "rev-parse", "--show-toplevel")
                        reported_top = one_line(os.fsdecode(p.stdout))
                        if p.returncode != 0:
                            reason = "git refused to open it"
                        elif not same_directory(reported_top, directory):
                            # Condition 5: git names another directory as the top (compared as directories).
                            reason = "not checked out"
                        elif submodule_git(directory, "cat-file", "-e", rev + "^{commit}").returncode != 0:
                            reason = f"recorded commit {rev[:12]} is not in its object store"
                link["reason"] = reason
            if link.get("in_spec"):
                continue
            if link["reason"]:
                unavailable.append((prefix[:-1], link["reason"]))
                continue
        key = (os.path.realpath(directory), rev)
        if key in visited:
            continue
        visited.add(key)
        cached = cache.setdefault(key, {})
        if link is not None and "lacks_objects" not in cached:
            cached["lacks_objects"] = submodule_lacks_objects(directory, rev)
        # --no-recurse-submodules: with submodule.recurse set, git grep would walk the submodules itself, skip one
        # that is not checked out without saying so, and die on a recorded commit it cannot read.
        # -I: a binary file is reported as one line without a NUL ("Binary file … matches"), which never counted
        # as a marker; leaving those lines out makes the output nothing but `<file>\0<line>\n` records.
        # --no-color: with color.ui or color.grep on, the colour codes are part of the output and hide a marker or the
        # path that leaves a file out (#556).
        args = ("grep", "--no-recurse-submodules", "--no-color", "-I", "-z", "-F",
                *(part for text, _ in markers for part in ("-e", text)), rev, "--", ".")
        p = submodule_git(directory, *args) if link is not None else git(directory, *args, check=False)
        if link is None and p.returncode not in (0, 1):   # the main repository: as before this branch
            raise Fail("git grep failed: " + p.stderr.decode("utf-8", "replace").strip()[:200])
        # A search of a submodule that ended with another code printed as much as its worker threads got to:
        # that output is not used, or the same repository would answer ok on one run and error on the next.
        search_died = link is not None and p.returncode not in (0, 1)
        for where, content in ([] if search_died else grep_records(p.stdout.decode("utf-8", "replace"))):
            content = lines_of(content)[0]   # CommonMark line endings: text after U+2028 stays on this line
            path = prefix + (where[len(rev) + 1:] if where.startswith(rev + ":") else where)
            if path.startswith(sd + "/") or path.lower().endswith(".md"):
                continue
            if any(rest_re.fullmatch(rest) for text, rest_re in markers for rest in content.split(text)[1:]):
                return [path], unavailable
        unreadable = link is not None and (cached["lacks_objects"] or search_died)
        if unreadable:
            unavailable.append((prefix[:-1], "its recorded commit could not be read"))
        # An unreadable file does not hide the gitlinks of a tree that can still be listed.
        if "links" not in cached:
            args = ("ls-tree", "-r", "-z", rev)
            p = submodule_git(directory, *args) if link is not None else git(directory, *args)
            cached["links"] = None
            if p.returncode == 0:
                links = []
                for entry in p.stdout.split(b"\0"):
                    if not entry:
                        continue
                    info, _, raw_path = entry.partition(b"\t")
                    mode, _, commit = info.decode("ascii").split()
                    if mode != "160000":
                        continue
                    links.append({"path": os.fsdecode(raw_path), "commit": commit, "reason": None})
                cached["links"] = links
        if cached["links"] is None:
            if not unreadable:
                unavailable.append((prefix[:-1], "its recorded commit could not be read"))
            continue
        children = []
        for child in cached["links"]:
            path = child["path"]
            if (prefix + path).startswith(sd + "/"):
                continue
            children.append((os.path.join(directory, path), child["commit"], prefix + path + "/", child))
        pending.extend(reversed(children))
    return [], unavailable


def has_marker(top, head, markers, sd, cache, what):
    """Does a file that counts carry one of the markers? Fail when none does and a submodule could not be searched."""
    files, unavailable = marker_files(top, head, markers, sd, cache)
    if files:
        return True
    if unavailable:
        reasons = []
        for path, reason in sorted(unavailable)[:5]:
            path = path.encode("utf-8", "surrogateescape").decode("utf-8", "replace")
            if len(path) > 200:
                path = path[:200] + "..."
            reasons.append(f"submodule {path}: {reason}")
        if len(unavailable) > 5:
            reasons.append(f"and {len(unavailable) - 5} more")
        raise Fail(f"cannot decide whether {what} has a marker: " + "; ".join(reasons))
    return False


def cmd_links(argv):
    a = parse(argv, {"--base", "--head", "--cwd", "--file"}, ["--base"])
    try:
        form = declared_of(read_comment(a["--file"]))[0] if "--file" in a else ""
        top = repo_top(a.get("--cwd", "."))
        base = resolve_base(top, a["--base"])
        head = resolve(top, a.get("--head", "HEAD"))
        sd, sd_base = spec_dir_at(top, head), spec_dir_at(top, base)
        try:
            base_files = {p[len(sd_base):]: p for p in spec_files(top, base, sd_base)}
            if not git_text(top, "ls-tree", "-r", "-z", "--name-only", head, "--", f"{sd}/specs/").strip("\0"):
                if form in NO_CHANGE_FORMS and not git_text(top, "ls-tree", "-r", "-z", "--name-only", base, "--",
                                                            f"{sd_base}/specs/").strip("\0"):
                    return emit({"status": "ok", "missing": [], "reason": f"form {form}: the repository holds no "
                                 "spec, so there is nothing to link"}, 0)
                raise Fail(f"{sd}/specs/ holds no tracked file at {head[:12]}: check `spec_dir` in .spectra.yaml")
            head_files = spec_files(top, head, sd)
            # #493: a range that points spec_dir elsewhere and leaves the specs where they were would have its changes to
            # them unread. A real move leaves none behind; a first spec directory had none before.
            if sd != sd_base and base_files and git_text(top, "ls-tree", "-r", "-z", "--name-only", head, "--", f"{sd_base}/specs/").strip("\0"):
                raise Fail(f"spec_dir in .spectra.yaml changes in this range from {sd_base} to {sd}, and {sd_base}/specs/ "
                           "still holds specs at the head: move them all or leave spec_dir as it was")
        except UnicodeDecodeError:
            raise Fail("a path under the spec directory is not valid UTF-8")
        missing, cache = [], {}
        for path in head_files:
            cap = path[len(sd) + len("/specs/"):].split("/")[0]
            new = requirements(read_at(top, head, path), strict=True)
            rel = path[len(sd):]
            old = requirements(read_at(top, base, base_files[rel])) if rel in base_files else {}
            titles = [t for _, plain in new.values() for t in examples(plain)]
            for name, (block, plain) in new.items():
                if name in old and plain_text(lines_of(old[name][0])) == plain_text(lines_of(block)):
                    continue
                exs = examples(plain)
                if not exs:
                    reasons = [m.group(1).strip() for m in (NO_CHECK_RE.match(l) for l in plain) if m]
                    if any(reasons):
                        continue
                    titles_here = scenarios(plain)
                    if titles_here and has_marker(top, head, scenario_markers(cap, titles_here), sd, cache,
                                                  f"the requirement '{cap} / {name}'"):
                        continue
                    missing.append({"capability": cap, "requirement": name, "example": "",
                                    "why": "no Example, no `No executable check:` line with a reason, and no test "
                                           "marked `spectra-scenario:` for one of its Scenarios"})
                    continue
                under = scenario_of_examples(plain)
                for title in exs:
                    if not title:
                        missing.append({"capability": cap, "requirement": name, "example": "",
                                        "why": "an Example has no title"})
                    elif titles.count(title) > 1:
                        missing.append({"capability": cap, "requirement": name, "example": title,
                                        "why": "the Example title is used more than once in this capability"})
                    elif not has_marker(top, head, example_markers(cap, under[title], title), sd, cache, f"the Example '{cap} / {title}'"):
                        missing.append({"capability": cap, "requirement": name, "example": title,
                                        "why": f"no tracked file outside {sd}/ (and not .md) carries its marker"})
            # #760: an Example that the range took out of the capability while a test still carries its marker: a delta cut
            # short loses one that way, and everything else stays green.
            for name, (_, plain) in old.items():
                under = scenario_of_examples(plain)
                for title in examples(plain):
                    if title and title not in titles:
                        left, _ = marker_files(top, head, example_markers(cap, under[title], title), sd, cache)
                        if left:
                            missing.append({"capability": cap, "requirement": name, "example": title,
                                            "why": f"the Example is no longer in the spec, but {left[0]} still carries its "
                                                   "marker: put the Example back, or take the test or its marker away"})
        if missing:
            return emit({"status": "missing", "missing": missing, "reason": f"{len(missing)} item(s) without a check"}, 1)
        return emit({"status": "ok", "missing": [], "reason": ""}, 0)
    except (Fail, OSError, ValueError, RecursionError) as exc:
        reason = str(exc).encode("utf-8", "surrogateescape").decode("utf-8", "replace")
        return emit({"status": "error", "missing": [], "reason": reason}, 2)


# ── preflight ───────────────────────────────────────────────────────────────

def this_platform():
    """<system>-<processor> of this machine, in the names of the npm package's builds."""
    system = {"darwin": "darwin", "linux": "linux"}.get(sys.platform)
    if system is None:
        system = "windows" if sys.platform in ("win32", "cygwin", "msys") else sys.platform
    machine = platform.machine().lower()
    cpu = {"x86_64": "x64", "amd64": "x64", "arm64": "arm64", "aarch64": "arm64"}.get(machine, machine or "unknown")
    return f"{system}-{cpu}"


def node_version():
    """(major, minor, patch) printed by `node --version`, None when it printed no version, or "missing"."""
    node = shutil.which("node")
    if node is None:
        return "missing"
    try:
        p = subprocess.run([node, "--version"], capture_output=True, timeout=20)
        out = p.stdout.decode("utf-8")
    except (OSError, subprocess.SubprocessError, UnicodeDecodeError):   # bytes that are not text: no usable version
        return None
    m = re.fullmatch(r"v?(\d+)\.(\d+)\.(\d+)\s*", out)
    return tuple(int(x) for x in m.groups()) if p.returncode == 0 and m else None


def spectra_command(plat, appdir):
    """The name of Spectra's command to call, or {message, install} when there is none to call (#742).
    The causes are checked in the order of requirement "A missing Spectra command names its cause"."""
    system, _, cpu = plat.partition("-")
    app = os.path.join(appdir, "Spectra.app")
    if shutil.which("spectra") is not None:
        return "spectra"
    if system == "darwin" and os.path.isdir(app):
        cli = shlex.quote(os.path.join(app, "Contents", "MacOS", "spectra"))
        return {"install": "", "message": "install Spectra's command: the desktop app is installed but `spectra` is "
                f"not on PATH. Link its command into a directory on PATH (`ln -s {cli} <directory on PATH>/spectra`) "
                "and run the wrapper again" + NOT_OPTIONAL}
    if shutil.which("spxa") is not None:
        return "spxa"
    desktop = DESKTOP_HINT if system == "darwin" else ""
    if system == "windows":
        return {"install": "", "message": "install Spectra: IDD does not install it on Windows yet (#745); install "
                f"it yourself (`{NPM_INSTALL}`) and run the wrapper again" + NOT_OPTIONAL}
    if system not in ("darwin", "linux") or cpu not in ("x64", "arm64"):
        return {"install": "", "message": f"install Spectra: its npm package has no build for this platform ({plat}), "
                "so IDD cannot install it here" + NOT_OPTIONAL}
    need = "IDD installs its command `spxa` with npm, which needs Node.js 22.14 or newer"
    version = node_version()
    if version == "missing":
        return {"install": "", "message": f"install Spectra: {need}, and `node` is not on PATH. Install Node.js and "
                "run the wrapper again" + desktop + NOT_OPTIONAL}
    if version is None:
        return {"install": "", "message": f"install Spectra: {need}, and `node --version` did not print a version. "
                "Fix Node.js and run the wrapper again" + desktop + NOT_OPTIONAL}
    if version[:2] < NODE_MIN:
        found = ".".join(str(x) for x in version)
        return {"install": "", "message": f"install Spectra: {need}; this Node.js is {found}. Update Node.js and run "
                "the wrapper again" + desktop + NOT_OPTIONAL}
    if shutil.which("npm") is None:
        return {"install": "", "message": f"install Spectra: {need}, and `npm` is not on PATH. Install npm and run "
                "the wrapper again" + desktop + NOT_OPTIONAL}
    return {"install": "npm", "message": f"install Spectra: its command is not on PATH. In an attended run IDD asks "
            f"once and then runs `{NPM_INSTALL}`; installing it accepts Spectra's licence ({SPXA_LICENCE}). An "
            "unattended run does not install it: run that command yourself and run the wrapper again" + desktop
            + NOT_OPTIONAL}


SPECTRA_SKILLS = ("propose", "apply", "verify")   # Spectra's own names, without the prefix `spectra-`


def skills_unprintable(command):
    """The first skill whose text `<command> instructions --skill <name>` does not print, or "" (#648)."""
    for name in SPECTRA_SKILLS:
        try:
            p = subprocess.run([shutil.which(command), "instructions", "--skill", name], capture_output=True, timeout=60)
        except (OSError, subprocess.SubprocessError):
            return name
        if p.returncode != 0 or not p.stdout.strip():
            return name
    return ""


def git_dirs_differ(top):
    """Is this a git linked worktree? Spectra writes into the main working tree from one."""
    # Plain --git-dir / --git-common-dir (relative to top when not absolute): --path-format needs git 2.31.
    gd = os.path.join(top, one_line(git_text(top, "rev-parse", "--git-dir")))
    cd = os.path.join(top, one_line(git_text(top, "rev-parse", "--git-common-dir")))
    return os.path.realpath(gd) != os.path.realpath(cd)


def dirty_paths(top):
    """The paths git status reports (untracked files one by one; ignored files are not reported)."""
    fields = git(top, "status", "--porcelain=v1", "-z", "--no-renames", "--untracked-files=all").stdout.split(b"\0")
    return {os.fsdecode(x[3:]) for x in fields if len(x) > 3}


def bytes_of(path):
    try:
        with open(path, "rb") as fh:
            return fh.read()
    except FileNotFoundError:
        return None


def uncommitted_bootstrap(top, sd):
    """Is the spec directory there without HEAD holding any of it: files git reports, not committed? (#503)
    Fail when git ignores it. A repository without a commit, or an empty directory, is not judged."""
    if git(top, "rev-parse", "--verify", "-q", "HEAD^{commit}", check=False).returncode != 0:
        return False
    if git(top, "ls-tree", "HEAD", "--", sd).stdout.strip():
        return False
    # check-ignore refuses the literal pathspecs that git() sets; its argument is a path, not a pattern.
    env = {k: v for k, v in os.environ.items() if k != "GIT_LITERAL_PATHSPECS"}
    try:
        ignored = subprocess.run(["git", "-C", top, "check-ignore", "-q", "--no-index", "--", f"{sd}/specs/x/spec.md"],
                                 capture_output=True, env=env, timeout=GIT_TIMEOUT).returncode
    except subprocess.TimeoutExpired:
        raise Fail(f"git check-ignore did not end within {GIT_TIMEOUT} seconds")
    if ignored == 0:
        raise Fail(f"git ignores {sd}/, so no spec can be committed: take the rule out of the ignore file")
    return any(x.startswith(sd + "/") for x in dirty_paths(top))


def only_spectra_added(top, path):
    """Does the working copy of CLAUDE.md or .gitignore differ from HEAD only by the part Spectra writes?"""
    old = git(top, "show", f"HEAD:{path}", check=False).stdout.decode("utf-8", "replace").strip()
    now = (bytes_of(os.path.join(top, path)) or b"").decode("utf-8", "replace")
    if old not in now:
        return False
    rest = now.replace(old, "", 1).strip() if old else now.strip()
    if path == "CLAUDE.md":
        return rest.startswith("<!-- SPECTRA:START") and rest.endswith("<!-- SPECTRA:END -->") and rest.count("<!-- SPECTRA:") == 2
    return bool(rest) and set(x.strip() for x in rest.splitlines()) <= {"", "# Spectra app data", ".spectra/"}


def commit_bootstrap(top, paths, n):
    git(top, "add", "--", *paths)
    git(top, "commit", "-q", "-m", f"chore: initialise Spectra, for the spec of this issue (#{n})", "--", *paths)


def bootstrap_file(x, sd):
    """Is the path one that `spectra init` makes? A change under <spec dir>/changes/ is not."""
    return (x == ".spectra.yaml" or x.startswith((".claude/skills/spectra-", ".claude/commands/spectra"))
            or x.startswith(sd + "/") and (not x.startswith(sd + "/changes/") or x == sd + "/changes/archive/.gitkeep"))


def cmd_init(argv):
    a = parse(argv, {"--cwd", "--issue"}, ["--cwd", "--issue"])
    if not ISSUE_RE.match(a["--issue"]):
        raise Usage("--issue is not an issue number (a decimal number without a leading zero)")
    try:
        top = repo_top(a["--cwd"])
        if git_dirs_differ(top):
            raise Fail("this is a git linked worktree; spectra writes into the main working tree from here")
        sd = spec_dir_worktree(top)
        if os.path.isdir(os.path.join(top, sd)):
            if not uncommitted_bootstrap(top, sd):
                return emit({"status": "ok", "committed": [], "left": []}, 0)
            # An earlier init made the files and its commit failed: commit them now. Spectra is not run again.
            dirty = dirty_paths(top)
            both = [x for x in ("CLAUDE.md", ".gitignore") if x in dirty]
            made = sorted([x for x in dirty if bootstrap_file(x, sd)] + [x for x in both if only_spectra_added(top, x)])
            if not any(x.startswith(sd + "/") for x in made):
                raise Fail(f"{sd}/ holds only changes that are not committed, and no file of an initialised spec directory")
            commit_bootstrap(top, made, a["--issue"])
            return emit({"status": "ok", "committed": made, "left": sorted(x for x in both if x not in made)}, 0)
        command = spectra_command(this_platform(), "/Applications")
        if isinstance(command, dict):
            raise Fail(command["message"])
        skills = os.path.join(top, ".claude", "skills")
        have_skills = os.path.isdir(skills) and any(n.startswith("spectra-") for n in os.listdir(skills))
        settings = os.path.join(top, ".claude", "settings.json")
        before, dirty = bytes_of(settings), dirty_paths(top)
        own = {p: bytes_of(os.path.join(top, p)) for p in ("CLAUDE.md", ".gitignore") if p in dirty}
        try:
            p = subprocess.run([shutil.which(command), "init"] + ([] if have_skills else ["--tools", "claude"]),
                               cwd=top, capture_output=True, timeout=300)
        except subprocess.SubprocessError as exc:
            raise Fail(f"`{command} init` could not be run: {exc}")
        finally:   # the settings of Claude Code are not Spectra's to change: a spec directory does not need them
            if bytes_of(settings) != before:
                if before is None:
                    os.unlink(settings)
                else:
                    with open(settings, "wb") as fh:
                        fh.write(before)
        if p.returncode != 0:
            raise Fail(f"`{command} init` failed (exit {p.returncode}): {p.stderr.decode('utf-8', 'replace').strip()[:200]}")
        sd = spec_dir_worktree(top)
        made = sorted(x for x in dirty_paths(top) - dirty
                      if x in ("CLAUDE.md", ".gitignore") or bootstrap_file(x, sd))
        if not os.path.isdir(os.path.join(top, sd)) or not any(x.startswith(sd + "/") for x in made):
            raise Fail(f"`{command} init` ran, but git sees no new file under {sd}/ (is it ignored?); nothing was committed")
        commit_bootstrap(top, made, a["--issue"])
        left = sorted(x for x, old in own.items() if bytes_of(os.path.join(top, x)) != old)
        return emit({"status": "ok", "committed": made, "left": left}, 0)
    except (Fail, OSError) as exc:
        return emit({"status": "error", "reason": str(exc)}, 2)


def specs_declined(top):
    """Does the IDD configuration above the repository say that its owner keeps no specs (`"spec": "none"`, #626)?"""
    tree = main_tree(top) or top
    path, _ = find_config(tree)
    data = read_config(path, "")[0] if path else None
    if data is None:
        return False
    shown = rel_to(path, tree)
    if "spec" in data.dups:
        raise Fail(f"{shown} has more than one entry for spec (the field is written twice)")
    value = data.get("spec")
    if value not in (None, "none"):
        raise Fail(f'spec in {shown} is {json.dumps(value)[:60]}; the only value is "none" (the owner of this '
                   "repository keeps no specs). Remove the field to keep specs")
    return value == "none"


def cmd_preflight(argv):
    a = parse(argv, {"--cwd", "--can-write", "--platform", "--appdir"}, ["--cwd", "--can-write"])
    if a["--can-write"] not in ("yes", "no"):
        raise Usage("--can-write must be yes or no")
    try:
        top = repo_top(a["--cwd"])
        if a["--can-write"] == "no":
            return emit({"status": "third-party", "message": "the account cannot write to this repository: "
                         "implement without a spec change and declare `**Spec**: third-party clone`"}, 0)
        if specs_declined(top):
            return emit({"status": "declined", "message": "the owner of this repository keeps no specs (`spec` in the "
                         f"IDD configuration): implement without a spec change and declare `**Spec**: {DECLINED}`"}, 0)
        if git_dirs_differ(top):
            return emit({"status": "linked-worktree", "message": "this is a git linked worktree; spectra writes into "
                         "the main working tree from here. Run in the main tree or a standalone clone"}, 1)
        command = spectra_command(a.get("--platform") or this_platform(), a.get("--appdir") or "/Applications")
        if isinstance(command, dict):
            return emit(dict(command, status="install-spectra"), 1)
        skill = skills_unprintable(command)
        if skill:
            return emit({"status": "install-spectra", "install": "", "message": f"update Spectra: `{command} instructions "
                         f"--skill {skill}` prints no text, and the wrapper follows that text when the session does not "
                         f"list Spectra's skills. Update it (the desktop app, or `{NPM_INSTALL}`) and run the wrapper "
                         "again" + NOT_OPTIONAL}, 1)
        sd = spec_dir_worktree(top)
        if not os.path.isdir(os.path.join(top, sd)):
            return emit({"status": "init-openspec", "message": f"this repository has no {sd}/ directory. "
                         "An issue that changes behaviour needs one: the wrapper makes it and commits it with "
                         f"`spec-change.py init` (`{command} init` at its top level)"}, 1)
        if uncommitted_bootstrap(top, sd):
            return emit({"status": "init-openspec", "message": f"{sd}/ is there, but no commit holds it: the wrapper "
                         "commits it with `spec-change.py init`"}, 1)
        return emit({"status": "ready", "message": ""}, 0)
    except Fail as exc:
        return emit({"status": "error", "message": str(exc)}, 2)


# ── ic ──────────────────────────────────────────────────────────────────────

def comments_of(text):
    """The comment objects in text: one JSON array, or several printed one after another."""
    dec, i, out, arrays = json.JSONDecoder(), 0, [], 0
    while True:
        while i < len(text) and text[i].isspace():
            i += 1
        if i >= len(text):
            if not arrays:
                raise ValueError("empty: no JSON array")   # gh exited 0 and printed nothing is not "no comments"
            return out
        value, i = dec.raw_decode(text, i)
        if not isinstance(value, list) or not all(isinstance(c, dict) for c in value):
            raise ValueError("not an array of comment objects")
        out.extend(value)
        arrays += 1


def author_rule(a):
    """The rule of lib/commentauthor.py for this call: writers, or writers and the account running it (#840)."""
    mode = a.get("--authors", AUTHORS[0])
    if mode not in AUTHORS:
        raise Usage("--authors must be " + " or ".join(AUTHORS))
    lib = os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib")
    if lib not in sys.path:
        sys.path.insert(0, lib)
    sys.dont_write_bytecode = True
    import commentauthor
    return commentauthor.Rule(commentauthor.gh_login if mode == AUTHORS[1] else None), mode


def cmd_ic(argv):
    a = parse(argv, {"--comments", "--authors"}, ["--comments"])
    rule, _ = author_rule(a)
    try:
        with open(a["--comments"], encoding="utf-8") as fh:
            comments = comments_of(fh.read())
    except (OSError, UnicodeDecodeError, ValueError, RecursionError) as exc:
        print(f"spec-change ic: cannot read the comments: {str(exc)[:200]}", file=sys.stderr)
        return 2
    chosen = None
    for c in comments:
        body = c.get("body")
        body = body if isinstance(body, str) else ""
        if IC_RE.match(body) and rule.counts(c):
            chosen = body
    if chosen is not None:
        print(chosen)
    return 0


def plan_of(body):
    """(form, change, reason) of the **Spec plan**: line of an Implementation Plan comment body."""
    lines, fence = [], None
    for line in lines_of(body):
        inside_before = fence is not None
        fence, delimiter = fence_step(line, fence)
        if inside_before or delimiter:
            continue
        m = SPEC_PLAN_RE.match(line)
        if m:
            lines.append(m.group(1).strip())
    if not lines:
        return "none", "", "the plan has no **Spec plan**: line outside a code block"
    if len(lines) > 1:
        return "invalid", "", f"{len(lines)} **Spec plan**: lines; there must be exactly one"
    value = lines[0]
    if value.startswith("change "):
        name = value[len("change "):].strip()
        if NAME_RE.match(name):
            return "change", name, ""
        return "invalid", "", f"not a change name: {name[:60]!r}"
    if re.match(r"^no behaviour change( \([a-d]\))?$", value):
        return "no-behaviour-change", "", ""
    if value == "third-party clone":
        return "third-party-clone", "", ""
    if value == DECLINED:
        return "declined", "", ""
    p = PROPOSED_RE.match(value)
    if p:
        return "proposed", p.group(1), ""
    return "invalid", "", f"unknown form {value[:60]!r}"


APPROVED_HEADING_RE = re.compile(r"\s*## Implementation Plan \(Plan tier\)[ \t]*\r?(?:\n|$)")
APPROVED_FORMS = ("change", "no-behaviour-change", "third-party-clone", "declined")


def cmd_plan(argv):
    a = parse(argv, {"--comments", "--spec-change", "--authors"}, ["--comments"])
    rule, mode = author_rule(a)
    want = a.get("--spec-change")
    if want is not None and not NAME_RE.match(want):
        raise Usage("--spec-change is not a change name")
    try:
        with open(a["--comments"], encoding="utf-8") as fh:
            comments = comments_of(fh.read())
    except (OSError, UnicodeDecodeError, ValueError, RecursionError) as exc:
        print(f"spec-change plan: cannot read the comments: {str(exc)[:200]}", file=sys.stderr)
        return 2
    chosen, chosen_id = None, None
    for c in comments:
        body = c.get("body")
        body = body if isinstance(body, str) else ""
        if PLAN_RE.match(body) and rule.counts(c):
            chosen, chosen_id = body, c.get("id") if isinstance(c.get("id"), int) else None
    if chosen is None:
        form, change, approved, heading = "none", "", False, ""
        reason = "no Implementation Plan comment by a writer" + (" or by the account running this" if mode == AUTHORS[1] else "")
    else:
        form, change, reason = plan_of(chosen)
        approved = bool(APPROVED_HEADING_RE.match(chosen)) and form in APPROVED_FORMS
        heading = lines_of(chosen.lstrip())[0].strip()
    if want is not None and form != "invalid" and not (form == "change" and change == want):
        said = f"change {change}" if form == "change" else form
        form, reason = "mismatch", f"the caller handed over the change {want}, but the newest plan says {said}"
    return emit({"form": form, "change": change, "approved_plan": approved, "heading": heading, "comment_id": chosen_id,
                 "reason": reason},
                1 if form in ("invalid", "mismatch") else 0)


# ── delta-check / archive-settle (#557, #617, #664, #678) ───────────────────

H2_RE = re.compile(r"^ {0,3}##[ \t]+(.*?)[ \t]*$")
DELTA_OP_RE = re.compile(r"^(ADDED|MODIFIED|REMOVED|RENAMED) Requirements$", re.IGNORECASE)
RENAME_LINE_RE = re.compile(r"^\s*(?:[-*]\s+)?(FROM|TO):\s*(.*?)\s*$")
NOT_APPLIED_RE = re.compile(r"declares \d+ \w+ operation\(s\) but \d+ applied")
# A trace block: its first line, lines that are neither a code fence, a heading nor another first line and do not end a
# comment, and its end. So a text that only shows how a block begins is none (#912, #913); `unread` finds one that the name
# of a file breaks.
TRACE_RE = re.compile(r"(?m)^<!-- @trace\n"
                      r"((?:(?![^\S\n]*(?:`{3}|~{3})| {0,3}#{1,6} |<!-- @trace\r?\n|.*-->)[^\n]*\n)*)-->")


def sections(text):
    """[(title, [lines])] for the `##` headings outside code fences, in file order."""
    out, fence = [], None
    for line in lines_of(text):
        inside_before = fence is not None
        fence, delimiter = fence_step(line, fence)
        m = None if inside_before or delimiter else H2_RE.match(line)
        if m:
            out.append((m.group(1), []))
        elif out:
            out[-1][1].append(line)
    return out


def rename_name(value):
    return re.sub(r"^###\s*Requirement:\s*", "", value.strip("` ")).strip()


class Delta:
    """What one delta spec says: the names under each operation, the renames, and its other `##` sections."""

    def __init__(self, text):
        self.names = {"ADDED": [], "MODIFIED": [], "REMOVED": []}
        self.blocks = {}   # requirement name → its lines below the heading, for ADDED and MODIFIED
        self.plain = {}    # the same names → those lines without code fences
        self.changed = []  # the lines of the ADDED and MODIFIED sections
        self.renames, self.bad_renames, self.other, self.text = [], [], [], {}
        for title, lines in sections(text):
            m = DELTA_OP_RE.match(title)
            if not m:
                if title not in ("Purpose", "Requirements"):
                    self.other.append(title)
                if title != "Requirements":
                    self.text[title] = lines
                continue
            op = m.group(1).upper()
            if op == "RENAMED":
                self.read_renames(lines)
            else:
                found = requirements("\n".join(lines))
                self.names[op] += list(found)
                if op != "REMOVED":
                    self.changed += lines
                    self.blocks.update({name: lines_of(block)[1:] for name, (block, _) in found.items()})
                    self.plain.update({name: plain for name, (_, plain) in found.items()})

    def read_renames(self, lines):
        waiting = None   # (line, value) of a FROM that has no TO yet
        for line in lines:
            m = RENAME_LINE_RE.match(line)
            if not m:
                continue
            if m.group(1) == "FROM":
                if waiting:
                    self.bad_renames.append((rename_name(waiting[1]), "<new name>"))
                waiting = (line, m.group(2))
                continue
            old = waiting or ("", "")
            pair = (rename_name(old[1]), rename_name(m.group(2)))
            self.renames.append(pair)
            if not (re.match(r"^[-*] FROM: ### Requirement: [^`]+$", old[0].rstrip())
                    and re.match(r"^\s+TO: ### Requirement: [^`]+$", line.rstrip())):
                self.bad_renames.append(pair)
            waiting = None
        if waiting:
            self.bad_renames.append((rename_name(waiting[1]), "<new name>"))


def plain_text(lines):
    """Lines as compared between a delta and a main spec: without trace comments, separators and blank lines."""
    text = TRACE_RE.sub("", "\n".join(lines))
    return [x.rstrip() for x in lines_of(text) if x.strip() and not THEMATIC_RE.match(x)]


def holds(main, lines):
    """Are lines, compared as plain_text, one run of consecutive lines of main?"""
    main, want = plain_text(main), plain_text(lines)
    return any(main[i:i + len(want)] == want for i in range(len(main) - len(want) + 1))


def deltas_in(directory):
    """[(capability, path, Delta)] of the delta specs below a change's specs/ directory."""
    out, specs = [], os.path.join(directory, "specs")
    for cap in sorted(os.listdir(specs)) if os.path.isdir(specs) else []:
        path = os.path.join(specs, cap, "spec.md")
        if os.path.isfile(path):
            with open(path, encoding="utf-8") as fh:
                out.append((cap, path, Delta(fh.read())))
    return out


def example_faults(delta, main):
    """What the link check would report about the Examples of a delta whatever tests there are (#657). It runs after the
    archive, when a correction costs a change of its own."""
    # A requirement of the main spec keeps its Examples unless the delta replaces or removes its text. A rename alone
    # keeps the text under the new name, so its Examples still count (PR #853 review).
    replaced = set(delta.plain) | set(delta.names["REMOVED"])
    gone = replaced | {old for old, new in delta.renames if old in replaced or new in replaced}
    out = []
    titles = [t for name, (_, plain) in requirements(main or "").items() if name not in gone for t in examples(plain)]
    titles += [t for plain in delta.plain.values() for t in examples(plain)]
    for name, plain in delta.plain.items():
        exs = examples(plain)
        under = ""
        for x in plain:   # the line under the requirement itself may say what part no test covers; that is no fault
            if re.match(r"^#{1,6} ", x):
                m = EXAMPLE_RE.match(x)
                under = m.group(1).strip() if m else ""
            elif under and NO_CHECK_RE.match(x):
                out.append(f"the Example `{under}` of the requirement `{name}` has a `No executable check:` line, which does "
                           "not exempt an Example: give it a marked test, or write the requirement without any "
                           "`##### Example:` and with the line. A line about a part that no test covers goes above the "
                           "first `#### Scenario:`")
        if "" in exs:
            out.append(f"an Example of the requirement `{name}` has no title")
        out += [f"the Example title `{t}` of the requirement `{name}` is used more than once in this capability: give each "
                "its own" for t in dict.fromkeys(exs) if t and titles.count(t) > 1]
    return out


def cmd_delta_check(argv):
    a = parse(argv, {"--cwd", "--change"}, ["--cwd", "--change"])
    name = a["--change"]
    if not NAME_RE.match(name):
        raise Usage("--change is not a change name")
    try:
        top = repo_top(a["--cwd"])
        where = os.path.join(top, spec_dir_worktree(top), "changes", name)
        if not os.path.isdir(where):
            raise Fail(f"the change {name} is not in the working tree (unpark it first)")
        fix, hint = [], ""
        for cap, path, delta in deltas_in(where):
            main = bytes_of(os.path.join(top, spec_dir_worktree(top), "specs", cap, "spec.md"))
            now = None if main is None else dict(sections(main.decode("utf-8")))
            if delta.renames:
                hint = " (a requirement that the same delta renames: Spectra 3.0.0 wants its old name under MODIFIED, 3.1.0 the new one)"
            shown = os.path.relpath(path, top)
            fix += [{"file": shown, "what": x} for x in example_faults(delta, None if main is None else main.decode("utf-8"))]
            put = "put its text under the requirement it belongs to"
            fix += [{"file": shown, "what": f"the archive drops the section `## {t}` without saying so: "
                     + (f"put its text under `## Purpose` as `### {t}`, or under the requirement it belongs to"
                        if now is None else put)} for t in delta.other]
            if now is not None and "Purpose" in delta.text and not holds(now.get("Purpose", []), delta.text["Purpose"]):
                fix.append({"file": shown, "what": "the archive keeps the Purpose that the main spec has and drops this "
                            f"one without saying so: {put}, and leave `## Purpose` out of the delta"})
            fix += [{"file": shown, "what": "the archive does not apply this rename: write it as two lines, without "
                     f"backticks: `- FROM: ### Requirement: {old}` and below it, indented by two spaces, "
                     f"`TO: ### Requirement: {new}`"} for old, new in delta.bad_renames]
        exe = shutil.which("spectra") or shutil.which("spxa")
        if exe is None:
            raise Fail("Spectra's command (spectra or spxa) is not on PATH")
        try:
            p = subprocess.run([exe, "validate", name], cwd=top, capture_output=True, timeout=120)
        except subprocess.SubprocessError as exc:
            raise Fail(f"`spectra validate {name}` could not be run: {exc}")
        said = [x.strip().replace(top + os.sep, "") for x in (p.stdout + p.stderr).decode("utf-8", "replace").splitlines() if x.strip()]
        fix += [{"file": "", "what": x + hint} for x in said if NOT_APPLIED_RE.search(x)]
        if p.returncode != 0:
            fix.append({"file": "", "what": "`spectra validate` fails: " + " ".join(said)[:400]})
        return emit({"status": "fix" if fix else "ok", "fix": fix}, 1 if fix else 0)
    except (Fail, OSError, UnicodeDecodeError) as exc:
        return emit({"status": "error", "fix": [], "reason": str(exc)}, 2)


def spec_mismatches(cap, delta, main, head):
    """Where the main spec of a capability (None: no file) differs from what the delta said. head: its text at HEAD.
    Text is compared, not only titles."""
    now, before = dict(sections(main or "")), dict(sections(head or ""))
    have = requirements(main or "")
    out = [f"{cap}: the text of the section `## {t}` of the change is not in the main spec"
           for t, lines in delta.text.items() if t not in now or not holds(now[t], lines)]
    out += [f"{cap}: the section `## {t}` was in the main spec and is gone or has lost text" for t, lines in before.items()
            if t != "Requirements" and t not in delta.text and (t not in now or not holds(now[t], lines))]
    new_of = dict(delta.renames)
    for old, new in delta.renames:
        if new not in have or (old in have and old not in delta.names["ADDED"]):
            out.append(f"{cap}: the requirement `{old}` was not renamed to `{new}`")
    for op in ("ADDED", "MODIFIED"):
        for n in delta.names[op]:
            name = n if n in have else new_of.get(n)
            if name not in have:
                out.append(f"{cap}: the requirement `{n}` ({op}) is not in the main spec")
            elif plain_text(lines_of(have[name][0])[1:]) != plain_text(delta.blocks[n]):
                out.append(f"{cap}: the requirement `{name}` ({op}) does not have the text of the change")
    out += [f"{cap}: the requirement `{n}` (REMOVED) is still in the main spec"
            for n in delta.names["REMOVED"] if n in have and n not in delta.names["ADDED"]]
    if fence_after(main or "") is not None:   # a trace block at its end would stand in the fence (#913)
        out.append(f"{cap}: a code fence in the main spec never closes")
    return out


def unread(text, name):
    """{requirement: how many of its lines outside trace blocks begin or end one, or say that it is one of this change}"""
    left = requirements(TRACE_RE.sub("", text), whole=True)
    return {n: sum(x in ("<!-- @trace", f"source: {name}") or x.startswith("-->") for x in lines_of(block))
            for n, (block, _) in left.items()}


def broken_traces(cap, name, delta, main, head):
    """The requirements of the change that hold more such lines than the text they had before the archive: there the name of
    a file broke a trace block, and the names in it would stay without a word. Spectra writes its lines without `\\r`."""
    now, said = unread(main, name), unread("\n".join(delta.changed), name)
    was = unread(head if "\r\n" in main else head.replace("\r\n", "\n"), name)
    new_of, before = dict(delta.renames), {new: was.get(old, 0) for old, new in delta.renames}
    before.update({n if n in now else new_of.get(n): count for n, count in said.items()})
    return [f"{cap}: the requirement `{n}` holds lines of a trace block that cannot be read as one (the name of a file in it "
            "can be the reason)" for n, count in before.items() if now.get(n, 0) > count]


def default_ref(top):
    """The remote's default branch as this clone last saw it, or "" (no remote, or none of the three names)."""
    for ref in ("refs/remotes/origin/HEAD", "refs/remotes/origin/main", "refs/remotes/origin/master"):
        if git(top, "rev-parse", "--verify", "--quiet", ref + "^{commit}", check=False).returncode == 0:
            return ref
    return ""


def issue_files(top, n):
    """The files changed by the commits of this work that name issue n, or None when no commit names it.

    Only commits that are not on the remote's default branch are read: where issues and code live in two
    repositories, an old commit of the code repository can name its own issue n. When some commit names the issue
    with its repository (`<owner>/<repo>#<n>`), a bare `#<n>` does not count."""
    path, _ = find_config(main_tree(top) or top)
    data = config_of(path) if path else {}
    ref = default_ref(top)
    log = git(top, "log", "--no-show-signature", "--encoding=UTF-8", "-z", "--format=%H%n%B", "HEAD",
              *(["^" + ref] if ref else []), "--")
    records = [rec.partition("\n")[::2] for rec in log.stdout.decode("utf-8", "replace").split("\x00") if rec]
    ids = []
    gh = data.get("github_repo")
    if isinstance(gh, str) and gh:
        full = re.compile(r"(?<![A-Za-z0-9_./-])%s#%s(?![0-9])" % (re.escape(gh), n), re.IGNORECASE)
        ids = [i for i, body in records if full.search(body)]
    names = names_issue(data, n)
    ids = ids or [i for i, body in records if names.search(body)]
    if not all(HEX_ID_RE.match(i) for i in ids):
        raise Fail("git log printed a line that is not a commit id")
    files = set()
    for i in ids:
        out = git(top, "diff-tree", "--root", "--no-commit-id", "--no-renames", "--name-only", "-r", "-z", i).stdout
        files.update(os.fsdecode(x) for x in out.split(b"\0") if x)
    return files if ids else None


def retrace(text, name, mine, tracked, files):
    """The text with this change's trace blocks naming only files of the issue, and the paths taken out. files: what a
    block lists when none of its paths is left."""
    dropped = set()

    def one(m):
        lines = m.group(1).split("\n")[:-1]
        if f"source: {name}" not in lines:
            return m.group(0)
        paths = [l[4:] for l in lines if l.startswith("  - ")]
        out = [p for p in paths if p not in (tracked if mine is None else mine)]
        if paths and not out:
            return m.group(0)
        dropped.update(out)
        kept = [l for l in lines if not (l.startswith("  - ") and l[4:] in out)]
        if len(out) == len(paths):   # nothing is left: name the files the issue did change
            kept = [l for l in kept if l not in ("code:", "tests:")] + ["code:"] + [f"  - {p}" for p in files]
        kept = [l for i, l in enumerate(kept) if l not in ("code:", "tests:") or kept[i + 1:i + 2] and kept[i + 1].startswith("  - ")]
        return "<!-- @trace\n" + "\n".join(kept) + "\n-->"
    return TRACE_RE.sub(one, text), dropped


NOT_LISTED_RE = re.compile("--!?>|[\n\r\ud800-\udfff]")   # a path that would end the comment or its line, or is not UTF-8


def trace_blocks(text, shown=False):
    """[(the `source:` line, or the whole block when it has none, the block)] of the trace blocks of a text that stand
    outside code fences (shown: also of those inside), in their order."""
    found, fence, at = [], None, 0
    for m in TRACE_RE.finditer(text):
        fence, at = fence_after(text[at:m.start()], fence), m.start()
        if fence is None or shown:
            found.append(m.group(0))
    return [(next((l for l in b.split("\n") if l.startswith("source: ")), b), b) for b in found]


def put_traces(text, blocks):
    """The text with blocks ({requirement: ([trace block], the block of this change or "")}) put in: in front of the block
    of this change when the requirement has one, else behind its last line. Every other byte stays."""
    parts = re.split(r"(\r\n|\r|\n)", text)
    lines, ends = parts[::2], parts[1::2] + [""]
    at, name, fence = {}, None, None   # requirement → (a line of it, whether the blocks go in front of that line)
    for i, line in enumerate(lines):
        inside_before = fence is not None
        fence, delimiter = fence_step(line, fence)
        fenced = inside_before or delimiter
        m = None if fenced else REQ_RE.match(line)
        if m or not fenced and H2_RE.match(line):   # as far as requirements(whole=True) reads it
            name = m.group(1) if m and m.group(1) not in at else None   # of two with one name the first counts
        if name not in blocks or at.get(name, (0, False))[1]:
            continue
        mine = blocks[name][1]
        if mine and not fenced and "\n".join(lines[i:i + mine.count("\n") + 1]).startswith(mine):
            at[name] = (i, True)
        elif line.strip() and not THEMATIC_RE.match(line):
            at[name] = (i, False)
    for name, (new, _) in blocks.items():
        i, in_front = at[name]
        lines[i] = "\n\n\n".join(new + [lines[i]] if in_front else [lines[i]] + new)
    return "".join(a + b for a, b in zip(lines, ends))


def settle_traces(text, head, delta, name, day, files):
    """(the text, the requirements that got a trace block, the added or modified ones without a file in theirs and the
    `source:` lines of blocks that are lost).

    A modified or renamed requirement gets back the blocks that earlier changes left at HEAD (#913); an added one is new,
    also under a name that was used before. An added or modified one gets a block of this change that lists files, when the
    archive wrote none (#915): Spectra writes none when the work was committed before."""
    now, before, source = requirements(text, whole=True), requirements(head, whole=True), f"source: {name}"
    new_of, old_of = dict(delta.renames), {new: old for old, new in delta.renames}
    own = "\n".join(["<!-- @trace", source, f"updated: {day}", "code:"] + [f"  - {p}" for p in files] + ["-->"])
    changed = [n if n in now else new_of[n] for op in ("ADDED", "MODIFIED") for n in delta.names[op]]
    written, missing = {}, []
    for n in dict.fromkeys(changed + list(old_of)):
        was, has, new = old_of.get(n, n), trace_blocks(now[n][0]), []
        if n not in delta.names["ADDED"] and was in before:
            new = [b for s, b in trace_blocks(before[was][0]) if s != source and s not in dict(has)]
        mine = [b for s, b in has if s == source]
        if n in changed and files and not mine:
            new.append(own)
        elif n in changed and not files and not any("\n  - " in b for b in mine):
            missing.append(n)
        if new:
            written[n] = new, next(iter(mine), "")
    text = put_traces(text, written)
    if fence_after(head) is not None:   # behind it a block cannot be told from one that is only shown: say what is gone
        every = "\n".join(lines_of(text))
        missing += [s for s, b in trace_blocks("\n".join(lines_of(head)), shown=True) if s != source and b not in every]
    return text, list(written), missing


VECTOR_LINE_RE = re.compile(rb"\.vector-search\.db\*\s*$")


def put_back_ignore_lines(top):
    """Spectra's archive takes its own `<dir>/.vector-search.db*` line out of .gitignore (#789). Put the file back when that
    is all that changed since HEAD; anything else in it is somebody's work."""
    path = os.path.join(top, ".gitignore")
    at_head, now = git(top, "show", "HEAD:.gitignore", check=False), bytes_of(path)
    if at_head.returncode != 0 or now is None or os.path.islink(path) or now == at_head.stdout:
        return []
    lines = at_head.stdout.split(b"\n")
    kept = [x for x in lines if not VECTOR_LINE_RE.search(x)]
    # only when Spectra's line was there and is the one taken out (PR #853 review)
    if len(kept) == len(lines) or b"\n".join(kept).rstrip(b"\n") != now.rstrip(b"\n"):
        return []
    with open(path, "wb") as fh:
        fh.write(at_head.stdout)
    return [".gitignore"]


def archive_paths(top, sd, name, hit, caps):
    """(paths of this archive that git reports, as the pathspecs to commit; every other path git reports)."""
    dirty = dirty_paths(top)
    own = [f"{sd}/changes/{name}", f"{sd}/changes/archive/{hit}", f"{sd}/specs/.gitkeep"] + [f"{sd}/specs/{c}" for c in caps]
    inside = {p: [x for x in dirty if x == p or x.startswith(p + "/")] for p in own}
    return sorted(p for p, xs in inside.items() if xs), sorted(dirty - {x for xs in inside.values() for x in xs})


def cmd_archive_settle(argv):
    a = parse(argv, {"--cwd", "--change", "--issue"}, ["--cwd", "--change", "--issue"])
    name = a["--change"]
    if not NAME_RE.match(name):
        raise Usage("--change is not a change name")
    if not ISSUE_RE.match(a["--issue"]):
        raise Usage("--issue is not an issue number (a decimal number without a leading zero)")
    try:
        top = repo_top(a["--cwd"])
        sd = spec_dir_worktree(top)
        archive = os.path.join(top, sd, "changes", "archive")
        hits = [d for d in (os.listdir(archive) if os.path.isdir(archive) else []) if re.match(ARCHIVE_DIR_RE % re.escape(name), d)]
        if len(hits) != 1 or os.path.lexists(os.path.join(top, sd, "changes", name)):
            raise Fail(f"{name} is not archived in this working tree ({len(hits)} archive directories)")
        mismatch, mains, caps = [], [], []
        for cap, _, delta in deltas_in(os.path.join(archive, hits[0])):
            rel = f"{sd}/specs/{cap}/spec.md"
            caps.append(cap)
            raw = bytes_of(os.path.join(top, rel))
            main = None if raw is None else raw.decode("utf-8")
            at_head = git(top, "show", f"HEAD:{rel}", check=False)
            head = at_head.stdout.decode("utf-8", "replace") if at_head.returncode == 0 else ""
            mismatch += spec_mismatches(cap, delta, main, head) + broken_traces(cap, name, delta, main or "", head)
            if main is not None:
                mains.append((rel, cap, main, delta, head))
        if mismatch:
            return emit({"status": "mismatch", "mismatch": mismatch}, 1)
        mine = issue_files(top, a["--issue"])
        tracked = {os.fsdecode(x) for x in git(top, "ls-files", "-z").stdout.split(b"\0") if x}
        files = [p for p in sorted((mine or set()) & tracked) if not p.startswith(sd + "/") and not NOT_LISTED_RE.search(p)]
        removed, untraced, written, missing = [], set(), [], []
        for rel, cap, main, delta, head in mains:
            full = os.path.join(top, rel)
            if delta.names["REMOVED"] and not requirements(main):
                os.unlink(full)
                if not os.listdir(os.path.dirname(full)):
                    os.rmdir(os.path.dirname(full))
                removed.append(rel)
                specs = os.path.join(top, sd, "specs")
                if not os.listdir(specs):   # git keeps no empty directory, and `links` reads a missing one as an error
                    with open(os.path.join(specs, ".gitkeep"), "wb"):
                        pass
                continue
            text, dropped = retrace(main, name, mine, tracked, files)
            text, got, without = settle_traces(text, head, delta, name, hits[0][:10], files)
            written += [f"{cap} / {n}" for n in got]
            missing += [f"{cap} / {n}" for n in without]
            if head.endswith("\n") and not text.endswith("\n"):   # Spectra drops the one at the end (#789)
                text += "\n"
            if text != main:
                data = text.encode("utf-8")   # before the file is opened: a failure leaves the spec as it is
                with open(full, "wb") as fh:
                    fh.write(data)
                untraced |= dropped
        restored = put_back_ignore_lines(top)
        paths, outside = archive_paths(top, sd, name, hits[0], caps)
        return emit({"status": "ok", "removed": removed, "untraced": sorted(untraced), "trace_written": written,
                     "trace_missing": missing, "restored": restored, "commit": paths, "outside": outside}, 0)
    except (Fail, OSError, UnicodeDecodeError) as exc:
        return emit({"status": "error", "reason": str(exc)}, 2)


# ── archive-ref / link-base (#547) ──────────────────────────────────────────

CONFIG_NAMES = (os.path.join(".claude", ".idd", "local.json"), os.path.join(".claude", "issue-driven-dev.local.json"))
ISSUE_REF_RE = r"(?<![A-Za-z0-9_/-])#%s(?![0-9])"   # references/pr-issue-matching.md: same guards on both sides
HEX_ID_RE = re.compile(r"^[0-9a-f]{40}([0-9a-f]{24})?$")


ISSUE_RE = re.compile(r"^[1-9][0-9]*$")
TASK_RE = re.compile(r"^\s*[-*] \[[ xX~]\]\s+(\S.*?)\s*$")


def spectra_list(cwd, parked):
    """The names in Spectra's active or parked change list, as run in `cwd`; Fail on anything else."""
    exe = shutil.which("spectra") or shutil.which("spxa")
    if exe is None:
        raise Fail("Spectra's command (spectra or spxa) is not on PATH")
    args, key = (["list", "--parked", "--json"], "parked") if parked else (["list", "--json"], "changes")
    try:
        got = subprocess.run([exe, *args], cwd=cwd, capture_output=True, timeout=120)
    except (OSError, subprocess.SubprocessError) as exc:
        raise Fail(f"`spectra {' '.join(args)}` could not be run: {exc}")
    if got.returncode != 0:
        raise Fail(f"`spectra {' '.join(args)}` failed (exit {got.returncode})")
    try:
        data = json.loads(got.stdout.decode("utf-8"))
    except ValueError:
        raise Fail(f"`spectra {' '.join(args)}` did not print JSON")
    items = data.get(key) if isinstance(data, dict) else None
    if not isinstance(items, list) or not all(isinstance(i, dict) and isinstance(i.get("name"), str) for i in items):
        raise Fail(f"`spectra {' '.join(args)}` printed JSON without a `{key}` array of named changes")
    return [i["name"] for i in items]


def cmd_open_change(argv):
    a = parse(argv, {"--cwd", "--issue"}, ["--cwd", "--issue"])
    try:
        if not ISSUE_RE.match(a["--issue"]):
            raise Fail("--issue is not an issue number (a decimal number without a leading zero)")
        if not os.path.isdir(a["--cwd"]):
            raise Fail(f"{a['--cwd']} is not a directory")
        prefix = f"idd-{a['--issue']}-"
        active, parked = spectra_list(a["--cwd"], False), spectra_list(a["--cwd"], True)
    except Fail as exc:
        return emit({"status": "error", "change": "", "reason": str(exc)}, 2)
    found = [(n, False) for n in active if n.startswith(prefix)] + [(n, True) for n in parked if n.startswith(prefix)]
    if len(found) > 1:   # #496: which one the run goes on with is not guessed
        return emit({"status": "error", "change": "", "reason": f"issue {a['--issue']} has {len(found)} open changes ("
                     + ", ".join(n + (" parked" if p else "") for n, p in found) + "): archive or remove all but one"}, 2)
    if found:
        return emit({"status": "open", "change": found[0][0], "parked": found[0][1]}, 0)
    return emit({"status": "none", "change": ""}, 0)


def cmd_tasks(argv):
    a = parse(argv, {"--cwd", "--change"}, ["--cwd", "--change"])
    name = a["--change"]
    if not NAME_RE.match(name):
        raise Usage("--change is not a change name")
    try:
        top = repo_top(a["--cwd"])
        unparked = False
        if name in spectra_list(top, True):
            exe = shutil.which("spectra") or shutil.which("spxa")
            try:
                got = subprocess.run([exe, "unpark", name], cwd=top, capture_output=True, timeout=120)
            except (OSError, subprocess.SubprocessError) as exc:
                raise Fail(f"`spectra unpark {name}` could not be run: {exc}")
            if got.returncode != 0:
                raise Fail(f"`spectra unpark {name}` failed (exit {got.returncode}); the change is still parked")
            unparked = True
        path = os.path.join(top, spec_dir_worktree(top), "changes", name, "tasks.md")
        if os.path.islink(path) or not os.path.isfile(path):
            raise Fail(f"the change {name} has no tasks.md in the working tree (it is neither there nor parked)")
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                lines = fh.read().splitlines()
        except OSError as exc:
            raise Fail(f"cannot read tasks.md of {name}: {exc.strerror or exc}")
        tasks = [m.group(1) for m in map(TASK_RE.match, lines) if m]
        if not tasks:
            raise Fail(f"tasks.md of {name} holds no task (no `- [ ]` item)")
    except Fail as exc:
        return emit({"status": "stop", "reason": str(exc)}, 1)
    return emit({"status": "ok", "unparked": unparked, "tasks": tasks}, 0)


def find_config(start):
    """(path, directory that holds its .claude/) of the first IDD configuration walking up from start, or (None, None).
    Not scripts/find-idd-config.sh: the entry lies in the issue repository's configuration, so this walk crosses
    repositories on purpose (#830, config-protocol `spec_archive`). Below / only, the new file before the legacy one at each level, stop after HOME."""
    home = os.path.realpath(os.path.expanduser("~"))
    d = os.path.realpath(start)
    while d != os.path.dirname(d):          # "/" itself is not read
        for name in CONFIG_NAMES:
            p = os.path.join(d, name)
            if os.path.isfile(p):
                return p, d
        if d == home:
            break
        d = os.path.dirname(d)
    return None, None


def norm_key(k):
    """The path a spec_archive key names, or None when the key cannot name one."""
    if not isinstance(k, str) or not k or k != k.strip():
        return None
    k = k.rstrip("/")
    if not k:
        return None
    return os.path.normpath(k).replace(os.sep, "/")


def first_worktree(top):
    """(path, bare) of the first entry `git worktree list --porcelain` prints: the main working tree."""
    p = git(top, "worktree", "list", "--porcelain", "-z", check=False)
    if p.returncode == 0:
        fields = p.stdout.decode("utf-8", "replace").split("\x00")
    else:                                   # git older than 2.36 has no -z
        fields = git_text(top, "worktree", "list", "--porcelain").split("\n")
    path, bare = None, False
    for f in fields:
        if not f:
            if path is not None:
                break                       # the first entry ends at its empty field
            continue
        if path is None:
            if not f.startswith("worktree "):
                raise Fail(f"git worktree list printed an entry that does not start with its path: {f[:60]!r}")
            path = f[len("worktree "):]
        elif f == "bare":
            bare = True
    if path is None:
        raise Fail("git worktree list printed no working tree")
    return path, bare


def main_tree(top):
    """The repository's main working tree, or None when git does not record it. For a linked worktree (its git dir
    is not the common one): the first entry of `git worktree list --porcelain`; a bare entry means there is none,
    and the top level is used; an entry that is the common git directory itself means git does not know where the
    main working tree is (a git directory made apart with --separate-git-dir under a name other than .git, or a
    submodule), and no key is guessed; for one named .git, git reports the directory holding it, which is then used.
    Otherwise the top level (a --separate-git-dir repository asked from its main working tree included)."""
    gd = os.path.realpath(os.path.join(top, one_line(git_text(top, "rev-parse", "--git-dir"))))
    common = os.path.realpath(os.path.join(top, one_line(git_text(top, "rev-parse", "--git-common-dir"))))
    if gd == common:
        return os.path.realpath(top)
    path, bare = first_worktree(top)
    if bare:
        return os.path.realpath(top)
    path = os.path.realpath(path)
    if path == common:
        return None
    return path


def rel_to(path, base):
    """path as seen from base, for messages: never an absolute path from this machine."""
    try:
        return os.path.relpath(path, base)
    except ValueError:
        return os.path.basename(path)


class JsonObject(dict):
    """A JSON object as parsed; `dups` holds the keys written more than once in it. The record lives on the
    parsed object, not in its data, so no key the file holds can imitate one."""
    dups = ()


def _pairs(pairs):
    """object_pairs_hook: keep the pairs as a dict, and remember each key written twice in one object."""
    d, dup = JsonObject(), []
    for k, v in pairs:
        if k in d and k not in dup:
            dup.append(k)
        d[k] = v
    d.dups = tuple(dup)
    return d


def read_config(path, shown):
    """The configuration as a dict, or (None, reason) when it cannot be read as a JSON object."""
    try:
        with open(path, "rb") as fh:
            data = json.loads(fh.read().decode("utf-8-sig"), object_pairs_hook=_pairs)
    except (OSError, UnicodeDecodeError, ValueError, RecursionError) as exc:
        return None, f"{shown} is not readable as JSON ({type(exc).__name__}); spec_archive was not read"
    if not isinstance(data, dict):
        return None, f"{shown} is not readable as a JSON object; spec_archive was not read"
    return data, ""


def remotes_of(top):
    """Names of the remotes git can use here: listed by `git remote` and given a url, a pushurl or a vcs (a remote
    helper), or a legacy remotes/<name> or branches/<name> file in the git directory. A section with none of them
    (remote.origin.prune) is no remote."""
    gd = os.path.join(top, one_line(git_text(top, "rev-parse", "--git-common-dir")))
    names = set(n for n in git_text(top, "remote").splitlines() if n)
    for d in ("remotes", "branches"):          # legacy files: newer git no longer lists them, fetch may still read them
        try:
            names.update(f for f in os.listdir(os.path.join(gd, d)) if os.path.isfile(os.path.join(gd, d, f)))
        except OSError:
            pass
    out = []
    for name in names:
        # the key being set is what counts, whatever its value: a url of " " names a directory git can fetch from
        has = any(git(top, "config", "--get-all", f"remote.{name}.{k}", check=False).returncode == 0
                  for k in ("url", "pushurl", "vcs"))
        has = has or any(os.path.isfile(os.path.join(gd, d, name)) for d in ("remotes", "branches"))
        if has:
            out.append(name)
    return sorted(out)


def archive_ref(cwd):
    """{"status": "remote", reason, has_remote} | {"status": "local", branch, ref, config, key}; raises Fail for an error.
    has_remote is false when the repository has no remote at all: callers then stop instead of fetching (git would
    read a local path named like the remote)."""
    top = repo_top(cwd)
    tree = main_tree(top)

    def remote(reason):
        return {"status": "remote", "reason": reason, "has_remote": bool(remotes_of(top))}

    if tree is None:
        return remote("this is a linked worktree whose main working tree git does not record (a repository whose "
                      "git directory was made apart with --separate-git-dir, or a submodule); no spec_archive key is "
                      "guessed: run from the main working tree")
    path, root = find_config(tree)
    if path is None:
        return remote("no IDD configuration found above the repository")
    shown = rel_to(path, tree)        # messages name the file as seen from the repository
    data, why = read_config(path, shown)
    if data is None:
        return remote(why)
    if "spec_archive" in data.dups:
        raise Fail(f"{shown} has more than one entry for spec_archive (the field is written twice)")
    if data.get("spec_archive") is None:
        return remote(f"{shown} has no spec_archive field")
    table = data["spec_archive"]
    if not isinstance(table, dict):
        raise Fail(f"spec_archive in {shown} must be an object keyed by repository path")
    rel = os.path.relpath(tree, root)
    key = norm_key(rel)
    if key is None:                   # never fall back to "." (that is another directory's entry)
        return remote(f"this repository's path {rel!r} cannot be written as a spec_archive key")
    dup = [k for k in table.dups if norm_key(k) == key]
    entries = [v for k, v in table.items() if norm_key(k) == key]
    if not entries:
        return remote(f"spec_archive in {shown} has no entry for {key}")
    if len(entries) > 1 or dup:
        raise Fail(f"spec_archive in {shown} has more than one entry for {key}")
    entry = entries[0]
    if isinstance(entry, JsonObject) and entry.dups:
        raise Fail(f"spec_archive[{key!r}] in {shown} has more than one entry for {', '.join(map(repr, entry.dups))}")
    if not isinstance(entry, dict) or entry.get("ref") != "local":
        raise Fail(f"spec_archive[{key!r}] in {shown}: only {{\"ref\": \"local\", \"branch\": \"<name>\"}} is supported")
    branch = entry.get("branch")
    if (not isinstance(branch, str) or not branch or branch.startswith("-")
            or any(ord(c) < 32 or ord(c) == 127 for c in branch)):
        raise Fail(f"spec_archive[{key!r}] in {shown} needs a branch name")
    fmt = git(top, "check-ref-format", "--branch", branch, check=False)
    if fmt.returncode != 0 or fmt.stdout.decode("utf-8", "replace").strip() != branch:
        raise Fail(f"spec_archive[{key!r}] in {shown}: {branch!r} is not a branch name")
    remotes = remotes_of(top)
    if remotes:
        raise Fail(f"spec_archive[{key!r}] in {shown} asks for the local branch, but this repository has a remote "
                   f"({', '.join(remotes)}); the local branch is accepted only for a repository without any remote")
    p = git(top, "rev-parse", "--verify", "--quiet", f"refs/heads/{branch}^{{commit}}", check=False)
    if p.returncode != 0:
        raise Fail(f"spec_archive[{key!r}] in {shown} names the branch {branch!r}, which does not exist here")
    return {"status": "local", "branch": branch, "ref": p.stdout.decode("utf-8").strip(), "config": path, "config_shown": shown, "key": key}


def cmd_archive_ref(argv):
    a = parse(argv, {"--cwd"}, ["--cwd"])
    try:
        out = archive_ref(a["--cwd"])
    except Fail as exc:
        return emit({"status": "error", "reason": str(exc)}, 2)
    return emit(out, 0)


def config_of(config_path):
    data, _ = read_config(config_path, "")
    return data or {}


def baseline_tag(top, data, n):
    at = data.get("auto_tag")
    fmt = at.get("baseline_format") if isinstance(at, dict) else None
    if isinstance(fmt, str) and "{N}" in fmt:
        name = fmt.replace("{N}", n)
        if git(top, "check-ref-format", f"refs/tags/{name}", check=False).returncode == 0:
            return name
    return f"idd-{n}-baseline"


def names_issue(data, n):
    """A regex for a commit message that names issue n: #n with the pr-issue-matching guards, or the issue
    repository's own owner/repo#n (the form a separate code repository uses)."""
    parts = [ISSUE_REF_RE % n]
    gh = data.get("github_repo")
    if isinstance(gh, str) and re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", gh):
        parts.append(r"(?<![A-Za-z0-9_./-])%s#%s(?![0-9])" % (re.escape(gh), n))
    return re.compile("|".join("(?:%s)" % x for x in parts), re.IGNORECASE)


def cmd_link_base(argv):
    a = parse(argv, {"--cwd", "--issue"}, ["--cwd", "--issue"])
    try:
        out = archive_ref(a["--cwd"])          # the configuration first: remote never reads --issue
        if out["status"] == "remote":
            return emit(out, 0)
        if not re.fullmatch(r"[1-9][0-9]*", a["--issue"]):
            raise Fail(f"the issue number must be a positive integer written in digits: {a['--issue'][:20]!r}")
        n = a["--issue"]
        top = repo_top(a["--cwd"])
        data = config_of(out["config"])
        tag = baseline_tag(top, data, n)
        head_sha = git_text(top, "rev-parse", "--verify", "HEAD^{commit}").strip()
        t = git(top, "rev-parse", "--verify", "--quiet", f"refs/tags/{tag}^{{commit}}", check=False)
        if t.returncode == 0:
            sha = t.stdout.decode("utf-8").strip()
            if sha != head_sha and git(top, "merge-base", "--is-ancestor", sha, "HEAD", check=False).returncode == 0:
                return emit({"status": "ok", "base": sha, "from": "baseline-tag", "tag": tag}, 0)
        names = names_issue(data, n)
        # -z: one NUL between commits (a commit message cannot hold NUL); no signature text; UTF-8 whatever
        # i18n.logOutputEncoding says (UTF-16 would put NULs inside every record); HEAD is a revision.
        log = git(top, "log", "--no-show-signature", "--encoding=UTF-8", "--reverse", "-z", "--format=%H %P%n%B", "HEAD", "--")
        for rec in log.stdout.decode("utf-8", "replace").split("\x00"):
            head, _, body = rec.partition("\n")
            ids = head.split()
            if not ids:
                continue
            if not all(HEX_ID_RE.match(i) for i in ids):
                raise Fail(f"git log printed a line that is not commit ids: {head[:60]!r}")
            if not names.search(body):
                continue
            # The root commit has no parent: the empty tree is the base that leaves its own files in the range (#563).
            return emit({"status": "ok", "base": ids[1] if len(ids) > 1 else empty_tree(top), "from": "first-commit"}, 0)
        raise Fail(f"no tag {tag} on the history of HEAD and no commit there names #{n}; pass the base by hand")
    except Fail as exc:
        return emit({"status": "error", "reason": str(exc)}, 2)


UNMERGED = {"DD", "AU", "UD", "UA", "DU", "AA", "UU"}   # git status codes of an unresolved merge
AUTHOR_LINE_RE = re.compile(r"^(created_by|archived_by):[ \t]*(.*?)[ \t]*<[^<>\r\n]*@[^<>\r\n]*>[ \t]*$")
LINE_END_RE = re.compile(r"(\r\n|\r|\n)$")


def scrub_author_lines(text):
    """The text with the address removed from created_by and archived_by lines, and whether anything changed."""
    out, changed = [], False
    bom = "\ufeff" if text.startswith("\ufeff") else ""
    parts = re.split(r"(\r\n|\r|\n)", text[len(bom):])   # YAML line breaks only, not str.splitlines()'s
    for i in range(0, len(parts), 2):
        body, end = parts[i], parts[i + 1] if i + 1 < len(parts) else ""
        m = AUTHOR_LINE_RE.match(body)
        if m:
            name = m.group(2)
            body = f"{m.group(1)}: {name}" if name else f"{m.group(1)}:"
            changed = True
        out.append(body + end)
    return bom + "".join(out), changed


def _no_symlinked_dirs(root, directory, top):
    """Whether every directory from root down to directory is a real directory, not a symlink.

    A directory that is missing counts as not real; any other error reading one is a Fail."""
    rel = os.path.relpath(directory, root)
    if rel == os.curdir:
        return True
    if rel == os.pardir or rel.startswith(os.pardir + os.sep):   # not "..draft", a real name
        return False
    here = root
    for part in rel.split(os.sep):
        here = os.path.join(here, part)
        try:
            if not stat.S_ISDIR(os.lstat(here).st_mode):
                return False
        except FileNotFoundError:
            return False
        except OSError as exc:
            raise Fail(f"cannot read {os.path.relpath(here, top)}: {exc.strerror or exc}")
    return True


def cmd_scrub_authors(argv):
    args = parse(argv, ("--cwd",), ("--cwd",))
    try:
        top = repo_top(args["--cwd"])
        sd = spec_dir_worktree(top)
        changes = os.path.join(top, sd, "changes")
        try:
            root = os.lstat(changes)
        except FileNotFoundError:
            return emit({"status": "ok", "cleaned": []}, 0)   # no changes/ directory: nothing to scan
        except OSError as exc:
            raise Fail(f"cannot read {sd}/changes: {exc.strerror or exc}")
        if not stat.S_ISDIR(root.st_mode):   # a symlink (or a file) at changes/ is not followed
            return emit({"status": "ok", "cleaned": []}, 0)
        p = git(top, "status", "--porcelain=v1", "-z", "--untracked-files=all", "--", f"{sd}/changes")
        entries = p.stdout.split(b"\x00")
        paths, i = [], 0
        while i < len(entries):
            rec = entries[i]
            i += 1
            if len(rec) < 4:
                continue
            xy, path = rec[:2].decode("ascii", "replace"), os.fsdecode(rec[3:])
            if "R" in xy or "C" in xy:
                i += 1   # a rename or copy carries the old path next
            if os.path.basename(path) != ".openspec.yaml":
                continue
            if xy in UNMERGED:
                raise Fail(f"{path} has a merge conflict; resolve it before scrub-authors runs")
            if "D" in xy:
                continue
            paths.append((path, xy[0] not in " ?"))   # second: the index holds a copy that differs from HEAD
        def unreadable(exc):
            raise Fail(f"cannot read {os.path.relpath(exc.filename, top) if exc.filename else 'a directory'} "
                       f"under {sd}/changes: {exc.strerror or exc}")

        for _ in os.walk(changes, onerror=unreadable):   # git status skips a directory it cannot open
            pass
        has_head = git(top, "rev-parse", "--verify", "-q", "HEAD^{commit}", check=False).returncode == 0
        # Read and check every file before rewriting any, so an error leaves them all as they were.
        plan = []
        for rel, staged in sorted(set(paths)):
            full = os.path.join(top, rel)
            if not _no_symlinked_dirs(changes, os.path.dirname(full), top):
                continue   # a symlinked directory on the way: not read, like a symlinked file
            try:
                info = os.lstat(full)
            except OSError as exc:
                raise Fail(f"cannot read {rel}: {exc.strerror or exc}")
            if not stat.S_ISREG(info.st_mode):
                continue
            try:
                with open(full, "rb") as fh:
                    raw = fh.read()
            except OSError as exc:
                raise Fail(f"cannot read {rel}: {exc.strerror or exc}")
            if has_head and git(top, "ls-tree", "-z", "HEAD", "--", rel).stdout:
                head = git(top, "show", f"HEAD:{rel}", check=False)
                if head.returncode != 0:
                    raise Fail(f"cannot read HEAD's copy of {rel}: "
                               f"{head.stderr.decode('utf-8', 'replace').strip()[:200]}")
                if head.stdout == raw:
                    continue   # the working copy matches HEAD; the requirement leaves it unchanged
            try:
                text = raw.decode("utf-8")
            except UnicodeDecodeError:
                raise Fail(f"{rel} is not UTF-8")
            new, changed = scrub_author_lines(text)
            if changed:
                plan.append((rel, full, new, staged, info.st_mode))
        cleaned = []
        for rel, full, new, staged, mode in plan:
            done = f" (already rewritten: {', '.join(cleaned)})" if cleaned else ""
            tmp = None
            try:
                fd, tmp = tempfile.mkstemp(prefix=".openspec.yaml.", dir=os.path.dirname(full))
                with os.fdopen(fd, "wb") as fh:
                    fh.write(new.encode("utf-8"))
                os.chmod(tmp, stat.S_IMODE(mode))
                os.replace(tmp, full)   # a new file: a hard link to the old one keeps the old bytes
                tmp = None
            except OSError as exc:
                raise Fail(f"cannot write {rel}: {exc.strerror or exc}{done}")
            finally:
                if tmp is not None:
                    try:
                        os.unlink(tmp)
                    except OSError:
                        pass
            if staged:   # the next commit takes the staged copy, so stage the rewritten one
                p = git(top, "add", "--", rel, check=False)
                if p.returncode != 0:
                    raise Fail(f"rewrote {rel} but could not stage it again: "
                               f"{p.stderr.decode('utf-8', 'replace').strip()[:200]}{done}")
                staged_copy = git(top, "show", f":{rel}", check=False)
                if staged_copy.returncode != 0:
                    raise Fail(f"rewrote and staged {rel} but could not read the staged copy back: "
                               f"{staged_copy.stderr.decode('utf-8', 'replace').strip()[:200]}{done}")
                try:
                    staged_text = staged_copy.stdout.decode("utf-8")
                except UnicodeDecodeError:
                    raise Fail(f"rewrote {rel}, but its staged copy is not UTF-8 (a clean filter?){done}")
                if scrub_author_lines(staged_text)[1]:
                    raise Fail(f"rewrote {rel}, but its staged copy still holds an address "
                               f"(a clean filter?){done}")
            cleaned.append(rel)
        return emit({"status": "ok", "cleaned": cleaned}, 0)
    except Fail as exc:
        return emit({"status": "error", "reason": str(exc)}, 2)


def main(argv):
    handlers = {"declared": cmd_declared, "archived": cmd_archived, "links": cmd_links, "preflight": cmd_preflight,
                "ic": cmd_ic, "plan": cmd_plan, "archive-ref": cmd_archive_ref, "link-base": cmd_link_base,
                "scrub-authors": cmd_scrub_authors, "open-change": cmd_open_change, "tasks": cmd_tasks,
                "init": cmd_init, "delta-check": cmd_delta_check, "archive-settle": cmd_archive_settle}
    if not argv or argv[0] not in handlers:
        print("spec-change: subcommand required: declared | archived | links | preflight | ic | plan | archive-ref | "
              "link-base | scrub-authors | open-change | tasks | init | "
              "delta-check | archive-settle", file=sys.stderr)
        return 64
    try:
        return handlers[argv[0]](argv[1:])
    except Usage as exc:
        print(f"spec-change {argv[0]}: {exc}", file=sys.stderr)
        return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
