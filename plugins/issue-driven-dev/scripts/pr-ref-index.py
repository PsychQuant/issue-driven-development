#!/usr/bin/env python3
"""pr-ref-index.py — idd-list Step 3.5: which open PR covers which issue (#326).

GitHub numbers issues and pull requests in one sequence, so a `#N` in a PR body
can be another PR. It can also be an issue the listing does not show (closed,
in an open listing). Neither may count toward a cluster: a cluster is two or
more ISSUES OF THE LISTED STATE covered by one PR.

Which `#N` counts is not decided here (#368). The rule is the contract of
references/pr-issue-matching.md, in scripts/lib/issuerefs.py, the same module
scripts/check-existing-work.sh imports:
  declared   a line outside a fenced block starts with Refs/Closes/Fixes/Resolves
             and holds `#N`             → the PR covers the issue
  mentioned  the body holds `#N` otherwise → context only: no PR row, no cluster
A PR created before the issue is neither (#305). When one of the two creation
times is missing the check is not applied to that pair; `time_check_skipped`
counts those pairs and stderr says so once.

usage:
  pr-ref-index.py --issues-file F --prs-file F --state open|closed|all
                  --repo OWNER/REPO [--cluster-leader lowest|primary]
                  [--max-lookups N] [--existing-work-file F]

  --issues-file   Step 2's JSON array (number, state, createdAt, ...)
  --prs-file      Step 2.5's JSON array (number, title, body, isDraft, mergeable, createdAt, url)

  --existing-work-file   the JSON that `scripts/check-existing-work.sh --skip-branches
                  --issues-file <Step 2's file> OWNER/REPO` printed (#581). This script
                  decides nothing about merged PRs: it copies that answer into `merged`.

Each distinct ref is classified once:
  in --issues-file            → issue, state as listed there      (no call)
  an open PR in --prs-file    → pull request                      (no call)
  anything else               → `gh api repos/OWNER/REPO/issues/N` (one call,
                                 cached): `pull_request` key → pull request,
                                 otherwise an issue with `.state`
A ref whose lookup fails, or that falls past --max-lookups (default 100), is
"unclassified": it is left out of cluster detection, named in the output and on
stderr, and never guessed. Declared refs are classified before mentioned ones,
so the lookup limit is spent on the refs that can change a row.

stdout (exit 0): one JSON object
  issue_to_prs   {"<issue>": [pr_info, ...]}   pr_info lists sorted by PR number
                 pr_info = number, title, is_draft, mergeable, url,
                           cluster_members (sorted list, or null for a solo PR),
                           leader (issue number, or null for a solo PR)
                 only DECLARED issues of the listed state are in it
  clusters       {"<pr>": [issue, ...]}        only PRs with >= 2 members
  mentions       {"<issue>": [pr, ...]}        listed-state issues a PR only mentions
  mention_only_in_view   how many (issue, PR) pairs of `mentions` have their issue in --issues-file
  dropped        {"pull_request": [...], "other_state": [...], "unclassified": [...],
                  "pr_older_than_issue": [issue, ...]}
  time_check_skipped     pairs whose creation times could not be compared
  merged         {"<issue>": [{"number": pr, "url": ...}, ...]}   OPEN issues of --issues-file
                 that a merged PR declares (the helper's E3, not excused by a later reopen)
  merged_lookup  {"status": ..., "unknown": [{"reason": ..., "issues": [...]}, ...]}
                 status is one of (closed list): ok · not-run (no --existing-work-file) ·
                 unreadable (the file is missing, empty or not the helper's JSON) ·
                 not-applicable (--state closed). `unknown` names the OPEN issues the helper
                 could not answer for, by reason; an issue it left out counts as unknown.
  lookups        number of gh calls made
exit 64: bad usage    exit 65: an input file is not the JSON this expects
exit 66: scripts/lib/issuerefs.py could not be loaded
"""
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "lib"))
try:
    import issuerefs  # noqa: E402
except ImportError as e:
    print(f'pr-ref-index: cannot load scripts/lib/issuerefs.py ({e})', file=sys.stderr)
    sys.exit(66)

