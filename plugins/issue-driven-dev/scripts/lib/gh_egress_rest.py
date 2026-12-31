#!/usr/bin/env python3
"""gh_egress_rest.py — the REST transport behind scripts/gh-egress.sh (#416, capability cloud-session-runtime).

ONLY gh-egress.sh calls this, after every gate (attestation, privacy / mention / tier-floor nets,
empty-body guard) has passed. Calling it directly skips those gates — don't.

It turns the `gh issue create|comment|edit` arguments the wrapper forwards, and those of its own verbs
`edit-comment`, `pr-create` and `pr-edit`, into `gh api` REST calls. Porcelain `gh issue …` is GraphQL underneath, which Claude Code cloud
sessions block; REST works everywhere, so this is the transport in every environment (one path, no environment branch).

  create        gh api repos/R/issues -X POST --input - --jq .html_url               stdin {"title",…}
                with --intake-receipt: fixed GitHub.com writer/repo, exact payload, one full JSON POST response
  comment       gh api repos/R/issues/N/comments -X POST --input - --jq .html_url    stdin {"body"}
  edit-comment  gh api repos/R/issues/comments/ID -X PATCH --input - --jq .html_url  stdin {"body"}
  edit          the label / assignee add & remove calls (--silent), then
                gh api repos/R/issues/N -X PATCH --input - --jq .html_url            stdin {"title","body","milestone"}
                (no PATCH fields: the URL of the first read is printed)
  pr-create     gh api repos/R/pulls -X POST --input - --jq .html_url                stdin {"title","body","head","base"}
                with --draft: same POST, draft:true, validate JSON creation receipt before output
                with --draft-receipt: fixed writer/repo/refs/text, same draft POST with exact checks before and after
  pr-edit       gh api repos/R/pulls/N -X PATCH --input - --jq .html_url             stdin {"title","body"} (#832)

Every call carries `--hostname` when the host is known: from HOST/OWNER/REPO, a URL, GH_REPO or the git remote. A bare
`--repo OWNER/REPO` means gh's default host, as in `gh issue … --repo`. Without --repo, and with no GH_REPO and no
remote to read, the call is refused.

Before the first write, one GET settles the repository's present name (create: the repository; the others: the issue or
comment), because GitHub answers a write for a renamed repository with a redirect that loses it. When that read fails
or gives no address, nothing is written. `edit` refuses a pull request, as `gh issue edit` does; `comment` takes one.

An `edit` that sends a body reads the body it replaces first (#345): every heading above its first `## Current Status`
line (lib/heading_keep.py says what a heading is) must still be in the new body, otherwise nothing is written and the
exit is 18. A body that cannot be read is not replaced (gh's exit code, as for the read above). `--allow-heading-loss`
(edit and edit-comment only, a flag of this transport, never passed to gh) skips that read, for an edit that rewrites the
body on purpose. `edit-comment` is held to the same rule for the comment it replaces, with every heading of that comment
counted (#858).

A login GitHub does not assign is named in a warning on stderr; the exit code stays 0, because the issue was written.

Stdout on success: one URL line (issue URL for ordinary create / edit, comment URL for comment / edit-comment);
opt-in intake and pinned draft receipts emit compact original creation evidence instead, with no raw POST response. On failure
stdout stays empty (ordinary gh's JSON error body goes to stderr with gh's message and an optional `hint:`;
pinned receipt modes use only a generic diagnostic). An answer without the required URL or receipt is a failure.
Exit: 14 for anything this translator refuses (unsupported flag, missing title or issue, extra
positional, unknown milestone or label, a list that is not CSV, no repository, both --body and --body-file); 12 when a
body / title / body file is not UTF-8; 18 when an edit would drop a heading of the body (#345); otherwise the exit code
of the gh call that failed, or 1 when that is not between 1 and 9 (the #227 band split). The body always reaches gh through stdin (an unlinked temp file), never argv.

Matches `gh issue` where REST differs: labels must already exist (REST would silently create them); label and assignee
lists are CSV; milestones match open milestones by title, ignoring case; `edit --milestone ""` removes the
milestone; removing a label the issue does not carry is a no-op.
"""
import hashlib
import json
import os
import re
import sys
import tempfile
import urllib.parse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gh_rest  # noqa: E402  (shared REST helpers; same directory)
import heading_keep  # noqa: E402  (#345: the headings an edit would drop)

