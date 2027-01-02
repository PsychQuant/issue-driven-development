"""workflows.py — does a merge or push to the default branch run a workflow that publishes? (#392)

The close stage merges without a person only when the merge is reversible. A
workflow that publishes (a release, a package, a deploy) when the default
branch moves makes the merge itself a release, so the stage stops.

Reading GitHub Actions triggers here is a heuristic, so every unknown answers
"yes, it runs on a push to the default branch" (fail closed, #392 verify r5):
an `on:` this reader cannot follow, quoted keys it does not recognise, inline
mappings, negated or bracketed branch patterns, a reusable workflow in another
repository. Standard library only (PyYAML is not guaranteed).

A comment does not publish, so text is looked for and followed without the
comments (#983), but only where they are surely comments (without_comments).
Text that is only printed, and a script that is only named, cannot be told from
a command and count; `not_publishing` in the user's own configuration says so
for a workflow (publishes).
"""

import os
import re
from functools import lru_cache
from typing import NamedTuple

import shellcomments

# Text that publishes when found in a workflow, in a local reusable workflow or
# composite action it calls, or in a local script one of its `run:` steps calls.
RELEASE_RE = re.compile(
    r"gh release|action-gh-release|create-release|npm publish|semantic-release|goreleaser|pypi-publish|"
    r"twine upload|cargo publish|docker push|vsce publish|release-please|changesets/action|deploy-pages|"
    r"vercel|netlify|wrangler|firebase deploy|kubectl apply|aws s3 sync|gh-pages|"
    r"build-push-action|release-it|(?:npm run|yarn|pnpm|make|just|task|rake)\s+\S*(?:release|publish|deploy)|"
    r"\bpublish\b|\bdeploy\b|\brelease\.(?:sh|py|js|mjs|ts|rb)\b",
    re.IGNORECASE,
)
REMOTE_WORKFLOW_RE = re.compile(r"uses:\s*[\"']?([\w.-]+/[\w.-]+/\.github/workflows/[^\s@\"']+)@")
LOCAL_USES_RE = re.compile(r"uses:\s*[\"']?\./([^\s@\"']+)")
LOCAL_SCRIPT_RE = re.compile(r"(?:^|[\s;&|(])(?:bash\s+|sh\s+|python3?\s+|node\s+)?\.?/?((?:scripts|bin|tools|\.github)/[\w./-]+)")
KEY_RE = re.compile(r"""^(["']?)([A-Za-z_][\w-]*)\1\s*:\s*(.*?)\s*(?:#.*)?$""")
ITEM_RE = re.compile(r"""^-\s*(["']?)([^"'#]*?)\1\s*(?:#.*)?$""")
# The shells that lib/shellcomments.py is tried against, and options that leave comments what they are ("zsh -i" has none).
SHELL_LINE_RE = re.compile(r"#!\s*\S*/(?:env\s+(?:-S\s+)?)?(?:ba|da|z)?sh(?:\s+(?:-[eux]+o?|pipefail))*\s*$")
PYTHON_LINE_RE = re.compile(r"#!\s*\S*/(?:env\s+(?:-S\s+)?)?python[\d.]*(?:\s|$)")
LANGUAGES = {".sh": "shell", ".bash": "shell", ".zsh": "shell", ".py": "python", ".yml": "yaml", ".yaml": "yaml"}
# A line of YAML that is a comment wherever it stands, in a script of a `run:` block too: nothing in it that a shell
# reads inside a string or a here-document, no "#!" (a here-document can write a script), no "#>" (ends one in PowerShell),
# no & and no | (cmd knows no # and runs what stands behind them).
YAML_COMMENT_RE = re.compile(r"[ \t]*#(?![!>])[^'\"`$\\&|]*")
YAML_BREAK_RE = re.compile("\r(?!\n)|[\x85\u2028\u2029]")    # ends a line for a reader of YAML, and not for split("\n")
PLACES_NAMED = 3

NOT_ON_MERGE = {"schedule", "workflow_dispatch", "repository_dispatch", "issues", "issue_comment", "discussion",
                "discussion_comment", "label", "milestone", "watch", "fork", "gollum", "public",
                "pull_request_review", "pull_request_review_comment", "release", "workflow_call"}