REPO_RE = re.compile(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')
STATES = ('open', 'closed', 'all')


def die(code, msg):
    print(f'pr-ref-index: {msg}', file=sys.stderr)
    sys.exit(code)


def refs_of(body):
    """(declared, mentioned-only) issue-looking numbers of a PR body, each in order of first appearance."""
    declared, mentioned = issuerefs.numbers(body)   # the module's own bound on digits; no second one here (#368)
    return declared, [n for n in mentioned if n not in declared]


def lookup(repo, n):
    """One REST call. Returns ('pr' | 'open' | 'closed' | None when it cannot tell, creation time or None)."""
    try:
        r = subprocess.run(['gh', 'api', f'repos/{repo}/issues/{n}'],
                           capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return None, None
    if r.returncode != 0:
        return None, None
    try:
        d = json.loads(r.stdout)
    except ValueError:
        return None, None
    if not isinstance(d, dict) or d.get('number') != n:
        return None, None
    if d.get('pull_request') is not None:
        return 'pr', None
    state = str(d.get('state') or '').lower()
    created = d.get('created_at') if isinstance(d.get('created_at'), str) else None
    return (state, created) if state in ('open', 'closed') else (None, None)


def parse_args(argv):
    want = {'--issues-file': None, '--prs-file': None, '--state': None, '--repo': None,
            '--cluster-leader': 'lowest', '--max-lookups': '100', '--existing-work-file': None}
    i = 0
    while i < len(argv):
        if argv[i] not in want or i + 1 >= len(argv):
            die(64, f'bad usage near {argv[i]!r} — see the header of this file')
        want[argv[i]] = argv[i + 1]
        i += 2
    for k in ('--issues-file', '--prs-file', '--state', '--repo'):
        if want[k] is None:
            die(64, f'{k} is required')
    if want['--state'] not in STATES:
        die(64, f"--state must be one of {', '.join(STATES)}")
    if not REPO_RE.match(want['--repo']):
        die(64, '--repo must be OWNER/REPO')
    if not want['--max-lookups'].isdigit():
        die(64, '--max-lookups must be a whole number')
    if want['--cluster-leader'] not in ('lowest', 'primary'):
        want['--cluster-leader'] = 'lowest'          # same fallback the config read has (#15)
    return want


def load_array(path, what):
    try:
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        die(65, f'{what}: cannot read {path} as JSON ({e})')
    if not isinstance(data, list) or not all(
            isinstance(x, dict) and isinstance(x.get('number'), int) for x in data):
        die(65, f'{what}: {path} is not an array of objects with a numeric "number"')
    return data


def merged_work(path, state, issues):
    """(merged, merged_lookup) from the helper's answer (#581). Never raises: a listing goes on without it."""
    if state == 'closed':
        return {}, {'status': 'not-applicable', 'unknown': []}
    if path is None:
        return {}, {'status': 'not-run', 'unknown': []}
    try:
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
        answers = data['issues']
        if not isinstance(answers, dict):
            raise ValueError('issues is not an object')
        errs = data.get('errors') or []
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return {}, {'status': 'unreadable', 'unknown': []}
    # Whether the merged PRs were read is its own question: an open PR (E1) settles the verdict at `blocked` without
    # them, so an issue whose verdict is not `unknown` can still have had its merged PRs go unread.
    merged_errs = [e for e in errs if isinstance(e, str) and ('--state merged' in e or 'merged PR list' in e)]
    merged_why = ''.join(ch for ch in '; '.join(merged_errs) if ch >= ' ')[:300]
    merged, unknown = {}, {}
    for it in issues:
        if str(it.get('state') or '').upper() != 'OPEN':
            continue
        n, ans = it['number'], answers.get(str(it['number']))
        if not isinstance(ans, dict) or not isinstance(ans.get('evidence'), list):
            unknown.setdefault('the lookup gave no answer for this issue', []).append(n)
            continue
        prs = {e['pr']: e.get('url') for e in ans['evidence']
               if isinstance(e, dict) and e.get('kind') == 'E3' and e.get('excused') is False
               and isinstance(e.get('pr'), int)}
        if prs:
            merged[str(n)] = [{'number': p, 'url': prs[p]} for p in sorted(prs)]
        elif merged_why:
            unknown.setdefault(merged_why, []).append(n)
        elif ans.get('verdict') == 'unknown':
            why = ''.join(ch for ch in str(ans.get('reason') or 'no reason given') if ch >= ' ')[:300]
            unknown.setdefault(why, []).append(n)
    return merged, {'status': 'ok', 'unknown': [{'reason': r, 'issues': sorted(v)}
                                                for r, v in sorted(unknown.items())]}


def main(argv):
    a = parse_args(argv)
    issues = load_array(a['--issues-file'], '--issues-file')
    prs = load_array(a['--prs-file'], '--prs-file')
    state, repo, budget = a['--state'], a['--repo'], int(a['--max-lookups'])

    kind, created = {}, {}                       # ref -> 'pr' | 'open' | 'closed' | None ; ref -> creation time
    in_view = {it['number'] for it in issues}
    for it in issues:
        s = str(it.get('state') or '').lower()
        if s in ('open', 'closed'):              # listed without a state → looked up like any other
            kind[it['number']] = s
            if isinstance(it.get('createdAt'), str) and it['createdAt']:
                created[it['number']] = it['createdAt']
    for pr in prs:
        kind[pr['number']] = 'pr'                # an open PR is a PR, whatever lists it
    lookups = 0

    def classify(n):
        nonlocal lookups
        if n in kind:                            # known, or already failed once (None)
            return kind[n]
        if lookups >= budget:
            kind[n] = None
            print(f'pr-ref-index: #{n} not classified — lookup limit {budget} reached',
                  file=sys.stderr)
            return None
        lookups += 1
        kind[n], when = lookup(repo, n)
        if when:
            created[n] = when
        if kind[n] is None:
            print(f'pr-ref-index: #{n} not classified — gh api repos/{repo}/issues/{n} '
                  'did not answer', file=sys.stderr)
        return kind[n]

    def listed(k):
        return k in ('open', 'closed') and (state == 'all' or k == state)

    dropped = {'pull_request': set(), 'other_state': set(), 'unclassified': set(),
               'pr_older_than_issue': set()}
    untimed = 0

    def covers(pr, n):
        """The listed-state issue n counts for this PR: not when the PR is older than the issue (#305)."""
        nonlocal untimed
        pr_t, issue_t = pr.get('createdAt'), created.get(n)
        if not (isinstance(pr_t, str) and pr_t and issue_t):
            untimed += 1
            return True
        if pr_t < issue_t:
            dropped['pr_older_than_issue'].add(n)
            return False
        return True

    def sort_out(pr, refs):
        """The refs of one PR that are issues of the listed state and not older than the PR, in body order."""
        kept = []
        for n in refs:
            k = classify(n)
            if listed(k):
                if covers(pr, n):
                    kept.append(n)
            elif k == 'pr':
                dropped['pull_request'].add(n)
            elif k is None:
                dropped['unclassified'].add(n)
            else:
                dropped['other_state'].add(n)
        return kept

    ordered = sorted(prs, key=lambda p: p['number'])
    split = {pr['number']: refs_of(pr.get('body')) for pr in ordered}
    issue_to_prs, clusters, mentions = {}, {}, {}
    for pr in ordered:                           # declared refs first: they decide the rows
        members = sort_out(pr, split[pr['number']][0])
        if not members:
            continue
        is_cluster = len(members) >= 2
        info = {
            'number': pr['number'],
            'title': pr.get('title'),
            'is_draft': pr.get('isDraft'),
            'mergeable': pr.get('mergeable'),
            'url': pr.get('url'),
            'cluster_members': sorted(members) if is_cluster else None,
            'leader': None if not is_cluster else (
                members[0] if a['--cluster-leader'] == 'primary' else min(members)),
        }
        for n in members:
            issue_to_prs.setdefault(str(n), []).append(info)
        if is_cluster:
            clusters[str(pr['number'])] = sorted(members)
    for pr in ordered:                           # then the mentions: context, never a row or a cluster
        for n in sort_out(pr, split[pr['number']][1]):
            mentions.setdefault(str(n), []).append(pr['number'])
    merged, merged_lookup = merged_work(a['--existing-work-file'], state, issues)
    if untimed:
        print(f'pr-ref-index: {untimed} issue/PR pair(s) had no creation time on one side — '
              'the "PR older than the issue" check was not applied to them', file=sys.stderr)

    json.dump({'issue_to_prs': issue_to_prs, 'clusters': clusters, 'mentions': mentions,
               'mention_only_in_view': sum(len(v) for n, v in mentions.items() if int(n) in in_view),
               'dropped': {k: sorted(v) for k, v in dropped.items()},
               'time_check_skipped': untimed,
               'merged': merged, 'merged_lookup': merged_lookup,
               'lookups': lookups}, sys.stdout, ensure_ascii=False, sort_keys=True)
    sys.stdout.write('\n')


if __name__ == '__main__':
    main(sys.argv[1:])
