# Agent Routing Reference

Single source of truth for **how `issue-driven-dev` integrates with `idd-route`** to recommend / record / finalize agent routing decisions across the IDD lifecycle.

This is the consumer-side contract; the binary impl lives in [`PsychQuant/idd-route-swift`](https://github.com/PsychQuant/idd-route-swift).

---

## Why this exists

Yesterday's #98 (Claude IDD, 3 round trips, 2 P1 caught) vs today's #111 (Codex implement, 1 commit, 0 blocking, 8 follow-ups) showed each agent has consistent strengths/weaknesses but the right call depends on issue features × observed track record. Static rubrics can't keep up — need data-driven recommendation that learns over time.

`idd-route` solves this by recording every IDD verify outcome to JSONL, aggregating by `(agent, complexity, scope_class)` bucket with exponential decay (recent decisions weight more), then recommending the best agent for new issues. Falls back to a static heuristic rubric on cold start (< 5 data points).

---

## Lifecycle integration

```
idd-diagnose  ─→  ~/bin/idd-route recommend ...
                  └─→ inject "Recommended Agent" section into diagnosis comment
                  └─→ user accepts or overrides (delegation choice is theirs)

idd-implement (Claude OR external agent — out of routing scope)
                  └─→ commits land via PR or local

idd-verify    ─→  ~/bin/idd-route record ... --outcome in_review
                  └─→ <repo>/.claude/.idd/routing-stats.jsonl (+ global mirror)

idd-close     ─→  ~/bin/idd-route update-outcome ... --outcome merged|abandoned
                  └─→ append new record (jsonl is append-only; original in_review stays for audit)
```

---

## Hard binary requirement: `~/bin/idd-route`

- Skills check binary existence with `command -v idd-route`
- If missing: log `idd-route not installed; recommendation skipped` to stderr, **proceed without recommendation** (don't break IDD flow)
- Install via:
  - Recommended: `claude plugin install idd-route@issue-driven-development` (auto-downloads via wrapper)
  - Manual: `cli-tools:cli-install PsychQuant/idd-route-swift`

---

## Step-by-step: when each skill calls idd-route

### `idd-diagnose` Step 3.7: Recommend

Runs after Step 3.5 (Complexity Assessment) and before Step 4 (Confirm + Routing).

The block in `skills/idd-diagnose/SKILL.md` Step 3.7 is the one to copy; this file does not repeat it. Three of its values are filled in at the start of the block by the session that runs the diagnosis, not by a program: the Complexity of the diagnosis, the estimate of the changed lines, read from its Strategy, and the signals (words of the controlled vocabulary, see below). When one is missing or has the wrong shape, the binary is not called and one line names it. The call is `idd-route recommend` with the stats file of the working tree, the global stats file, the Complexity, that estimate, the signals and the candidates. The block prints what the binary answers and then its exit code: 0 is a recommendation from recorded rounds, 3 is the static fallback, anything else is an error. On 0 or 3 the diagnosis comment gets a `### Recommended Agent` section.

The candidates are the agents recorded in the two stats files, one name for each version family of the binary, printed by [`scripts/route-candidates.py`](../scripts/route-candidates.py) (#950). No list of models is kept anywhere: a new model becomes a candidate with its first record. When no codex or no Claude agent is recorded, `codex-xhigh` or `claude` stands for that side, for the static rubric. `/idd-route:recommend` uses the same script.

User can accept or ignore. The routing recommendation is informational, not binding.

### `idd-verify` Step 5d: Record

Runs after Step 5c (Routing decision based on findings) and before Auto-Update.

In a clone made by `scripts/idd-clone.py` (#488, [`worktree-isolation.md`](worktree-isolation.md) § Standalone clone) neither this step nor the close step calls `idd-route`: each prints one line that begins `routing outcome not recorded: this run is in a standalone clone`. The blocks in the two skills are the ones to copy.

The block in `skills/idd-verify/SKILL.md` Step 5d (between `# >>> routing-record` and `# <<< routing-record`) is the one to copy; `scripts/tests/verify-routing-record/test.sh` runs it as written under bash and zsh (#434). It is one call of [`scripts/routing-record.py`](../scripts/routing-record.py), which hands the record to `idd-route record --outcome in_review`. Every value has one source, and the list is closed:

| Value | Source |
| --- | --- |
| agent | Given by the session that runs the round (`ROUTE_AGENT`): who implemented the change this round reviewed. A Claude session gives the model id, Codex gives `codex-<effort>`. The helper puts it in lower case and writes a two-digit version with a dot (`claude-opus-5-5` becomes `claude-opus-5.5`), the form `idd-route` groups by version family. Commits do not say who implemented a change, so nothing is guessed from them. |
| signals | Given by the session (`ROUTE_SIGNALS`), chosen from the controlled vocabulary; comma separated; may be empty. |
| complexity | The `### Complexity` of the latest trusted Diagnosis comment, read by `idd_parse_complexity`. Only `Simple`, `Plan` and `Spectra` are recorded. |
| scope | The round's `diff.patch`: its files, and the added and removed lines inside its hunks. |
| round trips | The comments on the issue that open with a verify report heading for the issue or with a pointer heading (`## Verify (…`, for example `## Verify (via PR #50)`). Only comments by an author who can write to the repository, or by the account running the pipeline, are counted (the rule of the Diagnosis). Counted on the issue in every mode: a PR-mode round leaves one pointer on the issue. This round's report is posted before the step, so it is counted. |
| blocking, medium, low, followups | The findings tables of the round's report as GitHub renders them, read with the reader `verify-gate.py` uses. blocking: rows whose Action is `Blocking`. followups: rows whose Action is `Follow-up`. Rows of `In-scope fix`, `Follow-up` and `Needs decision` are also counted by Severity: `LOW`, `P3` and `INFO` as low, every other level as medium (`idd-route` has no higher field for a finding that does not block). `Rejected` rows are in no count. Lines of the report that only hold one of those words are not findings. |
| recorded-by | `idd-verify-` and the version in this plugin's `plugin.json`. |

When a value cannot be read, the helper writes nothing and prints one line that begins `routing outcome not recorded:` with the reason; the verify round goes on. A count that cannot be read is never recorded as 0. `idd-route`'s own messages are shown. In a cluster round the record is for the issue the step runs for, with the counts of the whole report.

### `idd-close` Step 5: Update outcome

Runs after Step 4 (Publish + close issue).

```bash
if command -v idd-route &>/dev/null; then
  STATS="$REPO_PATH/.claude/.idd/routing-stats.jsonl"

  # Outcome — the rows of idd-close Step 4.5 (#601); nothing is written when a row says so:
  #   - the issue's PR was merged → merged
  #   - the issue's PR is open or closed without a merge → abandoned
  #   - the PR's state could not be read → write nothing (unreadable is not unmerged)
  #   - no PR, a commit on origin's default branch names the issue → merged (direct-commit path)
  #   - no PR, no such commit → abandoned (closed without a change, e.g. wontfix)
  #   - ... and scripts/no-repo-change.py says the work is done and left no change (#866) → write nothing
  #   - no PR, origin's default branch could not be read → write nothing
  #   - no PR seen, but git log failed or the clone is shallow → write nothing
  #   - the lookup of merged PRs failed and no commit names the issue → write nothing
  #   - issue reopened later → reverted (rare; not handled here)
  # `gh pr view --json` has no `merged` field; read `state` (MERGED / OPEN / CLOSED).
  OUTCOME=""
  if [[ -n "$PR_NUMBER" ]]; then
    PR_STATE=$(gh pr view "$PR_NUMBER" --repo "$REPO" --json state -q .state 2>/dev/null) || PR_STATE=""
    case "$PR_STATE" in
      MERGED) OUTCOME="merged" ;;
      OPEN|CLOSED) OUTCOME="abandoned" ;;
    esac
  else
    : # the commits on origin's default branch decide — the block in skills/idd-close/SKILL.md Step 4.5 is the one to copy
  fi

  [[ -z "$OUTCOME" ]] || idd-route update-outcome \
    --stats-file "$STATS" \
    --issue "$ISSUE_NUMBER" --issue-repo "$REPO" \
    --outcome "$OUTCOME"
fi
```

This appends a new record (jsonl is append-only). Original `in_review` record from `idd-verify` stays for audit. Recommendation engine reads the latest matching record per issue.

> **NOTE**: `update-outcome` ships in `idd-route-swift` v0.3.0 (P2 of plan). Until then, `idd-close` skips this step gracefully.

---

## Signal extraction

The `--signals` flag drives both static-heuristic scoring and bucket routing. Skills should extract signals from issue body + diagnosis using the controlled vocabulary documented in [`idd-route/references/signal-vocabulary.md`](../../idd-route/references/signal-vocabulary.md).

Example signals to detect:

- `explicit_acceptance` — issue body has structured "Suggested fix" or "Acceptance criteria" section
- `single_handler` — diagnosis identifies one function/handler as the sole change site
- `cross_repo` — touches submodule or sibling repo
- `breaking_change` — caller-visible contract change (label `breaking-change` or body explicit)
- `requires_changelog` — change warrants CHANGELOG.md entry

Detection is heuristic; false positives are OK (signal vocabulary is informational at the warm-state recommendation level).

---

## Disable / opt-out

| Mechanism | Effect |
|-----------|--------|
| `~/.cache/idd-route/disabled` flag file | Skills skip all `idd-route` calls entirely |
| `<repo>/.claude/idd-route.json` `{"enabled": false}` | Per-project skip |
| `~/.cache/idd-route/config.json` `{"global_mirror": false}` | Per-machine: don't mirror to global |
| Uninstall `idd-route` plugin (binary missing) | Skills auto-skip with stderr log |

---

## Cross-references

- [`idd-route/CLAUDE.md`](../../idd-route/CLAUDE.md) — plugin design + 3-tier config injection
- [`idd-route/references/signal-vocabulary.md`](../../idd-route/references/signal-vocabulary.md) — controlled vocabulary
- [`idd-route/references/static-heuristic.md`](../../idd-route/references/static-heuristic.md) — cold-start fallback rubric
- [`PsychQuant/idd-route-swift`](https://github.com/PsychQuant/idd-route-swift) — binary source + JSONL schema spec

---

## Versioning

- v2.38.0 introduces this integration. Pre-v2.38 users (or users who don't install `idd-route` plugin) get unchanged IDD flow.
- `idd-route` binary version is pinned via `binaries.idd-route.version` in `idd-route` plugin's `plugin.json`. Bump independently.