VALUE_FLAGS = {
    "create": {"--repo": "repo", "-R": "repo", "--title": "title", "-t": "title", "--body": "body", "-b": "body",
               "--body-file": "body_file", "-F": "body_file", "--label": "label", "-l": "label",
               "--assignee": "assignee", "-a": "assignee", "--milestone": "milestone", "-m": "milestone",
               "--intake-receipt": "intake_receipt"},
    "comment": {"--repo": "repo", "-R": "repo", "--body": "body", "-b": "body", "--body-file": "body_file",
                "-F": "body_file"},
    "edit": {"--repo": "repo", "-R": "repo", "--title": "title", "-t": "title", "--body": "body", "-b": "body",
             "--body-file": "body_file", "-F": "body_file", "--add-label": "add_label",
             "--remove-label": "remove_label", "--add-assignee": "add_assignee",
             "--remove-assignee": "remove_assignee", "--milestone": "milestone", "-m": "milestone"},
    "edit-comment": {"--repo": "repo", "-R": "repo", "--body-file": "body_file", "-F": "body_file"},
    "pr-create": {"--draft-receipt": "draft_receipt", "--repo": "repo", "-R": "repo", "--title": "title", "-t": "title", "--body": "body", "-b": "body",
                  "--body-file": "body_file", "-F": "body_file", "--base": "base", "-B": "base", "--head": "head",
                  "-H": "head"},
    "pr-edit": {"--repo": "repo", "-R": "repo", "--title": "title", "-t": "title", "--body": "body", "-b": "body",
                "--body-file": "body_file", "-F": "body_file"},
}
BOOL_FLAGS = {"edit": {"--remove-milestone": "remove_milestone", "--allow-heading-loss": "allow_heading_loss"},
              "edit-comment": {"--allow-heading-loss": "allow_heading_loss"},
              "pr-create": {"--draft": "draft"}}
LIST_KEYS = {"label", "assignee", "add_label", "remove_label", "add_assignee", "remove_assignee"}


class Refuse(Exception):
    def __init__(self, message, code=14):
        super().__init__(message)
        self.code = code


def csv_fields(value, flag):
    """One CSV record, as gh reads a list flag (Go's encoding/csv): `"a,b",c` is two names, spaces are kept, and a quote
    inside a bare field, or a quoted field that does not end at a comma, is an error. An empty value is no name."""
    if not value:
        return []
    fields = [m[0] for m in re.finditer(r'(?:^|(?<=,))(?:"(?:[^"]|"")*"|[^",]*)(?=,|$)', value)]
    if ",".join(fields) != value or "\n" in value or "\r" in value:
        raise Refuse(f"{flag} '{value}' is not a comma-separated list (a name with a comma or a quote goes in double "
                     f"quotes, a quote inside it is doubled)")
    names = [f[1:-1].replace('""', '"') if f.startswith('"') else f for f in fields]
    if not all(n.strip() for n in names):
        raise Refuse(f"{flag} '{value}' holds an empty name")
    return names


def parse(verb, args):
    """Return (opts, positionals). Lists are CSV like gh; scalars keep the last value."""
    values, bools = VALUE_FLAGS[verb], BOOL_FLAGS.get(verb, {})
    opts, pos, i = {}, [], 0

    def put(flag, value):
        key = values[flag]
        if key in LIST_KEYS:
            opts.setdefault(key, []).extend(csv_fields(value, flag))
        else:
            if key in {"intake_receipt", "draft_receipt"} and key in opts:
                raise Refuse(f"pass --{key.replace('_', '-')} once")
            opts[key] = value

    while i < len(args):
        tok = args[i]
        if tok in bools:
            opts[bools[tok]] = True
        elif tok in values:
            if i + 1 >= len(args):
                raise Refuse(f"{tok} needs a value")
            put(tok, args[i + 1])
            i += 1
        elif tok.startswith("--") and "=" in tok and tok.split("=", 1)[0] in values:
            flag, value = tok.split("=", 1)
            put(flag, value)
        elif tok.startswith("-") and not tok.startswith("--") and len(tok) > 2 and tok[:2] in values:
            value = tok[2:]
            put(tok[:2], value[1:] if value.startswith("=") else value)   # `-b=x` is `x`, as in gh
        elif tok.startswith("-") and tok != "-":
            raise Refuse(f"'{tok.split('=', 1)[0]}' is not supported by the REST transport for `{verb}` "
                         f"(supported: {', '.join(sorted(set(values) | set(bools)))})")
        else:
            pos.append(tok)
        i += 1
    return opts, pos


def body_of(opts):
    if "body" in opts and "body_file" in opts:
        raise Refuse("pass only one of --body or --body-file")
    if "body_file" in opts:
        try:
            with open(opts["body_file"], encoding="utf-8", newline="") as f:   # bytes as written: keep CRLF
                return f.read()
        except UnicodeDecodeError:
            raise Refuse(f"body file {opts['body_file']} is not UTF-8 text", code=12)
        except OSError as exc:
            raise Refuse(f"body file {opts['body_file']} could not be read: {exc}", code=12)
    return opts.get("body")


