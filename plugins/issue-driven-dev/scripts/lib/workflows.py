"""workflows.py — does a merge or push to the default branch run a workflow that publishes? (#392)

The close stage merges without a person only when the merge is reversible. A
workflow that publishes (a release, a package, a deploy) when the default
branch moves makes the merge itself a release, so the stage stops.

Reading GitHub Actions triggers here is a heuristic, so every unknown answers
"yes, it runs on a push to the default branch" (fail closed, #392 verify r5):
an `on:` this reader cannot follow, quoted keys it does not recognise, inline
mappings, negated or bracketed branch patterns, a reusable workflow in another
repository. Standard library only (PyYAML is not guaranteed).

Text counts wherever it stands, also in a comment or in an `echo`: which text
runs cannot be told for sure. So every place is named, and the user can say of a
workflow that nothing there runs (`not_publishing`, #983; publishes).
"""

import bisect
import re
from typing import NamedTuple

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
# What defines the task that such a text names, in lower case: {how the text begins: files, in any folder}
TASK_FILES = {**dict.fromkeys(("npm run", "yarn", "pnpm"), ("package.json",)), "make": ("makefile", "gnumakefile")}
REMOTE_WORKFLOW_RE = re.compile(r"uses:\s*[\"']?([\w.-]+/[\w.-]+/\.github/workflows/[^\s@\"']+)@")
LOCAL_USES_RE = re.compile(r"uses:\s*[\"']?\./([^\s@\"']+)")
LOCAL_SCRIPT_RE = re.compile(r"(?:^|[\s;&|(])(?:bash\s+|sh\s+|python3?\s+|node\s+)?\.?/?((?:scripts|bin|tools|\.github)/[\w./-]+)")
KEY_RE = re.compile(r"""^(["']?)([A-Za-z_][\w-]*)\1\s*:\s*(.*?)\s*(?:#.*)?$""")
ITEM_RE = re.compile(r"""^-\s*(["']?)([^"'#]*?)\1\s*(?:#.*)?$""")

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


class Place(NamedTuple):
    """Text that publishes, or something that cannot be read and counts as if it did."""
    lines: list             # the numbers of all lines of the file that have it, in order
    route: tuple            # the files that lead there, the workflow first; empty for a place in the workflow itself
    files: set              # what is on the way to it: its own file, every one that leads there, and a script or an action
                            # that its own file leads to and whose path has the text
    readable: bool


def publishing(files, read, default):
    """{(workflow, file, text): Place} for what publishes on a push to `default`.

    files: [(path, text)] of .github/workflows; read(path) returns a file's text
    at the same commit, the list of the names in a folder, or None when there is
    neither.
    """
    by_path = dict(files)
    return {(workflow, file, what): place for workflow, text in files if runs_on_default_push(text, default)
            for (file, what), place in _places(workflow, by_path, read).items()}


def _places(workflow, by_path, read):
    """{(file, text): Place} of one workflow, following local workflows, actions and scripts (r6 #2), the nearest files first."""
    named_by = {workflow: []}       # {file: the files that name it}, the first one on the shortest way from the workflow
    queue, found = [(workflow, by_path[workflow], 0)], {}
    for path, body, depth in queue:     # it grows on the way
        if isinstance(body, list):      # a folder: the names in it are searched
            for name in filter(RELEASE_RE.search, body):
                found[f"{path}/{name.rstrip('/')}", "its name"] = (set(), path, True)
            continue
        ends = [m.start() for m in re.finditer("\n", body)]

        def place(m, what, readable=True):
            line = bisect.bisect_left(ends, m.start(1) if m.lastindex else m.start()) + 1
            found.setdefault((path, " ".join(what.split())), (set(), path, readable))[0].add(line)

        def follow(m, name, text_of):
            if name == workflow:
                return      # it runs, whoever names it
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
                continue
            follow(m, name, text_of)
            if name != local and name in named_by:      # an action: everything in its folder has a hand in what it does
                named_by.setdefault(local, [path])
                named_by[name].append(local)
        for m in LOCAL_SCRIPT_RE.finditer(body):
            name = m.group(1).rstrip("/")
            follow(m, name, None if name in named_by else read(name))
    places = {}
    for (file, what), (lines, seen_in, readable) in found.items():
        way, files = [seen_in], [seen_in]
        while named_by[way[0]]:
            way.insert(0, named_by[way[0]][0])
        for f in files:      # it grows on the way
            files += set(named_by[f]) - set(files)
        files += [f for f, by in named_by.items() if seen_in in by and what.lower() in f.lower()]
        places[file, what] = Place(sorted(lines), tuple(f for f in way if f != file), set(files), readable)
    return places


