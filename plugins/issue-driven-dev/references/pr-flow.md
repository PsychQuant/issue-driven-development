# PR Flow Reference

Single source of truth for **PR path** vs **direct-commit path** routing in IDD.

Both `idd-implement` and `idd-all` consume this — both resolve dynamically per invocation. `idd-all` v2.46.0+ derives `(path, interaction)` tuple from the same `pr_policy` config + `--pr/--no-pr` flags (see "idd-all path resolution" section below). v2.40.0–v2.45.0 hardcoded PR path; v2.46.0+ removes that hardcode while preserving the v2.40.0 default for absent config.

## Two paths

| Path | Branch | Push | PR | When |
|------|--------|------|----|----|
| **PR path** | `idd/<N>-<slug>` (feature branch off default) | `git push -u` after each phase | `gh pr create` after verify | Multi-contributor repos, fork contributions, CI gating, code review required |
| **Direct-commit path** | Current branch (typically default) | Optional | None | Solo project, personal marketplace, quick fix where review = noise |

Both paths share IDD discipline: every commit references `#NNN`, no `Closes`/`Fixes`/`Resolves` trailers, `idd-close` enforces checklist gate.

> ⚠️ **Direct-commit path has NO automated auto-close gate** (#151): `idd-verify` Step 0.8 auto-close detection runs only in `--pr` mode, so on the direct-commit path the commit-body writing discipline is the *only* protection against a `close`-keyword-in-body trap landing on the default branch. Default to `Refs #N` for audit references; retroactively audit with `/idd-list --audit-closes`. Full callout: `CLAUDE.md` → Commit Conventions → "Direct-commit path 沒有自動 auto-close gate".

## Resolution algorithm

When `idd-implement` (or any IDD skill that needs to know the path) starts, resolve in this order. **Cluster mode (≥2 `#N` invocations) is a precondition that pre-empts this table — see [Cluster mode override](#cluster-mode-override) below.**

```
1. --pr flag                     → PR path (per-invocation)
2. --no-pr flag                  → direct-commit path (per-invocation)
3. Repo is a fork                → PR path (forced — no push to upstream)
4. Config: pr_policy = "always"  → PR path
5. Config: pr_policy = "never"   → direct-commit path
6. Config: pr_policy = "ask"     → AskUserQuestion (explicitly set)
7. Default (no config / field absent, not fork) → consumer-specific:
   - idd-implement → AskUserQuestion (treat absent as ask)
   - idd-all       → PR path, unattended (v2.40.0 backward-compat default; protects /loop callers)
```

> **Why idd-implement and idd-all diverge on absent config**: idd-implement is invoked single-issue per-call, often interactively — defaulting absent to `ask` is fine, the user is already at the prompt. idd-all is the orchestrator typically called by automation (`/loop`, scheduled cron). Defaulting absent to `ask` would hang fire-and-forget callers. The divergence is intentional; both consumers honor explicit `pr_policy` values identically.

### Why fork detection forces PR path

Forks have no push permission to upstream. Direct-commit would commit to the fork's default branch with no path back to upstream. PR is the only meaningful contribution route.

Detection:

```bash
IS_FORK=$(gh repo view "$GITHUB_REPO" --json isFork -q .isFork)
```

If `true`, override `pr_policy` regardless of config — print one-line notice ("repo is a fork → PR path enforced") and proceed.

### Cluster mode override

Cluster mode — any IDD skill invoked with **≥2 `#N` arguments** (`idd-implement`, `idd-verify`, `idd-close`) — is a multi-issue mode where all cluster issues share one feature branch + one PR.

**Path resolution is `idd-implement`'s job** — it is the only skill that resolves PR-vs-direct-commit. For `idd-implement`, cluster mode is a precondition that pre-empts the [Resolution algorithm](#resolution-algorithm) above and **forces PR path**, with the same explicit override semantics as fork detection. `idd-verify` / `idd-close` are cluster-aware but operate on the cluster's already-existing PR — they consume the path decision, they don't make it.

**Why pre-empt**: a cluster is one reviewable unit (1 feature branch + 1 PR + cross-issue scope). Direct-commit on a cluster would either (a) commit N issues' changes to current branch (typically default) with no PR review gate — i.e., stacked half-isolated changes on default branch — or (b) lose the "one-PR-spans-N-issues" semantic. Both defeat cluster's purpose.

**Override notice**: when `--no-pr` or `pr_policy = "never"` collides with cluster mode, Phase 0.5 prints (mirror fork detection):

```
→ cluster mode (N issues) → PR path enforced (overriding --no-pr / pr_policy=never)
```

Then proceeds as PR path. **No abort, no silent ignore** — the flag is acknowledged but cannot satisfy cluster's contract. User stays informed; future single-issue invocation restores `--no-pr` / `pr_policy:"never"` honoring.

**Fork + cluster co-occurrence**: both pre-emptions independently force PR path — they are not mutually exclusive. When repo is a fork AND cluster mode is invoked AND `--no-pr` (or `pr_policy=never`) is set, Phase 0.5 prints **both** notices (cluster override first, then fork) and proceeds as PR path. There is no precedence question to resolve: both pre-emptions reach the same destination (PR path), they just each independently announce their own reason.

**Why not abort**: cluster's typical caller is `idd-implement #34 #36 #38 --pr` (explicit). The `--no-pr` collision case is rare (user with `pr_policy:"never"` config who happens to run cluster). Aborting would block legitimate work; the override notice lets work proceed while making the precedence visible.

**Single-issue invocation behavior is unchanged** — the cluster carve-out only fires on ≥2 `#N`. Backward compatibility preserved.

#### Feature-branch + cluster + direct-commit — rejected case (v2.70.0+, #100 Finding 1)

PR #99 (#96 implementation, Option A) chose to unconditionally force PR for cluster mode, regardless of the starting branch. Devil's Advocate during verify flagged that the "force PR" rationale (stacked half-isolated changes on default branch) **only holds when the user starts from the default branch**. On a non-default feature branch, cluster direct-commit just stacks N `Refs #N` commits on that feature branch — a legitimate workflow (one local feature tracking N issues, shipped as one PR later).

The alternative was **Option B** (branch-context-gated cluster direct-commit): if current branch != default branch, honor `--no-pr` / `pr_policy=never`; otherwise force PR as today. This issue confirms **Option A is final**:

| Aspect | Option A (current) | Option B (rejected) |
|--------|--------------------|--------------------|
| Contract simplicity | Cluster → PR. Uniform regardless of branch context. | Cluster → PR if default branch, else direct-commit. Two paths. |
| Override notice | One wording, mirrors fork detection | Two wordings depending on branch context |
| `git symbolic-ref` dependency | None | Required (detached HEAD / merge-state edge cases) |
| Cluster-on-feature-branch frequency | Rare (most cluster invocations are explicit `--pr`) | Same rare frequency, but now requires branch-context check overhead |

**Recommendation**: keep Option A. The feature-branch direct-commit workflow remains viable for **single-issue** invocations (which honor `--no-pr` / `pr_policy=never`). Users who want cluster-on-feature-branch direct-commit pattern can: (a) run cluster as PR + cherry-pick or rebase to feature branch post-merge, or (b) run N atomic single-issue `--no-pr` invocations on the feature branch.

If cluster-on-feature-branch direct-commit becomes a common pattern (not anticipated based on current usage), revisit Option B in a future issue. Until then, contract simplicity wins.

Cross-reference: full cluster semantics in [batch-and-cluster.md](batch-and-cluster.md).

### `pr_policy` config field

Add to `.claude/issue-driven-dev.local.json`:

```json
{
  "github_repo": "owner/repo",
  "pr_policy": "always" | "never" | "ask"
}
```

| Value | Meaning |
|-------|---------|
| `always` | Every `idd-implement` opens a feature branch + PR. Same path resolution as `idd-all` with `--pr` or `pr_policy: always`. |
| `never` | Every `idd-implement` commits to current branch, no PR. Suits solo repos. |
| `ask` | First-time `AskUserQuestion`; subsequent invocations within the same conversation reuse the answer. **Default when field absent.** |

`pr_policy` is per-config (cascading walk-up applies). Per-issue overrides via `--pr` / `--no-pr` flags.

## PR path execution

### Branch naming

```bash
N=42  # issue number
TITLE=$(gh issue view "$N" --repo "$GITHUB_REPO" --json title -q .title) || exit 1
# the one place that makes the name (#935); it exits non-zero for a blank title, which was lost on the way
BRANCH=$(printf '%s\n' "$TITLE" | python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/lib/branchname.py" make "$N") || exit 1
```

Example: issue #42 titled "Fix login button race condition" → `idd/42-fix-login-button-race-condition`. The slug keeps ASCII letters and digits, at most 40 characters. A title without any (「修正匯出時的錯誤」) gives `idd/42`, without a `-`; 「修正 PDF 匯出」 gives `idd/42-pdf`. Every step that looks for the branch of an issue reads both forms. `idd/42-` is what such a title gave before #935; a run that is on it goes on, and its push is accepted. `idd-all` and `idd-implement` ask `branchname.py pick` for the name: the same one, or `idd/42-` when the title has no slug and only that branch, here or on origin, has commits of its own; when `idd/42` has some too it stops, and a person says which one is gone on with.

### Branch creation

Pre-conditions:
- Working tree clean (`git status --porcelain` empty). `/idd-all` leaves three things of IDD out: `.claude/.idd/state/`, a `.claude/.idd/local.json` that git does not track, and files that git does not track below `.claude/.idd/attachments/issue-<N>/` (#904)
- On default branch (`gh repo view --json defaultBranchRef -q .defaultBranchRef.name`)

If branch already exists:
- `idd-all` asks nobody (#391): `scripts/take-branch.sh` uses an empty one again, goes on with one that has unmerged commits, and makes `${BRANCH}-2` next to the leftover of a merged pull request; its header lists the rows
- `idd-implement` run directly: AskUserQuestion: checkout existing / create `${BRANCH}-2` suffix / abort

```bash
git checkout --no-overwrite-ignore -b "$BRANCH"
```

### Concurrent-session isolation (a folder of its own) — #947

The shared working tree is single-occupant. When two `/idd` sessions run against the same clone, in-tree branch switching collides: the second session's branch acquisition pulls the tree out from under the first, and any "clear the tree first" step (`git stash` + `git checkout`) **parks the first session's uncommitted/untracked WIP** — silent data loss. Reproduced live (ai_martech_global_scripts #941↔#942): a concurrent session manually stashed + branch-switched a tree that held another session's WIP, yanking it. Note the root cause was **agentic** — the documented clean-tree abort below already prevents the flow from yanking; the collision came from a session manually clearing the tree to "make room".

> **Normative as of v2.85.0 (#183)** — this isolation is no longer "remember to prefer a folder of your own." `idd-implement` **Step 0.4** runs `scripts/idd-tree-lock.sh acquire` *before* path resolution: the first session holds the shared tree (direct-commit, zero tax); a session that finds the lock held by another **live** session moves into a standalone clone of its own automatically (`scripts/idd-clone.py`, #488). The rules below describe the floor the lock mechanizes. Full contract: [`worktree-isolation.md`](worktree-isolation.md) § Tree-lock. Companion FM-2 defense: the #184 merge-completeness gate (escalated sessions branch+merge).

**Rules (PR path):**

1. **Give the session a folder of its own, not an in-tree `checkout -b`.** The folder is a standalone clone, not a git linked worktree: since #480 the spec preflight stops in a linked worktree, because Spectra writes into the main working tree from one (#839).
   ```bash
   CLONE=$(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/idd-clone.py" create "$N" --repo-root "$CWD" | tail -1)
   [ -n "$CLONE" ] && [ -d "$CLONE" ] || exit 1   # the reason is on stderr (exit codes: worktree-isolation.md § Standalone clone)
   # → .claude/worktrees/clone-<N>/ of the main folder, on origin's default branch at what origin has
   CWD="$CLONE"   # all subsequent git/gh ops reuse the existing `git -C "$CWD"` plumbing; Spectra commands run after `cd "$CWD"`
   # cleanup: idd-close Step 6.7 (`idd-clone.py cleanup <N>`), only when everything in the clone is on origin
   ```
   The existing `--cwd` cross-repo substitution (`git -C "$CWD"`) already routes every downstream step to the clone — no other step changes. Files the main folder holds without tracking them (e.g. a gitignored `00_principles` symlink) are not in a fresh clone; provide them via a repo-level setup hook if the run's tests need them, otherwise those tests skip (acceptable for codegen-only helpers).

   A git linked worktree from `scripts/idd-worktree.sh` still serves three kinds of work, and only those: a repository the account cannot write to, a repository whose owner keeps no specs, and work that runs none of `idd-implement`, `idd-plan`, `idd-all` and `idd-all-chain`. The list and its reasons: [`worktree-isolation.md`](worktree-isolation.md) § Linked worktree 還適用於哪些工作. Worktrees that exist already, the old `.git/idd-worktrees/*` ones included, keep working as worktrees; `scripts/idd-workdirs.py list` shows every one.

2. **The clean-tree + on-default abort guard is the floor — never bypass it by manually clearing the tree.** A session MUST NOT `git stash` / `git checkout` a shared working tree that may hold another session's WIP to "make room" for its own branch. If the tree is dirty or on another `idd/*` branch: work in a folder of its own (rule 1), or abort and let the human decide — do **not** stash-and-switch.

3. **Single-occupant fallback.** Where no clone can be made, the documented clean-tree/on-default abort stands: refuse rather than yank.

### The next issue needs a pull request that cannot be merged yet (#907)

The pull request of #M is verified and has to wait (merges are paused for a release, or a gate waits for a person), and #N builds on it. `/idd-all` makes every branch from the default branch and does not stack one on another. #N can be done up to its implementation by hand, in this order; when the wait is short, waiting is simpler.

1. Start the branch of #N at the branch of #M, and keep the commit id it prints. #M may get more commits later; this one stays the right one.
   ```bash
   git checkout --no-overwrite-ignore -b 'idd/<N>-<slug>' 'idd/<M>-<slug>' && echo "start: $(git rev-parse HEAD)"
   ```
2. `/idd-diagnose #N`, then `/idd-implement #N --pr --pr-by-caller`: it commits on this branch, and does not push or open a pull request.
3. Stop there. **Before the rebase, no verify, no push, no pull request and no `/idd-all #N`**: they all measure from the default branch, so the changes of #M would be reviewed as those of #N, and the close stage refuses commits that do not cite `#N`.
4. When the pull request of #M is merged, take its commits out. It was merged as one new commit, so merging the default branch into this one does not do it.
   ```bash
   git fetch -q origin '<default>' && git rebase --onto 'origin/<default>' '<START>' 'idd/<N>-<slug>' \
     && git log --format='%h %s' 'origin/<default>..HEAD'
   ```
   `<START>` is the commit id of step 1. The list must hold only commits of #N, each citing `(#N)`. On a conflict, solve it and `git rebase --continue`, or go back with `git rebase --abort`. `git rebase` has no `--no-overwrite-ignore`: it writes over a file git ignores here when the default branch now tracks it.
5. Go on from verify: `/idd-verify #N --branch idd/<N>-<slug>`, then the push and the pull request as below. `/idd-all #N` also goes on with this branch; it diagnoses again first when the Diagnosis no longer holds, for one when the body of the issue changed after it (#350).

When the pull request of #M is closed without a merge, #N loses what it was built on: diagnose #N again before anything else. Not in a Claude Code cloud session: the commits of step 2 are only local, and the container disappears. Several issues that may share one pull request are `/idd-all-chain`'s case, not this one.

### PR creation (after verify PASS)

Put your own text in place of the three `{…}`, as it is meant to be read: the end word of these here-documents is quoted, so the shell runs and replaces nothing in it, and backticks, `$` and quotes need no escape (#1027). No line of a text may be exactly `IDD_PR_TEXT`; that line would end it there. A text left as it is in the template stops the block before the push. This template is for a pull request opened by hand for one issue: `/idd-all` writes its own body from the verify gate result and merges in its close stage (#392), and `idd-implement` Step 5.5 has its own block, for a cluster as well.

```bash
PRT_DIR=$(mktemp -d) && trap 'rm -rf "$PRT_DIR"' EXIT || exit 1
cat > "$PRT_DIR/summary" <<'IDD_PR_TEXT' || exit 1
{from issue title + diagnosis Strategy}
IDD_PR_TEXT
cat > "$PRT_DIR/verification" <<'IDD_PR_TEXT' || exit 1
{verify report summary — link to the verify comment of the issue}
IDD_PR_TEXT
cat > "$PRT_DIR/related" <<'IDD_PR_TEXT' || exit 1
{follow-up issues, if any}
IDD_PR_TEXT
for T in summary verification related; do
  case "$(cat "$PRT_DIR/$T")" in "{"*"}") echo "STOP: the $T is still the text of the template; nothing was pushed" >&2; exit 1 ;; esac
done
grep -q '[^[:space:]]' "$PRT_DIR/summary" || { echo "STOP: the summary is blank; nothing was pushed" >&2; exit 1; }
PR_SUMMARY=$(cat "$PRT_DIR/summary") && PR_VERIFICATION=$(cat "$PRT_DIR/verification") && PR_RELATED=$(cat "$PRT_DIR/related") || exit 1
# The title is somebody else's text: from gh into the variable, never typed into a command
PR_TITLE=$(gh api "repos/$GITHUB_REPO/issues/$N" --jq .title) && [ -n "$PR_TITLE" ] || exit 1

# Only variables in this one. It does not stand inside $( ): bash 3.2 takes a quote there for the start of a string
cat > "$PRT_DIR/body" <<EOF || exit 1
Refs #${N}

## Summary
${PR_SUMMARY}

## Verification
${PR_VERIFICATION}

## Checklist
- [x] Diagnose
- [x] Implement (${COMMIT_COUNT} commits)
- [x] Verify
- [x] **Verify-gated**: verify PASS — ready to merge → after merge, run /idd-close to finalize this issue (manual gate + closing summary; no auto-close trailer)

## Related
${PR_RELATED}

---
Generated by IDD. **Do NOT add a GitHub close trailer** (Closes/Fixes/Resolves) — IDD discipline requires /idd-close after merge (by hand, or by /idd-all's close stage) to enforce checklist gate + closing summary.
EOF

git push -u origin "refs/heads/${BRANCH}:refs/heads/${BRANCH}" \
  || { echo "STOP: git push failed (git's reason is above); no pull request was opened" >&2; exit 1; }

# The title and the body of a pull request pass the same gates as an issue (#832): $SCRUB_LEVEL is resolved per
# rules/privacy-scrubbing.md in this same tool call. Exit 10 or more: the wrapper refused the text; below 10: gh failed.
bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" pr-create --title "$PR_TITLE" --body-file "$PRT_DIR/body" \
    --base "$DEFAULT_BRANCH" --head "$BRANCH" --repo "$GITHUB_REPO" --scrub-attested "$SCRUB_LEVEL"
```

### Forbidden in PR body

`Closes #N`, `Fixes #N`, `Resolves #N` trailers — same reason as commit messages: they bypass `idd-close`'s checklist gate. PR body uses `Refs #${N}` only.

## Direct-commit path execution

### Branch decision

Stay on current branch. Typically the default branch (`main`/`master`), but IDD does not enforce this — if the user is already on a working branch, respect it.

Print one-line notice at start: `direct-commit path → committing to ${CURRENT_BRANCH}, no PR`.

### Push policy

`idd-implement` does not auto-push on direct-commit path. The user controls when to push (could be after multiple issues, or never if local-only).

`idd-close` does not push either. Pushing is an out-of-band concern in this path, with one exception: `/idd-all`'s close stage pushes the default branch after a clean verify, only when every outgoing commit references the issue and none carries a close keyword (#392, `skills/idd-all/SKILL.md` Phase 5c).

### Commit format

Identical to PR path: `<type>: <description> (#NNN)`, no auto-close trailers.

## Interaction with `idd-close`

`idd-close` queries open PRs referencing the issue:

```bash
# #683: under a name the repository no longer has (renamed, transferred) a search answers zero results, no error
CUR=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/repo-current.py" --repo "$GITHUB_REPO") && [ -n "$CUR" ] && GITHUB_REPO="$CUR"
OPEN_PRS=$(gh pr list --repo "$GITHUB_REPO" --state open \
    --search "in:body \"#${N}\" OR in:body \"Refs #${N}\"" \


    --json number,url,headRefName)
```

> ⚠ **`in:body "#N"` 不是精確比對**（#293 / #305）——它會誤中跨 repo 引用（`codex-pro#7` → `#7`）與無關的 PR。search 只能當粗篩，判定必須照 [`references/pr-issue-matching.md`](pr-issue-matching.md) 在 client 端精篩，並檢查 PR 不早於 issue。

Decision:

| Path taken in implement | Open PR found? | `idd-close` behavior |
|-------------------------|----------------|---------------------|
| PR path | Yes, unmerged | **Refuse close** — print PR URL, instruct user to merge first (`gh pr merge <N>`) |
| PR path | Yes, merged (closed PR with merged=true) | Proceed — post closing comment + close issue |
| PR path | No PR found | Warn but proceed (user may have abandoned / closed PR; respect explicit close) |
| Direct-commit path | (typically none) | Proceed — same as today |

The check is signal-based, not state-based: if a PR ref exists, IDD assumes PR path was used and gates accordingly.

## Decision matrix: which path?

| Situation | Recommended path | Rationale |
|-----------|------------------|-----------|
| Solo developer, own repo, single contributor | `never` | Review = noise; trust your own commits |
| Personal marketplace (psychquant-claude-plugins style) | `never` | Same as above |
| Open-source own repo with external contributors | `always` | PR signals intent and gives CI a chance |
| Fork of someone else's repo | `always` (auto, fork-detected) | No push to upstream; PR is the only route |
| Work repo with mandatory review | `always` | Compliance |
| Mixed personal/team repo | `ask` | Decide per issue |

## `idd-all` path resolution (v2.46.0+)

`idd-all` consumes `pr_policy` per the **same precedence chain as `idd-implement`** for explicit values; the orchestrator's `interaction` axis (`attended` vs `unattended`) is derived from the same source so a single `pr_policy` value drives both. The one intentional divergence is on absent config (no file or no field) — see "Why idd-implement and idd-all diverge on absent config" above.

| Resolved | `(path, interaction)` | When |
|----------|----------------------|------|
| `--pr` flag | `(PR, unattended)` | Explicit override; matches v2.40.0 default + `/loop` automation |
| `--no-pr` flag | `(direct-commit, attended)` | Explicit HITL override; overridden with a notice in a Claude Code cloud session |
| Claude Code cloud session (#416) | `(PR, attended)` when `CLAUDE_CODE_SESSION_ATTENDED=1`, else `(PR, unattended)` | Before the fork probe and `pr_policy`; the run stops at verified as with `--review`. `--in-chain` is refused there |
| Fork detected | `(PR, unattended)` | Always — overrides `pr_policy: never` |
| `pr_policy: always` | `(PR, unattended)` | Config-driven |
| `pr_policy: never` | `(direct-commit, attended)` | Config-driven HITL |
| `pr_policy: ask` (explicitly set) | first answer locks both axes | Interactive prompt via `AskUserQuestion` (Claude tool) |
| `pr_policy` absent (no config / field missing) | `(PR, unattended)` | v2.40.0 backward-compat default; `/loop` callers never hang |

**Why "two axes from one source"**: a `(PR, attended)` mix would mean opening a PR but pausing on every sub-skill prompt — defeats automation on a local machine, where no rule produces it. A `(direct-commit, unattended)` mix would mean fire-and-forget commits to whatever branch the user happened to be on — too dangerous. The two paired tuples cover the real-world use cases (`/loop` automation vs solo HITL); orthogonal flags would just multiply the failure modes. If a future use case demands a mixed tuple, an explicit `--attended/--unattended` flag can be added without restructuring this contract.

**`(PR, attended)` in a cloud session (#416)**: the person is there (web or mobile) but the container is temporary, so the work has to leave it as a pushed branch and a pull request while the sub-skills keep asking. Both axes still come from one source, `scripts/lib/cloud-session.sh`; a missing attended signal means `unattended`, because the questions of an attended run never time out. Full contract: [`claude-code-remote-tools.md`](claude-code-remote-tools.md).

**End of the run (#392)**: in both tuples, a clean verify gate leads to the close stage — `(PR, …)` squash-merges the PR after the CI, auto-close-trap and squash-message guardrails pass; `(direct-commit, …)` pushes only when the current branch is the default branch, after scanning the outgoing commits for close keywords — and then runs `/idd-close` with the `ORCHESTRATED BY /idd-all` directive. After it merged the PR, `(PR, …)` also deletes the run's branch, on the remote and in the clone, unless the run carries `--keep-branch` or the config sets `merged_branch: keep` (#644). `--review`, `--in-chain` and a Claude Code cloud session (#416) stop at verified. Details: `skills/idd-all/SKILL.md` Phase 5c.

**Rest mode (#583)**: `/idd-all` without an issue resolves the tuple once, by the same table, and every issue of the run takes it. `pr_policy: ask` asks once, for the whole run. A tuple that was downgraded because ralph-loop is missing starts no rest run.

**Resolved-tuple notice**: `idd-all` MUST print one line before any state-mutating action, e.g. `→ Path: direct-commit (attended) — pr_policy=never`. The notice line cites the precedence reason (flag, fork, or config) so the user can see which gate fired.

## Why this lives in references, not in each SKILL.md

Three skills consume this contract (`idd-implement`, `idd-all`, `idd-close`). Inlining would mean three copies that drift. References file = one canonical definition; SKILLs link here.