URL = re.compile(r"https?://[^/\s]+/([^/\s]+/[^/\s]+)/(?:issues|pull)/\S+")
# what is at a path: its address, and whether it is a pull request
WHERE = '.html_url + (if .pull_request then " pull" else "" end)'
WRITE = ["--input", "-", "--jq", ".html_url"]
ASSIGNED = "([.assignees[]?.login] | tojson)"


class Target:
    """The repository of one call of the wrapper: host, name, what to call it in messages.

    The name is settled once, before the first write (`settle`): GitHub redirects the requests for a renamed repository,
    gh follows a read, but a write arrives as a read or not at all."""

    def __init__(self, spec, n=None):
        self.n = n
        try:
            self.host, self.repo = gh_rest.split_repo(spec) if n is None else spec
        except gh_rest.UsageError as exc:
            raise Refuse(str(exc))
        if self.repo == gh_rest.PLACEHOLDER:
            raise Refuse("cannot tell which repository this is for: no --repo, no GH_REPO, and no git remote here that names "
                         "one — pass --repo [HOST/]OWNER/REPO")

    @property
    def subj(self):
        return self.repo + (f"#{self.n}" if self.n else "")

    def settle(self, tail=""):
        """Read what is at `tail`, take the repository's present name from its address; (address, is a pull request).
        Raises GhError when it cannot be read: nothing was written yet."""
        r = self.call(tail, ["--jq", WHERE])
        if r.returncode != 0:
            said = ((r.stderr or "").strip() or (r.stdout or "").strip()).split("\n")[0]
            raise gh_rest.GhError(f"could not read {self.subj}, so nothing was written: {said or f'gh exited {r.returncode}'}",
                                  gh_rest.hint_for(r.stderr or "", self.subj), r.returncode)
        url, _, kind = (r.stdout or "").strip().partition(" ")
        m = re.fullmatch(r"https?://[^/\s]+/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)(/\S*)?", url)
        if not m or (tail and not m[2]):
            raise gh_rest.GhError(f"GitHub gave no address for {self.subj}, so nothing was written: check it before you send "
                                  f"it again")
        if m[1].lower() != self.repo.lower():
            if self.n and (m[2] or "").split("/")[-1] != str(self.n):   # transferred: there the number is another issue's
                raise Refuse(f"{self.subj} was moved to {url}; name it there")
            print(f"gh-egress: {self.repo} is now {m[1]}; sending there", file=sys.stderr)
            self.repo = m[1]
        return url, kind == "pull"

    def call(self, tail, args, payload=None, *, strict=False):
        """gh api repos/R<tail> with payload on stdin (an unlinked temp file)."""
        stdin = None
        try:
            if payload is not None:
                stdin = tempfile.TemporaryFile(mode="w+", encoding="utf-8")
                json.dump(payload, stdin, ensure_ascii=False)
                stdin.seek(0)
            kwargs = {"strict": True} if strict else {}
            return gh_rest.run_gh(["api", f"repos/{self.repo}{tail}"] + args
                                  + (["--hostname", self.host] if self.host else []), stdin, **kwargs)
        except OSError as exc:
            raise gh_rest.GhError(str(exc))
        finally:
            if stdin:
                stdin.close()

    def run(self, tail, args, payload=None, quiet=False, label=None, assignees=()):
        """One request. Returns the exit code.

        Success: the URL GitHub answered with is printed (unless quiet). Failure: stdout stays empty — `gh api` prints the
        JSON error body to stdout, which a `URL=$(…)` caller would otherwise capture as a URL — and gh's stderr, that JSON
        body and a `hint:` line go to stderr. label: the label a DELETE takes off; that the issue does not carry it is fine.
        assignees: who was asked for; the last line of the answer lists who is assigned."""
        r = self.call(tail, args, payload)
        if r.returncode == 0:
            lines = (r.stdout or "").strip().split("\n")
            if assignees:
                warn_unassigned(assignees, lines[-1], self.subj)
            if quiet:
                return 0
            m = URL.fullmatch(lines[0])
            if not m or m[1].lower() != self.repo.lower():
                print(f"✗ gh-egress: GitHub's answer for {self.subj} does not show that this was written (no URL of it). Look "
                      f"at {self.subj} before you send it again: it may have been.", file=sys.stderr)
                return 1
            print(lines[0])
            return 0
        said = (r.stderr or "") + (r.stdout or "")
        if label is not None and "HTTP 404" in (r.stderr or "") and "Label does not exist" in said:
            print(f"gh-egress: label '{label}' is not on {self.subj} — nothing to remove", file=sys.stderr)
            return 0
        sys.stderr.write(r.stderr or "")
        if (r.stdout or "").strip():
            print(r.stdout.strip(), file=sys.stderr)
        hint = gh_rest.hint_for(r.stderr or "", self.subj)
        if hint:
            print(hint, file=sys.stderr)
        return own_code(r.returncode)