def publishes(trees, default, named=(), changed=(), texts=dict):
    """(what counts, what `named` took off, whether naming one more workflow would take something off) for a push that moves
    `default`; the first two are {workflow: its places as one text}.

    trees: (files, read), as `publishing` takes them, of the default branch and of the same with the change. Both count:
    a change can add publishing to a script that a push workflow already runs (r6 #13). named: the workflows of which the
    user says that they publish nothing as they stand (`not_publishing`, #983). changed: the paths of the files that the
    change adds, takes away or gives another text or mode. texts() returns {path: its texts before and after} for them; it
    is called only when the paths do not decide. A place of a named workflow counts all the same when the change touches
    what the user looked at (_touched), and when it is something that cannot be read.
    """
    (old_files, old_read), (new_files, new_read) = trees
    places, gone = publishing(new_files, new_read, default), publishing(old_files, old_read, default)
    counted, excused, would_help = {}, {}, False
    for key in [*places, *(k for k in gone if k not in places)]:        # first the line numbers that a person finds
        (workflow, file, what), p = key, places.get(key) or gone[key]
        lines = ", ".join(map(str, p.lines))
        text = (f"line {lines}" if file == workflow else f"{file}:{lines}" if lines else file) + f": {what}"
        text += f", reached through {', '.join(p.route[1:])}" if p.route[1:] else ""
        text += "" if key in places else f", only on {default}"
        files = {file} | p.files | (gone[key].files if key in gone else set())
        touched = _touched(what, files, changed, texts) if p.readable else ""
        still = ("which does not cover what cannot be read" if not p.readable else
                 f"but the change touches {touched}" if touched else "")
        if workflow in named and still:
            text += f" (named in not_publishing, {still})"
        would_help = would_help or not (still or workflow in named)
        (excused if workflow in named and not still else counted).setdefault(workflow, []).append(text)
    return *({w: "; ".join(texts) for w, texts in x.items()} for x in (counted, excused)), would_help


def _touched(what, files, changed, texts):
    """A file of the change for which the user's word about the text `what` does not hold, or ''. `files`: what is on the
    way to it. The change touches one of them, or anything in such a folder, or what defines the task; or it touches a
    file that names one of them, before or after: a loop, `make` or a path with a variable can lead there unseen. A
    Markdown file is passed over: a changelog that once named the script would stop every change."""
    task = TASK_FILES.get(what.lower().rpartition(" ")[0], ())
    near = [path for path in sorted(changed) if path.rsplit("/", 1)[-1].lower() in task or
            any(path == f or path.startswith(f"{f}/") for f in files)]
    if near:
        return near[0]
    # a name as a whole word; one without a dot is an ordinary word too, so a "/" has to stand before it
    names = "|".join((r"(?<![\w.-])" if "." in n else "(?<=/)") + re.escape(n) for n in {f.rsplit("/", 1)[-1] for f in files})
    named = re.compile(rf"(?:{names})(?![\w-]|\.\w)", re.ASCII)
    return next((path for path, both in sorted(texts().items()) if not path.endswith(".md") and any(map(named.search, both))), "")