MAX_DEPTH = 5


def _indent(line):
    return len(line) - len(line.lstrip(" "))


def _children(lines, start, parent_indent):
    """The lines indented deeper than parent_indent that follow `start` (blank and comment lines skipped)."""
    out = []
    for line in lines[start:]:
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if "\t" in line[:_indent(line) + 1]:
            return None
        if _indent(line) <= parent_indent:
            break
        out.append(line)
    return out


def _entries(lines):
    """Parse one mapping or list level: {key: (inline_value, child_lines)} or a list of items; None when unsure."""
    if not lines:
        return {}
    level = _indent(lines[0])
    mapping, items, i = {}, [], 0
    while i < len(lines):
        line = lines[i]
        ind = _indent(line)
        if ind < level:
            return None
        if ind > level:
            i += 1
            continue
        text = line.strip()
        item = ITEM_RE.match(text)
        if item and not text.startswith("- {") and not text.startswith("- ["):
            items.append(item.group(2).strip())
            i += 1
            continue
        key = KEY_RE.match(text)
        if not key:
            return None
        kids = _children(lines, i + 1, ind)
        if kids is None:
            return None
        mapping[key.group(2)] = (key.group(3), kids)
        i += 1 + len(kids)
    if mapping and items:
        return None
    return items if items else mapping


def _flow_list(value):
    value = value.strip()
    if not (value.startswith("[") and value.endswith("]")):
        return None
    return [x.strip().strip("\"'") for x in value[1:-1].split(",") if x.strip()]


def on_events(text):
    """{event: filter-lines or None} from the workflow's `on:`; None when it cannot be read."""
    lines = (text or "").splitlines()
    for i, line in enumerate(lines):
        m = re.match(r"""^(["']?)on\1\s*:\s*(.*?)\s*(?:#.*)?$""", line)
        if not m:
            continue
        rest = m.group(2)
        if rest:
            listed = _flow_list(rest)
            if listed is not None:
                return {e: [] for e in listed}
            if re.match(r"""^["']?[A-Za-z_]+["']?$""", rest):
                return {rest.strip("\"'"): []}
            return None   # inline mapping, anchors, block scalars: not followed
        kids = _children(lines, i + 1, 0)
        level = _entries(kids) if kids is not None else None
        if level is None:
            return None
        if isinstance(level, list):
            return {e: [] for e in level}
        out = {}
        for event, (inline, child) in level.items():
            if inline and inline not in ("null", "~", "{}"):
                out[event] = None   # inline filters: not followed
            else:
                out[event] = child
        return out
    return None


def _filters(block):
    """{filter: [patterns] or None} for one event's block; None when unsure."""
    level = _entries(block) if block else {}
    if level is None or isinstance(level, list):
        return None
    out = {}
    for key, (inline, child) in level.items():
        if inline:
            out[key] = _flow_list(inline)
        else:
            items = _entries(child)
            out[key] = items if isinstance(items, list) else None
    return out


def _matches(pattern, name):
    """GitHub filter glob: `*` stays within one path segment, `**` crosses them. None when the pattern is not followed."""
    if pattern is None or re.search(r"[?+\[\]!]", pattern):
        return None
    rx = re.escape(pattern).replace(r"\*\*", "\0").replace(r"\*", "[^/]*").replace("\0", ".*")
    return re.fullmatch(rx, name) is not None


def runs_on_default_push(text, default):
    """True when a push to `default` runs this workflow (or when that cannot be ruled out)."""
    events = on_events(text)
    if events is None:
        return True
    # Only events a merge cannot set off pass; anything else counts as running on a merge (r6 #6).
    for event, block in events.items():
        if event in ("pull_request", "pull_request_target"):
            f = _filters(block) if block is not None else None
            if block is None or f is None or ("types" in f and (f["types"] is None or "closed" in f["types"])):
                return True
        elif event != "push" and event not in NOT_ON_MERGE:
            return True
    if "push" not in events:
        return False
    block = events["push"]
    if block is None:
        return True
    f = _filters(block)
    if f is None:
        return True
    if "branches" in f:
        pats = f["branches"]
        if pats is None:
            return True
        hits = [_matches(p, default) for p in pats]
        return None in hits or any(hits)
    if "branches-ignore" in f:
        pats = f["branches-ignore"]
        if pats is None:
            return True
        hits = [_matches(p, default) for p in pats]
        return None in hits or not any(hits)
    if "tags" in f or "tags-ignore" in f:
        return False    # a push filtered to tags only does not run for branch pushes
    return True