def warn_unassigned(asked, answer, subj):
    """GitHub leaves out a login it cannot assign and says nothing. The issue is written, so this only warns."""
    try:
        have = {str(login).lower() for login in json.loads(answer)}
    except (ValueError, TypeError):
        print(f"⚠ gh-egress: could not tell whether {', '.join(asked)} was assigned to {subj}", file=sys.stderr)
        return
    missing = [a for a in asked if a.lower() not in have]
    if missing:
        print(f"⚠ gh-egress: GitHub did not assign {', '.join(missing)} on {subj} (not a login that can be assigned there)",
              file=sys.stderr)


def own_code(code):
    """gh's exit code, or 1 when it is not below the wrapper's band (a killed gh is negative here)."""
    return code if 0 < code < 10 else 1


def lookup_milestone(title, host, repo):
    """gh semantics: an OPEN milestone whose title matches, ignoring case."""
    items = gh_rest.pages(f"repos/{repo}/milestones", "state=open", host, "milestone lookup", repo)
    for m in items:
        if isinstance(m, dict) and isinstance(m.get("title"), str) and m["title"].lower() == title.lower():
            return m.get("number")
    raise Refuse(f"no open milestone titled '{title}' in {gh_rest.subject(repo)}")


def check_labels(names, host, repo):
    """gh refuses a label that does not exist; REST would silently create it. Refuse before writing."""
    for name in dict.fromkeys(names):
        if name in (".", ".."):   # a path segment, not a label
            raise Refuse(f"label name '{name}' cannot be addressed through a REST path")
        try:
            gh_rest.api(f"repos/{repo}/labels/{urllib.parse.quote(name, safe='')}", host, f"label lookup '{name}'",
                        gh_rest.subject(repo))
        except gh_rest.GhError as exc:
            if "HTTP 404" in str(exc):
                raise Refuse(f"label '{name}' not found in {gh_rest.subject(repo)} (create it first — gh issue refuses "
                             f"unknown labels too — or, if the repository itself is not reachable, check --repo)")
            raise


def resolve_assignees(names, host, cache):
    out = []
    for n in names:
        if n == "@me":
            if "me" not in cache:
                user = gh_rest.api("user", host, "assignee lookup (@me)", "the current user")
                cache["me"] = user.get("login") if isinstance(user, dict) else None
                if not cache["me"]:
                    raise gh_rest.GhError("assignee lookup (@me) returned no login")
            out.append(cache["me"])
        else:
            out.append(n)
    return out


def issue_target(pos, opts, verb):
    if len(pos) != 1:
        raise Refuse(f"`{verb}` needs exactly one issue (number or URL); got {len(pos)}: {' '.join(pos) or '(none)'}")
    try:
        host, repo, n = gh_rest.parse_issue_ref(pos[0], opts.get("repo"))
    except gh_rest.UsageError as exc:
        raise Refuse(str(exc))
    return Target((host, repo), n)


def exact_json(raw):
    """Parse the original strictly decoded JSON receipt, rejecting ambiguous keys."""
    def unique_object(pairs):
        row = {}
        for key, value in pairs:
            if key in row:
                raise ValueError("duplicate receipt key")
            row[key] = value
        return row
    return json.loads(raw, object_pairs_hook=unique_object)


def exact_github_read(path):
    result = gh_rest.run_gh(["api", path, "--hostname", "github.com"], strict=True)
    if result.returncode:
        raise ValueError("remote read unavailable")
    return exact_json(result.stdout)


