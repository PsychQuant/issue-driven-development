#!/usr/bin/env python3
"""pr-ref-index.py — idd-list Step 3.5: which open PR covers which issue (#326).

GitHub numbers issues and pull requests in one sequence, so a `#N` in a PR body
can be another PR. It can also be an issue the listing does not show (closed,
in an open listing). Neither may count toward a cluster: a cluster is two or
more ISSUES OF THE LISTED STATE covered by one PR.

usage:
  pr-ref-index.py --issues-file F --prs-file F --state open|closed|all
                  --repo OWNER/REPO [--cluster-leader lowest|primary]
                  [--max-lookups N]

  --issues-file   Step 2's JSON array (number, state, ...)
  --prs-file      Step 2.5's JSON array (number, title, body, isDraft, mergeable, url)

Each distinct ref is classified once:
  in --issues-file            → issue, state as listed there      (no call)
  an open PR in --prs-file    → pull request                      (no call)
  anything else               → `gh api repos/OWNER/REPO/issues/N` (one call,
                                 cached): `pull_request` key → pull request,
                                 otherwise an issue with `.state`
A ref whose lookup fails, or that falls past --max-lookups (default 100), is
"unclassified": it is left out of cluster detection, named in the output and on
stderr, and never guessed.

stdout (exit 0): one JSON object
  issue_to_prs   {"<issue>": [pr_info, ...]}   pr_info lists sorted by PR number
                 pr_info = number, title, is_draft, mergeable, url,
                           cluster_members (sorted list, or null for a solo PR),
                           leader (issue number, or null for a solo PR)
  clusters       {"<pr>": [issue, ...]}        only PRs with >= 2 members
  dropped        {"pull_request": [...], "other_state": [...], "unclassified": [...]}
  lookups        number of gh calls made
exit 64: bad usage    exit 65: an input file is not the JSON this expects
"""
import json
import re
import subprocess
import sys

PR_REF_RE = re.compile(r'#(\d{1,7})\b')        # <= 7 digits + word boundary
FENCE_RE = re.compile(r'```[\s\S]*?```', re.MULTILINE)
REPO_RE = re.compile(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$')
STATES = ('open', 'closed', 'all')


def die(code, msg):
    print(f'pr-ref-index: {msg}', file=sys.stderr)
    sys.exit(code)


def strip_fenced_code(body):
    """Drop ``` ... ``` blocks so an example `Refs #99` is not read as a ref (#14).
    Inline code is kept: `closes #99` written inline is a real ref."""
    return FENCE_RE.sub('', body or '')


def refs_in_order(body):
    """Issue-looking numbers of a PR body, first appearance first, no #0, no repeats."""
    seen, out = set(), []
    for m in PR_REF_RE.findall(strip_fenced_code(body)):
        n = int(m)
        if n > 0 and n not in seen:
            seen.add(n)
            out.append(n)
    return out


def lookup(repo, n):
    """One REST call. Returns 'pr', 'open', 'closed', or None when it cannot tell."""
    try:
        r = subprocess.run(['gh', 'api', f'repos/{repo}/issues/{n}'],
                           capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if r.returncode != 0:
        return None
    try:
        d = json.loads(r.stdout)
    except ValueError:
        return None
    if not isinstance(d, dict) or d.get('number') != n:
        return None
    if d.get('pull_request') is not None:
        return 'pr'
    state = str(d.get('state') or '').lower()
    return state if state in ('open', 'closed') else None


def parse_args(argv):
    want = {'--issues-file': None, '--prs-file': None, '--state': None, '--repo': None,
            '--cluster-leader': 'lowest', '--max-lookups': '100'}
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


def main(argv):
    a = parse_args(argv)
    issues = load_array(a['--issues-file'], '--issues-file')
    prs = load_array(a['--prs-file'], '--prs-file')
    state, repo, budget = a['--state'], a['--repo'], int(a['--max-lookups'])

    kind = {}                                    # ref -> 'pr' | 'open' | 'closed' | None
    for it in issues:
        s = str(it.get('state') or '').lower()
        if s in ('open', 'closed'):              # listed without a state → looked up like any other
            kind[it['number']] = s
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
        kind[n] = lookup(repo, n)
        if kind[n] is None:
            print(f'pr-ref-index: #{n} not classified — gh api repos/{repo}/issues/{n} '
                  'did not answer', file=sys.stderr)
        return kind[n]

    def listed(k):
        return k in ('open', 'closed') and (state == 'all' or k == state)

    issue_to_prs, clusters = {}, {}
    dropped = {'pull_request': set(), 'other_state': set(), 'unclassified': set()}
    for pr in sorted(prs, key=lambda p: p['number']):
        members = []                             # body order, listed-state issues only
        for n in refs_in_order(pr.get('body')):
            k = classify(n)
            if listed(k):
                members.append(n)
            elif k == 'pr':
                dropped['pull_request'].add(n)
            elif k is None:
                dropped['unclassified'].add(n)
            else:
                dropped['other_state'].add(n)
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

    json.dump({'issue_to_prs': issue_to_prs, 'clusters': clusters,
               'dropped': {k: sorted(v) for k, v in dropped.items()},
               'lookups': lookups}, sys.stdout, ensure_ascii=False, sort_keys=True)
    sys.stdout.write('\n')


if __name__ == '__main__':
    main(sys.argv[1:])
