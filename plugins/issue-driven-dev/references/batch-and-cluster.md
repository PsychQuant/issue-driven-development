# Batch and Cluster Reference

Single source of truth for **multi-issue invocation** in IDD. Two modes, different semantics — pick by the operation's safety profile.

| Mode | Skills using it | Semantic |
|------|----------------|----------|
| **Batch mode** | `idd-diagnose`, `idd-update`, `idd-comment`, `idd-edit` | Independent per-issue ops looped sequentially. No shared state. |
| **Cluster-PR mode** | `idd-implement`, `idd-verify`, `idd-close` | Multi-issue work sharing one feature branch + one PR. Per-commit `Refs #N` per issue. |
| **Backlog drain** | `idd-all` | Whole pipelines, one issue at a time: an explicit list (`/idd-all #a #b #c`, conflict-class order) or every open issue that is ready (`/idd-all` with no issue, or `rest`; #478; one path for the whole run, #583). See [parallel-orchestration.md](parallel-orchestration.md) and the skill's `## Rest mode`. |
| **One pull request for a named group** | `idd-all` with `--one-pr` | One whole pipeline for the issues a person names (`/idd-all #a #b #c --one-pr`, #914): the first is the main issue, and the cluster forms of `idd-implement`, `idd-verify` and `idd-close` run on its branch. Every issue is checked before the start and before the merge. See [issue-group.md](issue-group.md). |
| _(neither)_ | `idd-issue`, `idd-list`, `idd-report`, `idd-config` | Single-issue or already-multi-by-design. Out of scope. |

Why split: batch is safe when each issue's op is order-independent and idempotent. Cluster-PR is needed when ops produce *correlated artifacts* (commits, PR, verify report) that must stay coherent across the issue group.

---

## Batch mode

### Trigger

Skill receives ≥2 `#NNN` tokens in args before any other flag:

```
idd-diagnose #34 #36 #38              → batch (3 issues)
idd-update #19                         → single
idd-comment #34 #36 --type note --body '...'  → batch (2 issues, --type/--body apply to all)
```

### Execution

```
for each #N in the list (sequentially):
    run the skill's normal single-issue logic on #N
    auto-update phase (each idd-* skill's existing Step) runs per-issue
    capture per-issue outcome (success / abort / skipped)

at end:
    print Aggregate Report (table: #N | outcome | ref to artifact e.g. comment URL)
```

### Failure handling

- **Per-issue abort does NOT stop the batch.** If #36 fails, #34 (already done) is not rolled back; #38 still runs.
- Final Aggregate Report explicitly lists `aborted` issues with reason. User decides remediation per-issue.
- Exception: if a hard pre-flight gate fails (gh auth missing, target repo unreachable), abort the entire batch before iteration.

### Issue selector syntax (v1)

Explicit list only for the batch-mode skills: `#34 #36 #38`. `idd-all` has one form that is not a list, rest mode (no issue, or the word `rest`): `scripts/rest-queue.py` selects every open issue that can run (#478). Selector syntax (`--label needs-update`, `--milestone v2`) deferred to v2 if real workflow demands it. Parsing rule: tokens matching `^#\d+$` before any `--flag` are issue numbers; everything after is flags applied to every issue.

### What batch does NOT do

- Does not parallelize (sequential to keep GitHub API quotas + log readability sane).
- Does not deduplicate the per-issue auto-update step — each issue's body Phase still gets bumped after its op.
- Does not aggregate comments into one — each issue still gets its own comment posted.

---

## Cluster-PR mode

Designed around the real workflow pattern: "I have 7 issues that fall into 2 themes (e.g., Docs + Sanitizer-hardening). I want 2 PRs, not 7." (See archive 2026-04-27.)

### Trigger

`idd-implement` (or `idd-verify` / `idd-close`) receives ≥2 `#NNN` tokens:

```
idd-implement #34 #36 #38              → cluster-PR mode (3 issues, 1 branch, 1 PR)
idd-implement #19                      → single-issue mode (existing v2.27 behavior)
```

### Branch naming

```
BRANCH="idd/cluster-{slug}"
```

`{slug}` resolution priority:
1. `--slug <name>` flag (per-invocation override)
2. Common prefix of all issue titles, slugified, ≤40 chars — when that slug is empty (titles in Chinese, no common prefix), use 3 (#935)
3. Sorted issue numbers joined: `idd/cluster-34-36-38`

Under `/idd-all --one-pr` the branch is the one of the main issue, `idd/<N>-<slug>`, which is already checked out (#914).

### Commits

Each commit MUST include at least one `Refs #N` for an issue in the cluster. Format:

```
fix: tighten URL scheme validation

Refs #34, #36
```

Under `/idd-all --one-pr` the subject of a commit for another issue than the main one ends with `(#80, #82)`: issue numbers only, the main one first, nothing after it. `/idd-all` does not see a `Refs` line in the body when it looks for the work of an issue that was left out later (#914).

Multi-`Refs` is allowed and encouraged when one commit genuinely addresses multiple cluster issues. `Closes`/`Fixes`/`Resolves` trailers remain forbidden (see `idd-implement` rationale).

### PR

One PR per cluster, opened by `idd-implement` (PR path) or whatever phase first triggers PR creation. PR body MUST include:

```markdown
## Cluster

This PR addresses:
- Refs #34 — {issue 34 title}
- Refs #36 — {issue 36 title}
- Refs #38 — {issue 38 title}

(Full closing summary remains per-issue; manual /idd-close after merge writes
the closing comment for each issue in the cluster.)
```

PR title: `cluster: {slug}` (e.g., `cluster: sanitizer-hardening`) so reviewers know it's multi-issue without scrolling.

### Per-skill cluster behavior

| Skill | Cluster semantic |
|-------|------------------|
| `idd-implement` | Single feature branch shared by all cluster issues. Strategy-level TaskList aggregates from each issue's diagnosis Strategy. Each commit tags `Refs #N` (or multiple). Auto-update bumps phase=`implemented` on every cluster issue's body. |
| `idd-verify` | 6-AI Agent Team + Codex see ALL cluster issues' diagnoses + the full PR diff. Verify report is **partitioned per-issue** (one section per #N) so each issue's findings are traceable. Aggregate PASS/FAIL applies to PR as a whole; per-issue findings auto-create follow-up issues as usual. |
| `idd-close` | Refuses if any cluster issue's checklist gate fails. Refuses if PR is unmerged. After merge: writes per-issue closing summary (each summary fetches that issue's commits via `git log -E --grep` with the pattern of `scripts/issue-ref.py`, filtered to PR commits), then closes each issue via `gh issue close`. Phase=`closed` auto-updated per issue. |

### Failure handling in cluster mode

- **Actionability gate withholds one issue** (`idd-implement` Step 0.35: parked, blocked, not diagnosed, a meeting, or not readable): the whole cluster stops before the tree-lock, the branch and any comment, with the verdict of every issue printed. Take the issue out of the list, or clear its reason, and run it again.
- **Implement phase abort** (e.g., one issue's strategy needs human input): stop. Branch + commits already made stay; user finishes manually or restarts cluster.
- **Verify blocking findings**: same as single-issue (auto-fix loop max 2 rounds), but findings span all cluster issues — fix touches the shared branch.
- **Close gate fail on one cluster issue**: refuse close on entire cluster (don't half-close). User edits the failing issue's checklist or fixes the unticked work, then re-runs `idd-close --cluster`.

### Backward compatibility

Single-issue invocation (`idd-implement #19`) behavior is **unchanged**. Cluster mode only triggers on ≥2 `#NNN`. Existing scripts and muscle memory keep working.

---

## Cluster-PR eligibility (when to bundle vs split)

Cluster-PR mode (`/idd-implement #N #M --pr`) bundles multiple issues into one feature branch + one PR. Bundle only when the issues are genuinely related — a reviewer seeing two changes in one PR assumes they connect, and pays cognitive cost hunting for a link that isn't there.

| Criterion | Bundle? | Example |
|-----------|---------|---------|
| Same-file | ✓ | #34, #36 both edit `src/cluster.ts` |
| Same-skill | ✓ | both touch `idd-implement` steps |
| Same-root-issue (chain mode only) | ✓ | `/idd-all-chain #N` auto-emergent spawn |
| Same parent label (e.g. `#47 follow-up`) | ✗ | usually too weak — prefer atomic PRs |
| Same PR review timing | ✗ | bundling saves effort, not review cost |

**Borderline** — same parent label but non-overlapping file/skill: acceptable if the combined review surface is < 50 lines; split into atomic PRs if > 50 lines.

Cluster-PR saves the mechanical cost of opening N PRs — it does **not** reduce per-issue review cost. When in doubt, atomic PRs keep each reviewer's mental model clean.

The same-file row has a program: `scripts/issue-overlap.py` compares the files that the posted Diagnoses of several issues name (#374); an issue without one is not compared. `/idd-all #A #B` asks it before the first issue starts and suggests a cluster PR for each group that overlaps; `idd-implement #A #B` prints its answer. It only suggests, and files that nearly every change touches (CHANGELOG, README, `plugin.json`, `marketplace.json`) do not count.

---

## Cross-references

- [pr-flow.md](pr-flow.md) — PR path resolution. Cluster mode is a precondition that pre-empts the resolution algorithm and forces PR path; full semantics + override notice format in [§ Cluster mode override](pr-flow.md#cluster-mode-override). `--no-pr` / `pr_policy:"never"` colliding with cluster mode trigger an explicit override notice (mirror fork detection), then proceed as PR — no abort, no silent ignore.
- [config-protocol.md](config-protocol.md) — `--target` / multi-repo support. All issues in a cluster MUST share one target repo (cross-repo clusters not supported).
- IDD checklist gate (idd-close Step 0) and PR Gate (Step 1.5) apply per-issue inside the cluster.

## Versioning

- v2.34.0 introduces both modes. Skills not in the table above explicitly document "no batch / cluster support — out of scope" so future contributors don't accidentally add it.
- Selector syntax (`--label`, `--milestone`) reserved for a future minor bump if workflow patterns warrant it.