def runs_on_every_pr(text, default):
    """True when every pull_request into `default` runs this workflow, so a check must appear."""
    events = on_events(text)
    if events is None:
        return True
    for event in ("pull_request", "pull_request_target"):
        if event not in events:
            continue
        block = events[event]
        if block is None:
            return True
        f = _filters(block)
        if f is None:
            return True
        if "paths" in f or "paths-ignore" in f:
            continue
        if "types" in f and f["types"] is not None and not set(f["types"]) & {"opened", "synchronize", "reopened"}:
            continue
        if "branches" in f:
            pats = f["branches"]
            if pats is None:
                return True    # unreadable: expect a check (r6 #35)
            if not any(_matches(p, default) is not False for p in pats):
                continue
        if "branches-ignore" in f and f["branches-ignore"] and any(_matches(p, default) for p in f["branches-ignore"]):
            continue
        return True
    return False


def language(path, text):
    """"shell", "python", "yaml", or "" for a file whose comments are not read here: another ending, none and no first line
    that names a program, or an ending and a first line that do not agree."""
    ending = os.path.splitext(path)[1]
    by_name, first = LANGUAGES.get(ending, ""), text.split("\n", 1)[0]
    if not first.startswith("#!"):
        return by_name
    by_line = "shell" if SHELL_LINE_RE.match(first) else "python" if PYTHON_LINE_RE.match(first) else ""
    return by_line if by_line == by_name or not ending else ""


@lru_cache(maxsize=None)      # most files are the same in the two trees of `publishes`
def without_comments(path, text):
    """`text` with what is surely a comment blanked out; every line keeps its number. Where that is not sure the text
    stays as it is, and all of it counts (#983)."""
    kind = language(path, text)
    if kind in ("shell", "python"):
        spans = getattr(shellcomments, kind)(text)
        return text if spans is None else shellcomments.blank(text, spans)
    if kind != "yaml" or YAML_BREAK_RE.search(text):
        return text
    lines = text.split("\n")
    return "\n".join("" if YAML_COMMENT_RE.fullmatch(line) and not before.rstrip("\r").endswith("\\") else line
                     for before, line in zip([""] + lines, lines))


class Place(NamedTuple):
    """Text that publishes, or something that cannot be read and counts as if it did."""
    file: str
    line: int
    what: str
    route: tuple            # the files that lead there, the workflow first; empty for a place in the workflow itself
    files: tuple            # all files that decide whether it runs: route, file, and every other one that leads there
    readable: bool


def publishing(files, read, default):
    """{workflow: its places} for the workflows that publish on a push to `default`.

    files: [(path, text)] of .github/workflows; read(path) returns a file's text
    at the same commit, or None when it does not exist. The triggers are read from
    `files`, and what runs from `read`, which keeps the line ends of the file.
    """
    by_path, hits = {path: read(path) or text for path, text in files}, {}
    for path, text in files:
        places = _places(path, by_path, read) if runs_on_default_push(text, default) else []
        if places:
            hits[path] = places
    return hits