def create_intake_receipt(opts, body):
    """Native fixed-user, exact-payload receipt from the actual gated POST.

    The caller must already have canonical approval and the winning durable
    reservation. This transport is not the approval, journal or a retry API.
    It never infers authorization from a digest or from a successful read.
    """
    if set(opts) - {"repo", "title", "body", "body_file", "intake_receipt"}:
        raise Refuse("intake receipt supports only title and body, not metadata changes")
    spec = opts.get("repo", "")
    if not re.fullmatch(r"(?:github\.com/)?[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", spec):
        raise Refuse("intake receipt requires an explicit GitHub.com repository")
    try:
        host, repo = gh_rest.split_repo(spec)
    except gh_rest.UsageError:
        raise Refuse("invalid intake repository")
    if host not in (None, "github.com"):
        raise Refuse("intake receipt requires GitHub.com")
    to = Target("github.com/" + repo)
    pin = re.fullmatch(r"([1-9][0-9]{0,18}):([1-9][0-9]{0,18}):([0-9a-f]{64}):([0-9a-f]{64})",
                       opts["intake_receipt"])
    if not pin:
        raise Refuse("invalid intake receipt binding")
    repo_id, actor_id = map(int, pin.groups()[:2])
    req, digest = pin.groups()[2:]

    def positive_id(value):
        return type(value) is int and 0 < value <= 2**63 - 1

    title = opts["title"]
    marker = f"<!-- idd:online-intake={req} -->"
    actual = hashlib.sha256(title.encode("utf-8") + b"\0" + body.encode("utf-8")).hexdigest()
    if (not positive_id(repo_id) or not positive_id(actor_id) or digest != actual
            or "\0" in title or "\0" in body
            or body.count(marker) != 1 or marker not in body.splitlines()):
        raise Refuse("intake identity or exact approved title/body does not match")
    web = f"https://github.com/{repo}"
    api = f"https://api.github.com/repos/{repo}"

    def identity_matches():
        actor = exact_github_read("user")
        details = exact_github_read(f"repos/{repo}")
        return (isinstance(actor, dict) and isinstance(details, dict)
                and positive_id(actor.get("id")) and actor["id"] == actor_id
                and positive_id(details.get("id")) and details["id"] == repo_id
                and isinstance(details.get("full_name"), str) and details["full_name"].lower() == repo.lower()
                and isinstance(details.get("html_url"), str) and details["html_url"].lower() == web.lower())

    try:
        if not identity_matches():
            raise Refuse("intake writer or repository identity changed; no POST sent")
    except (gh_rest.GhError, ValueError, TypeError, OSError, RecursionError):
        raise Refuse("intake writer or repository identity unavailable; no POST sent")

    # The full positive response is the creation evidence. Never scrape a
    # URL, replace the original payload with the current mutable body, or
    # issue a second POST after an uncertain response.
    try:
        r = to.call("/issues", ["-X", "POST", "--input", "-"], {"title": title, "body": body}, strict=True)
        if r.returncode == 0:
            receipt = exact_json(r.stdout)
            number, issue_id, user = receipt["number"], receipt["id"], receipt["user"]
            url = receipt["html_url"]
            if (positive_id(number) and positive_id(issue_id)
                    and isinstance(user, dict) and positive_id(user.get("id")) and user["id"] == actor_id
                    and "pull_request" not in receipt and receipt["state"] == "open"
                    and receipt["title"] == title and receipt["body"] == body
                    and isinstance(url, str) and url.lower() == f"{web}/issues/{number}".lower()
                    and isinstance(receipt["repository_url"], str) and receipt["repository_url"].lower() == api.lower()
                    and identity_matches()):
                print(json.dumps({"schema_version": 1, "status": "created", "repo": repo,
                                  "request_id": req, "payload_sha256": digest, "issue": number,
                                  "issue_state": "open", "native_identity": {"repo_id": repo_id,
                                  "writer_id": actor_id, "issue_id": issue_id}, "url": url}, sort_keys=True))
                return 0
    except (ValueError, TypeError, KeyError, AttributeError, OSError, RecursionError, gh_rest.GhError):
        pass
    # No raw response or diagnostic, which could repeat the issue text or
    # credentials. The winning journal remains outcome-unknown.
    print("✗ gh-egress: intake POST outcome not confirmed; readback required. No replay.", file=sys.stderr)
    return 1


def create(opts, pos):
    if pos:
        raise Refuse(f"`create` takes no positional arguments; got: {' '.join(pos)}")
    if not opts.get("title"):
        raise Refuse("`create` needs --title (the REST API requires a title)")
    to = None if "intake_receipt" in opts else Target(opts.get("repo"))
    body = body_of(opts)
    if body is None:   # non-interactive `gh issue create` refuses a missing body; it catches a body lost upstream
        raise Refuse("`create` needs --body or --body-file (gh issue create refuses without one when not interactive)")
    if "intake_receipt" in opts:
        return create_intake_receipt(opts, body)
    to.settle()
    payload = {"title": opts["title"], "body": body}
    if opts.get("label"):
        check_labels(opts["label"], to.host, to.repo)
        payload["labels"] = opts["label"]
    if opts.get("assignee"):
        payload["assignees"] = resolve_assignees(opts["assignee"], to.host, {})
    if opts.get("milestone"):
        payload["milestone"] = lookup_milestone(opts["milestone"], to.host, to.repo)
    if payload.get("assignees"):
        return to.run("/issues", ["-X", "POST", "--input", "-", "--jq", f".html_url, {ASSIGNED}"], payload,
                      assignees=payload["assignees"])
    return to.run("/issues", ["-X", "POST"] + WRITE, payload)


def comment(opts, pos):
    to = issue_target(pos, opts, "comment")
    body = body_of(opts)
    if body is None:
        raise Refuse("`comment` needs --body or --body-file")
    to.settle(f"/issues/{to.n}")
    return to.run(f"/issues/{to.n}/comments", ["-X", "POST"] + WRITE, {"body": body})


def edit_comment(opts, pos):
    if len(pos) != 1 or not re.fullmatch(r"[1-9][0-9]{0,18}", pos[0]):
        raise Refuse(f"`edit-comment` needs exactly one comment id (a number); got: {' '.join(pos) or '(none)'}")
    if not opts.get("repo"):   # a comment id says nothing about its repository
        raise Refuse("`edit-comment` needs --repo [HOST/]OWNER/REPO")
    to = Target(opts["repo"])
    body = body_of(opts)
    if body is None:
        raise Refuse("`edit-comment` needs --body-file")
    to.settle(f"/issues/comments/{pos[0]}")
    if not opts.get("allow_heading_loss"):
        keep_headings(to, body, comment=pos[0])
    return to.run(f"/issues/comments/{pos[0]}", ["-X", "PATCH"] + WRITE, {"body": body})


def edit(opts, pos):
    to = issue_target(pos, opts, "edit")
    if "milestone" in opts and opts.get("remove_milestone"):
        raise Refuse("pass only one of --milestone or --remove-milestone")
    patch = {}
    if "title" in opts:
        patch["title"] = opts["title"]
    body = body_of(opts)
    if body is not None:
        patch["body"] = body
    for name in opts.get("remove_label", []):
        if name in (".", ".."):   # a path segment, not a label: `labels/..` would address the label collection
            raise Refuse(f"label name '{name}' cannot be removed through a REST path")
    url, is_pull = to.settle(f"/issues/{to.n}")
    if is_pull:
        raise Refuse(f"{to.subj} is a pull request; `edit` changes issues, as `gh issue edit` does")
    if body is not None and not opts.get("allow_heading_loss"):
        keep_headings(to, body)   # before any write: the label and assignee calls below write too
    if opts.get("milestone"):
        patch["milestone"] = lookup_milestone(opts["milestone"], to.host, to.repo)
    if opts.get("remove_milestone") or opts.get("milestone") == "":   # gh: `--milestone ""` removes it
        patch["milestone"] = None
    if opts.get("add_label"):
        check_labels(opts["add_label"], to.host, to.repo)
    cache = {}
    add_assignees = resolve_assignees(opts.get("add_assignee", []), to.host, cache)
    remove_assignees = resolve_assignees(opts.get("remove_assignee", []), to.host, cache)
    base, steps = f"/issues/{to.n}", []   # (tail, arguments, payload, label)
    if opts.get("add_label"):
        steps.append((f"{base}/labels", ["-X", "POST", "--input", "-", "--silent"], {"labels": opts["add_label"]}, None))
    for name in opts.get("remove_label", []):
        steps.append((f"{base}/labels/{urllib.parse.quote(name, safe='')}", ["-X", "DELETE", "--silent"], None, name))
    if add_assignees:
        steps.append((f"{base}/assignees", ["-X", "POST", "--input", "-", "--jq", ASSIGNED], {"assignees": add_assignees}, None))
    if remove_assignees:
        steps.append((f"{base}/assignees", ["-X", "DELETE", "--input", "-", "--silent"], {"assignees": remove_assignees}, None))
    for tail, args, payload, label in steps:
        rc = to.run(tail, args, payload, quiet=True, label=label,
                    assignees=add_assignees if ASSIGNED in args else ())
        if rc != 0:
            return rc
    if patch:
        return to.run(base, ["-X", "PATCH"] + WRITE, patch)
    print(url)
    return 0