def _places(workflow, by_path, read):
    """Where this workflow publishes, following local workflows, actions and scripts (r6 #2), the nearest files first; each
    text once for a file."""
    named_by = {workflow: []}       # {file: the files that name it}, the first one on the shortest way from the workflow
    queue, found = [(workflow, by_path[workflow], 0)], []
    for path, body, depth in queue:     # it grows on the way
        body = without_comments(path, body)

        def place(m, what, readable=True):
            start = m.start(1) if m.lastindex else m.start()
            found.append((path, body.count("\n", 0, start) + 1, " ".join(what.split()), readable))

        def follow(m, name, text_of):
            if name in named_by:
                named_by[name].append(path)
            elif text_of is not None and depth == MAX_DEPTH:
                place(m, "calls nested too deep to read", readable=False)
            elif text_of is not None:
                named_by[name] = [path]
                queue.append((name, text_of, depth + 1))

        for m in REMOTE_WORKFLOW_RE.finditer(body):
            place(m, f"calls {m.group(1)}, a workflow in another repository")
        for m in RELEASE_RE.finditer(body):
            place(m, m.group(0))
        for m in LOCAL_USES_RE.finditer(body):
            local = m.group(1).rstrip("/")
            names = [local] if local in by_path else [f"{local}/action.yml", f"{local}/action.yaml"]
            name, text_of = next(((n, t) for n, t in ((n, by_path.get(n) or read(n)) for n in names) if t is not None), ("", None))
            if text_of is None:
                place(m, f"uses ./{local}, which cannot be read", readable=False)
            else:
                follow(m, name, text_of)
                if name != names[0] and name in named_by:       # to add the first of the two names decides what runs as well
                    named_by.setdefault(names[0], [path])
                    named_by[name].append(names[0])
        for m in LOCAL_SCRIPT_RE.finditer(body):
            name = m.group(1).rstrip("/")
            follow(m, name, None if name in named_by else read(name))
    places = {}
    for path, line, what, readable in found:
        places.setdefault((path, what), (path, line, what, *_ways(path, named_by), readable))
    return [Place(*p) for p in places.values()]


def _ways(path, named_by):
    """(the files on the shortest way from the workflow to `path`, all files from which `path` can be reached)."""
    route, at, workflow = [], path, next(iter(named_by))
    while at != workflow:
        at = named_by[at][0]
        route.insert(0, at)
    files = [*route, path]
    for file in files:      # it grows on the way
        files += sorted(set(named_by[file]) - set(files))
    return tuple(route), tuple(files)


def publishes(trees, default, named=(), start=None):
    """(what counts, what `named` took off), each {workflow: its places as one text}, for a push that moves `default`.

    trees: (files, read), as `publishing` takes them, of the default branch and of the same with the change. Both count:
    a change can add publishing to a script that a push workflow already runs (r6 #13). named: the workflows of which the
    user says that they publish nothing (`not_publishing`, #983). That covers what the change does not touch: a place of
    one of them counts all the same when the change gives another text to a file that decides whether it runs, and when it
    is something that cannot be read. The line of the place says nothing about that: `grep x build.sh` in a test can have
    become `bash build.sh`. start: read(path) where the change began, when the default branch has gone on since.
    """
    start, end = start or trees[0][1], trees[1][1]
    counted, excused = {}, {}
    for (files, read), when in ((trees[1], ""), (trees[0], f", only on {default}")):     # the line numbers a person finds
        for workflow, places in publishing(files, read, default).items():
            for p in places:
                touched = next((f for f in p.files if start(f) != end(f)), "")
                text = (f"line {p.line}" if p.file == workflow else f"{p.file}:{p.line}") + f": {p.what}"
                text += (f", reached through {', '.join(p.route[1:])}" if p.route[1:] else "") + when
                off = workflow in named and p.readable and not touched
                if workflow in named and not p.readable:
                    text += " (named in not_publishing, which does not cover what cannot be read)"
                elif workflow in named and touched:
                    text += f" (named in not_publishing, but the change touches {touched})"
                (excused if off else counted).setdefault((workflow, p.file, p.what), text)
    for place in counted:
        excused.pop(place, None)        # it counts in one of the trees
    return _by_workflow(counted), _by_workflow(excused)


def _by_workflow(texts):
    """{workflow: the texts of its places, PLACES_NAMED at most}, from {(workflow, file, what): text}."""
    listed = {}
    for (workflow, _, _), text in texts.items():
        listed.setdefault(workflow, []).append(text)
    return {workflow: "; ".join(all_[:PLACES_NAMED] + ([f"and {len(all_) - PLACES_NAMED} more"] if all_[PLACES_NAMED:] else []))
            for workflow, all_ in listed.items()}