def create_draft_receipt(opts, body):
    """Exact same-repo draft receipt for the already-authorized fixed writer.

    A pin is evidence of the frozen intent, not authorization or permission
    to retry. GitHub accepts refs, not a compare-and-swap on their SHAs.
    """
    if not opts.get("draft"):
        raise Refuse("draft receipt requires --draft")
    spec = opts.get("repo", "")
    if not re.fullmatch(r"(?:github\.com/)?[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", spec):
        raise Refuse("draft receipt requires an explicit GitHub.com repository")
    try:
        host, repo = gh_rest.split_repo(spec)
    except gh_rest.UsageError:
        raise Refuse("invalid draft repository")
    if host not in (None, "github.com"):
        raise Refuse("draft receipt requires GitHub.com")
    to = Target("github.com/" + repo)
    pin = re.fullmatch(r"([1-9][0-9]{0,18}):([1-9][0-9]{0,18}):([0-9a-f]{40}):([0-9a-f]{40}):([0-9a-f]{64}):([0-9a-f]{64})",
                       opts["draft_receipt"])
    if not pin:
        raise Refuse("invalid draft receipt binding")
    rid, writer = map(int, pin.groups()[:2])
    base_sha, head_sha, digest, location = pin.groups()[2:]
    title, base_ref, branch = opts["title"], opts["base"], opts["head"]

    def positive(value):
        return type(value) is int and 0 < value <= 2**63 - 1

    def branch_name(value):
        return (re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_./-]{0,254}", value)
                and ".." not in value and not value.endswith(".")
                and all(part and not part.startswith(".") and not part.endswith(".lock")
                        for part in value.split("/")))

    text_hash = hashlib.sha256((title + "\0" + body).encode("utf-8")).hexdigest()
    ref_hash = hashlib.sha256((repo.lower() + "\0" + base_ref + "\0" + branch).encode("utf-8")).hexdigest()
    if (not positive(rid) or not positive(writer) or digest != text_hash or location != ref_hash
            or "\0" in title or "\0" in body or not branch_name(base_ref) or not branch_name(branch)
            or branch == base_ref or head_sha == base_sha):
        raise Refuse("draft identity, refs or exact title/body does not match")

    web = f"https://github.com/{repo}"

    def repository(row):
        return (isinstance(row, dict) and positive(row.get("id")) and row["id"] == rid
                and isinstance(row.get("full_name"), str) and row["full_name"].lower() == repo.lower())

    def check_remote():
        actor, remote = exact_github_read("user"), exact_github_read(f"repos/{repo}")
        if (not positive(actor["id"]) or actor["id"] != writer or not repository(remote)
                or not isinstance(remote.get("html_url"), str) or remote["html_url"].lower() != web.lower()):
            raise ValueError("draft authority changed")
        for name, sha in ((branch, head_sha), (base_ref, base_sha)):
            row = exact_github_read(f"repos/{repo}/git/ref/heads/{name}")
            if (row["ref"] != "refs/heads/" + name or row["object"]["type"] != "commit"
                    or row["object"]["sha"] != sha):
                raise ValueError("draft ref changed")

    failures = (ValueError, TypeError, KeyError, AttributeError, OSError, RecursionError, gh_rest.GhError)
    try:
        check_remote()
    except failures:
        raise Refuse("draft writer, repository or refs unavailable or changed; no POST sent")

    # Never settle to a renamed target, fall back to ready, or issue a second POST.
    try:
        payload = {"title": title, "body": body, "head": branch, "base": base_ref, "draft": True}
        result = to.call("/pulls", ["-X", "POST", "--input", "-"], payload, strict=True)
        if result.returncode == 0:
            row = exact_json(result.stdout)
            n, pid = row["number"], row["id"]
            if (positive(n) and positive(pid) and row["state"] == "open" and row["draft"] is True
                    and positive(row["user"]["id"]) and row["user"]["id"] == writer
                    and row["title"] == title and row["body"] == body
                    and isinstance(row["html_url"], str)
                    and row["html_url"].lower() == f"{web}/pull/{n}".lower()
                    and all(row[label]["ref"] == ref and row[label]["sha"] == sha
                            and repository(row[label]["repo"])
                            for label, ref, sha in (("head", branch, head_sha), ("base", base_ref, base_sha)))):
                check_remote()
                print(json.dumps({"schema_version": 1, "status": "created", "repo": repo,
                                  "repo_id": rid, "writer_id": writer, "pr": n, "pr_id": pid,
                                  "state": "open", "draft": True, "base_ref": base_ref, "base": base_sha,
                                  "branch": branch, "head": head_sha, "text_sha256": digest,
                                  "url": row["html_url"]}, sort_keys=True))
                return 0
    except failures:
        pass
    print("✗ gh-egress: draft POST outcome not confirmed; readback required. No replay.", file=sys.stderr)
    return 1


def pr_create(opts, pos):
    """Open a pull request (#832); explicit --draft uses the same gate and a checked receipt."""
    if pos:
        raise Refuse(f"`pr-create` takes no positional arguments; got: {' '.join(pos)}")
    for key in ("title", "base", "head"):
        if not opts.get(key):
            raise Refuse(f"`pr-create` needs --{key}")
    to = None if "draft_receipt" in opts else Target(opts.get("repo"))
    body = body_of(opts)
    if body is None:   # a body lost upstream must not open a pull request without one
        raise Refuse("`pr-create` needs --body or --body-file")
    if "draft_receipt" in opts:
        return create_draft_receipt(opts, body)
    settled_url, _ = to.settle()
    payload = {"title": opts["title"], "body": body, "head": opts["head"], "base": opts["base"]}
    if not opts.get("draft"):
        return to.run("/pulls", ["-X", "POST"] + WRITE, payload)
    # A single draft POST only. On ambiguous response, do not retry, convert to
    # ready, or output a success URL. The caller must reconcile through a read.
    payload["draft"] = True
    r = to.call("/pulls", ["-X", "POST", "--input", "-"], payload)
    if r.returncode == 0:
        try:
            receipt = json.loads(r.stdout or "")
            url = receipt["html_url"]
            target = urllib.parse.urlsplit(url)
            settled = urllib.parse.urlsplit(settled_url)
            base, head = receipt["base"], receipt["head"]
            branch_owner, separator, branch_ref = opts["head"].partition(":")
            if not separator:
                branch_ref = branch_owner
                expected_head = head["repo"]["full_name"].lower() == to.repo.lower()
            else:
                expected_head = head["repo"]["full_name"].split("/")[0].lower() == branch_owner.lower()
            if (receipt["draft"] is True and receipt["state"] == "open"
                and not re.search(r"\s", url)
                and target.scheme == settled.scheme and target.netloc.lower() == settled.netloc.lower()
                and not target.query and not target.fragment
                and re.fullmatch(r"/" + re.escape(to.repo) + r"/pull/[1-9][0-9]*", target.path, re.I)
                and base["ref"] == opts["base"] and base["repo"]["full_name"].lower() == to.repo.lower()
                and expected_head and head["ref"] == branch_ref):
                print(url)
                return 0
        except (ValueError, TypeError, KeyError, AttributeError):
            pass
    print(f"✗ gh-egress: draft POST outcome not confirmed for {to.subj}; "
          "readback required. Inspect matching open PR before any retry; no ready-PR fallback.",
          file=sys.stderr)
    return own_code(r.returncode) if r.returncode else 1


def pr_edit(opts, pos):
    """Change the title, the body or both of a pull request (#832). Labels, reviewers and state are not its job."""
    to = issue_target(pos, opts, "pr-edit")
    patch = {}
    if "title" in opts:
        if not opts["title"]:
            raise Refuse("`pr-edit` --title is empty")
        patch["title"] = opts["title"]
    body = body_of(opts)
    if body is not None:
        patch["body"] = body
    if not patch:
        raise Refuse("`pr-edit` needs --title, --body or --body-file: it changes nothing else")
    to.settle(f"/pulls/{to.n}")   # an issue number that is not a pull request is a 404 here: nothing is written
    return to.run(f"/pulls/{to.n}", ["-X", "PATCH"] + WRITE, patch)


def keep_headings(to, body, comment=None):
    """#345: read the body this edit replaces; refuse (18) when a heading above its Current Status would be gone.
    With `comment` (its id, #858): the comment, and any heading of it.

    A body that cannot be read is not replaced: an edit overwrites, and what it would lose cannot be told."""
    what = f"comment {comment} in {to.subj}" if comment else to.subj
    r = to.call(f"/issues/comments/{comment}" if comment else f"/issues/{to.n}", ["--jq", '.body // ""'])
    if r.returncode != 0:
        said = ((r.stderr or "").strip() or (r.stdout or "").strip()).split("\n")[0]
        raise gh_rest.GhError(f"could not read the body of {what} that this edit would replace, so nothing was written: "
                              f"{said or f'gh exited {r.returncode}'}", gh_rest.hint_for(r.stderr or "", to.subj), r.returncode)
    missing = heading_keep.lost(r.stdout or "", body, whole=bool(comment))
    if missing:
        shown = ", ".join(f"'{h}'" for h in missing[:8]) + (f" and {len(missing) - 8} more" if len(missing) > 8 else "")
        if comment:
            raise Refuse(f"this edit would drop {len(missing)} heading(s) of {what}: {shown}. Nothing was written. "
                         f"edit-comment overwrites the whole comment: read it in the same call that sends it and keep "
                         f"what it holds. If the whole comment is meant to be rewritten, send it again with "
                         f"--allow-heading-loss", code=18)
        raise Refuse(f"this edit would drop {len(missing)} heading(s) of {to.subj} above its Current Status: {shown}. "
                     f"Nothing was written. An edit overwrites the whole body: read it in the same call that sends it "
                     f"and keep everything above `## Current Status`. If the whole body is meant to be rewritten, "
                     f"send it again with --allow-heading-loss", code=18)


def main(argv):
    if not argv or argv[0] not in VALUE_FLAGS:
        print("✗ gh-egress: REST transport needs a verb: create | comment | edit | edit-comment | pr-create | pr-edit",
              file=sys.stderr)
        return 14
    verb, args = argv[0], argv[1:]
    try:
        for a in args:   # argv bytes that are not UTF-8 arrive as surrogates and cannot become JSON text
            try:
                a.encode("utf-8")
            except UnicodeEncodeError:
                raise Refuse("an argument (title, body, label …) is not UTF-8 text", code=12)
        opts, pos = parse(verb, args)
        return {"create": create, "comment": comment, "edit": edit, "edit-comment": edit_comment,
                "pr-create": pr_create, "pr-edit": pr_edit}[verb](opts, pos)
    except Refuse as exc:
        print(f"✗ gh-egress: REFUSED — {exc}", file=sys.stderr)
        return exc.code
    except gh_rest.GhError as exc:
        print(f"✗ gh-egress: {exc}", file=sys.stderr)
        if exc.hint:
            print(exc.hint, file=sys.stderr)
        return own_code(exc.exit_code)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
