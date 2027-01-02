# Config Resolution Protocol

This file is the single source of truth for how every `idd-*` skill resolves the **target GitHub repo** and related settings.

All `idd-*` skills MUST follow this protocol. Where individual skill SKILL.md files refer to "reading `.claude/issue-driven-dev.local.json`", they implicitly mean the algorithm here.

## Why this exists

Issue-driven development frequently runs in monorepos or nested project structures where:

- Different sub-packages have different upstream GitHub repos
- The same directory might want to send issues to **multiple** repos depending on the issue topic
- Sometimes the user wants a one-off override without changing config

A single `cwd-only` config check is insufficient. This protocol defines three composable mechanisms.

## Five mechanisms (priority order)

When an idd-* skill needs to determine the target repo, it walks this priority list and uses the first match:

```
1. --target <owner/repo> flag     ← runtime override (per invocation)
2. ask_each_time + candidates     ← runtime menu (from config)
3. Predicate match (when clauses) ← auto-pick candidate or group by context
3.5 Submodule boundary (#162)     ← cwd inside a submodule → its own origin
                                     overrides the parent config's github_repo
                                     (unless "submodules": "off"); never silent
4. Cascading config (walk up)     ← static routing by directory
5. git remote fallback            ← last resort, with prompt
```

In addition, **groups** (multi-repo cross-linked issue creation) are an orthogonal feature that may be triggered at mechanism 2 or 3, regardless of which routing layer applied.

### Mechanism 1: per-invocation override flag

Skills accept a runtime flag to override target resolution for one invocation:

| Skill | Flag | Accepted values |
|-------|------|-----------------|
| `idd-issue` | `--target` | `owner/repo` OR `group:<label>` (groups only meaningful for idd-issue) |
| `idd-list`, `idd-diagnose`, `idd-update`, `idd-verify`, `idd-close`, `idd-implement`, `idd-edit`, `idd-report` | `--repo` | `owner/repo` only |
| `idd-comment` | `--repo` | `owner/repo` only — `--target` already means "link target issue" |

```bash
/idd-issue --target PsychQuant/foo
/idd-issue --target group:cross-package-bug
/idd-list  --repo owner/monorepo
/idd-diagnose #42 --repo PsychQuant/bar
```

**Behavior**:
- Use the value directly for this invocation
- Do NOT write back to config
- Do NOT trigger the AskUserQuestion menu
- This is a one-off — the next invocation goes back to normal resolution

**Why two flag names**: only `idd-issue` resolves to a group (vs. a single repo). Sibling skills always operate on one repo, so `--repo` is more natural and avoids collision with `idd-comment`'s pre-existing `--target` (link target). The semantic intent is identical — both are "use this repo, ignore config for this invocation."

### Mechanism 2: Candidates list (`ask_each_time`)

A single config can list multiple candidate repos. When `ask_each_time: true`, the skill always prompts.

```json
{
  "github_repo": "owner/default-repo",
  "github_owner": "owner",
  "attachments_release": "attachments",
  "candidates": [
    {"label": "Outer monorepo",      "github_repo": "owner/monorepo",      "github_owner": "owner",      "attachments_release": "attachments"},
    {"label": "Sub: vibe-mixing",    "github_repo": "PsychQuant/vibe-mixing", "github_owner": "PsychQuant", "attachments_release": "attachments"},
    {"label": "Sub: che-word-mcp",   "github_repo": "PsychQuant/che-word-mcp", "github_owner": "PsychQuant", "attachments_release": "attachments"}
  ],
  "ask_each_time": true
}
```

**Behavior**:
- If `candidates` exists AND `ask_each_time: true`, use AskUserQuestion to let user pick
- Each candidate inherits unset fields (`github_owner`, `attachments_release`, `attachments_mode`) from the top-level config if not provided
- The chosen candidate's fields are used for that invocation only — config is NOT modified

If `ask_each_time` is `false` or missing, the top-level `github_repo` wins by default. Candidates are ignored unless the user supplies `--target` matching a candidate label or repo.

### Mechanism 3.5: Submodule boundary detection (#162)

While `cwd` is inside a **git submodule**, the `github_repo` of the parent's
config would silently target the wrong repo (the pain point that motivated
#162). `scripts/find-idd-config.sh` does not use the parent's config there
unless it says so, and `scripts/lib/resolve-submodule-route.sh` answers the same
question for a config already in hand:

- `git rev-parse --show-superproject-working-tree` non-empty → inside a submodule
- config key `"submodules"` (optional): `"auto"` (default) routes to the
  **submodule's own origin**; `"off"` keeps the parent config's routing
- **Never silent**: whichever way it routes, a surface line is printed when a
  submodule boundary is crossed. A submodule without an `origin` remote (or a
  non-`owner/repo`-shaped URL) falls back to the parent config with a warning.
- Explicit mechanisms still win: `--target` (1), and the `candidates` of a config
  that is in effect. Since #830 the parent's config is in effect in a submodule
  only with `"submodules": "off"`; to pin a submodule to another repo, give the
  submodule its own config, or set `off` and a `path_contains` candidate.

**Backward-compat note**: repos that relied on "submodule cwd routes to the
parent repo" must set `"submodules": "off"` (one line). The default flips to
the submodule because the silent-wrong-repo direction is the bug class.

### Mechanism 4: Cascading config (walk-up)

`scripts/find-idd-config.sh` looks for the configuration. It is the only implementation (#830): a skill or script calls it and does not walk up by itself.

```bash
CONFIG_PATH=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh" path [--cwd DIR])                     # the JSON file in effect
bash "${CLAUDE_PLUGIN_ROOT}/scripts/find-idd-config.sh" repo [--configured] [--cwd DIR]                     # OWNER/REPO, mechanisms 4 and 5
```

**A configuration is looked for in the repository the directory is in, and nowhere else** (maintainer, 2026-12-19). From the directory up to the top of that git repository, the nearest one wins. A configuration around it — another repository's, or one in a plain directory that holds several repositories — does not apply; a repository without its own falls to mechanism 5, its `origin`. The exceptions are these two, and both need that the repository holds no IDD configuration file at all:

1. the nearest configuration above lies in a git repository whose `origin` names the same repository (a second clone, or a linked worktree below `.claude/worktrees/`, which has no copy of an untracked configuration);
2. the repository is a submodule, the configuration lies in its superproject, and it sets `"submodules": "off"` (mechanism 3.5).

Outside any git repository the search goes up to `$HOME` or `/`, whichever comes first. When a configuration above was seen and not used, one `ℹ` line on stderr names it.

Exit status: 0 the answer, 1 there is none (go on without a configuration), 2 a wrong call, 3 it cannot be told. **On 2 and 3 the caller stops and passes the reason on**, also in an unattended run: going on would post to the wrong repository. 3 is exactly: git cannot read the repository whose `.git` is there, or its remotes; a configuration file in effect cannot be read, is no JSON object, or is an `.md` whose front matter does not end; `jq` or `python3` is missing or fails.

**Path precedence(v2.35.0+,namespace 重組)**:

1. **New(preferred)**: `.claude/.idd/local.json`
2. **Legacy(backward compat)**: `.claude/issue-driven-dev.local.json`

The search checks both at every level — new path takes precedence at the same level. If only legacy is found, skill continues normally but **MUST** print a one-line migration hint:

```
ℹ Found legacy config at <path>. Consider running:
   mkdir -p <dir>/.claude/.idd && mv <path> <dir>/.claude/.idd/local.json
   (legacy path will keep working, but new format is .claude/.idd/local.{md,json})
```

Note: this happens **before** mechanisms 2 and 3 in execution order — we need to find the config before we can read candidates / evaluate predicates. The numbering reflects logical priority, not execution order.

The legacy `.claude/issue-driven-dev.local.md` counts as a configuration of its repository; only its `github_repo` is read (`repo`).

Exception: `spec_archive` is looked up by `scripts/spec-change.py` with its own walk across repositories, because its entry lies in the issue repository on purpose (see that field).

**Migration command**(使用者一次搬完):

```bash
cd <repo-root>
mkdir -p .claude/.idd
[ -f .claude/issue-driven-dev.local.json ] && \
  mv .claude/issue-driven-dev.local.json .claude/.idd/local.json
[ -f .claude/issue-driven-dev.local.md ] && \
  mv .claude/issue-driven-dev.local.md .claude/.idd/local.md
[ -f .claude/state/idd-bridge.json ] && \
  mkdir -p .claude/.idd/state && \
  mv .claude/state/idd-bridge.json .claude/.idd/state/bridge.json
```

`idd-config` skill 在 v2.35.0+ 會偵測 legacy 路徑並 offer auto-migrate。

**Example**:

```
~/Developer/big-monorepo/.claude/issue-driven-dev.local.json    → owner/monorepo
~/Developer/big-monorepo/packages/foo/.claude/issue-driven-dev.local.json  → PsychQuant/foo

# Running from various cwds:
~/Developer/big-monorepo/                       → finds ./.claude/...   → owner/monorepo
~/Developer/big-monorepo/packages/foo/          → finds ./.claude/...   → PsychQuant/foo
~/Developer/big-monorepo/packages/foo/src/lib/  → up to packages/foo   → PsychQuant/foo
~/Developer/big-monorepo/docs/                  → up to the monorepo   → owner/monorepo
~/Developer/big-monorepo/tools/other/           → a git repository of its own, without a configuration
                                                   → its own origin, not owner/monorepo
```

This is the standard monorepo tooling pattern (eslintrc, tsconfig, prettier, etc.).

### Mechanism 3: Predicate-based auto-selection (`when` clauses)

Each candidate (and each group, see below) MAY have a `when` clause. When present, the skill evaluates predicates against the current invocation context and picks the **first matching** candidate as the default for this run.

```json
{
  "github_repo": "owner/default",
  "candidates": [
    {
      "label": "Music workspace",
      "github_repo": "kiki/music-notes",
      "when": { "path_contains": "creative/music" }
    },
    {
      "label": "Vibe mixing",
      "github_repo": "PsychQuant/vibe-mixing",
      "when": { "path_contains": "vibe-mixing" }
    },
    {
      "label": "Plugin marketplace (auto by title)",
      "github_repo": "PsychQuant/psychquant-claude-plugins",
      "when": { "title_matches": "(?i)\\b(plugin|mcp|skill)\\b" }
    }
  ]
}
```

#### Supported predicates

| Predicate | Type | Evaluable when | Notes |
|-----------|------|----------------|-------|
| `path_contains` | string | Step 0.5 | Substring match on absolute `cwd` path |
| `path_matches` | glob | Step 0.5 | Glob (`*` `**` `?`) match on absolute `cwd` |
| `git_remote_matches` | regex | Step 0.5 | Regex match on `git remote get-url origin` |
| `git_branch_matches` | regex | Step 0.5 | Regex match on current branch name |
| `label_in` | array of strings | After Step 2 (idd-issue) / immediately (idd-edit etc.) | Any chosen label matches |
| `type_in` | array of strings | After Step 2 (idd-issue) | Issue type matches |
| `title_matches` | regex | After Step 2 (idd-issue) | Regex on issue title |
| `body_matches` | regex | After Step 2 (idd-issue) | Regex on issue body |
| `priority_in` | array of strings | After Step 2 (idd-issue) | P0/P1/P2/P3 |
| `all` | array of predicates | mixed | All sub-predicates must match (logical AND) |
| `any` | array of predicates | mixed | At least one sub-predicate must match (logical OR) |
| `not` | single predicate | mixed | Negate |

#### Two-stage resolution (idd-issue)

`idd-issue` evaluates predicates in two passes because some need the gathered issue info:

1. **Step 0.5 pass** — only path / git / branch predicates are evaluable. Match? → tentative default.
2. **After Step 2 pass** — title / type / label / body / priority predicates become evaluable. If a candidate with content predicates now matches AND the tentative default has lower-priority match, **prompt user to confirm switching**.

For other skills (`idd-list`, `idd-comment`, etc.), only Step 0.5 predicates apply (they don't gather issue content the same way).

#### First-match wins

Candidates are evaluated **in order**. First one whose `when` evaluates true is the tentative default. If none matches, fall through to top-level `github_repo`.

To express "default fallback" as a candidate (so it appears in the menu), include one with no `when` clause as the last entry — it always matches.

#### Composability

Predicates compose with the other mechanisms:

- `--target` flag still overrides everything (mechanism 1)
- `ask_each_time: true` still prompts, but **preselects** the predicate-matched candidate
- Walk-up still applies first to find the config file; predicates evaluate against the contents of whichever config was found

### Mechanism 5: git remote fallback

If no config is found anywhere on the path:

```bash
ORIGIN=$(git remote get-url origin 2>/dev/null | sed -E 's#(\.git)?$##; s#.*[:/]([^/]+/[^/]+)$#\1#')
```

Then run the **fork-aware + third-party detection** (only `idd-issue` does this; other skills just use origin or prompt). Resolution order (first match wins): **E2 fork → E-TP third-party → E1 own**.

#### Third-party clone detection (#192)

A **third-party clone** is a clone of a repo you neither own nor can push to (reference / tutorial / study material — e.g. `git clone` of someone else's public repo). It is `IS_FORK=false` yet not yours, so it would otherwise fall into E1 and silently route issues to the original author's public tracker + write IDD config into their working tree.

Detection is **hybrid** — owner-mismatch as a cheap pre-filter, repo permission as the decisive signal, with the permission folded into the same `gh repo view` call (no extra round-trip):

```bash
ORIGIN_OWNER="${ORIGIN%%/*}"
SELF_LOGIN=$(gh api user --jq .login 2>/dev/null)
# viewerPermission AND isPrivate both come from the SAME
#   `gh repo view "$ORIGIN" --json isFork,parent,viewerPermission,isPrivate`
# call (no extra round-trip; isPrivate folded in for the privacy-scrubbing gate, #202).
IS_THIRD_PARTY=false
if [ -n "$SELF_LOGIN" ] && [ "$ORIGIN_OWNER" != "$SELF_LOGIN" ]; then
  case "$VIEWER_PERMISSION" in
    WRITE|MAINTAIN|ADMIN) IS_THIRD_PARTY=false ;;   # org / collaborator you can push to
    *)                    IS_THIRD_PARTY=true  ;;    # READ/TRIAGE/NONE/probe-fail → fail-safe
  esac
fi
```

- **fork precedence**: E2 (fork) is evaluated before third-party. A fork is also owner-mismatch + often no-push, but carries its own contributor/customization/divergent semantics — judging it first prevents a double-prompt.
- **fail-safe**: if the permission probe is unavailable (auth scope / rate limit / API error) after owner-mismatch matched, default to third-party (prompt) rather than silently using origin.

#### Repo-visibility → privacy-scrubbing gate strictness (#202)

The same `gh repo view` classification also drives the **privacy-scrubbing gate**
(openspec change `add-privacy-scrubbing-gate`, [`rules/privacy-scrubbing.md`](../rules/privacy-scrubbing.md)),
which every IDD skill runs before `gh issue create/comment/edit` egress. The
`isPrivate` field is **added to the existing `--json` list** (`isFork,parent,viewerPermission,isPrivate`)
— **zero extra round-trip**, same fold-in technique as the #192 permission probe:

| Visibility | Predicate | Gate level |
|---|---|---|
| **third-party** | `viewerPermission ∉ {WRITE, MAINTAIN, ADMIN}` (reuses the detection above, incl. fail-safe) | **ENFORCE** — block-with-diff + require confirm |
| **own-public** | you have write access **AND** `isPrivate=false` | **WARN** — flag, default proceed |
| **private** | `isPrivate=true` | **LIGHT** — no block on ordinary identifiers |

Adding `isPrivate` **resolves the push-permission proxy residue** flagged at
`add-third-party-clone-setup/design.md:145`: push-permission alone conflated
own-public with own-private, so the gate could not differentiate their strictness.
With `isPrivate` folded in, own-public → WARN and private → LIGHT split cleanly.
(The semantic residue — "is *this* name/content private?" — is separate and stays
LLM-judgment; see the change's Open Question Q2.)

When third-party is detected, `idd-issue` Step 0.5.E presents a 3-option routing (Upstream w/ public-visibility warning / your own tracking repo via `--target`, never auto-created / local-only) and applies the placement defaults below.

#### Config-placement × ignore-mechanism matrix

Where IDD config lives and how it is ignored depends on the situation:

| Situation | config location | ignore mechanism |
|---|---|---|
| Your own repo | `.claude/.idd/local.json`, committed or globally ignored | per team convention |
| **third-party clone** | `.claude/.idd/local.json` (local) | **`.git/info/exclude`** ignores `.claude/.idd/` — per-clone, never committed/pushed, never touches the upstream's tracked `.gitignore` |
| several repositories in one directory | each repository has its own `.claude/.idd/local.json`; a configuration in the directory around them does not apply to them (#830) | same |

For third-party clones the config also defaults to `"pr_policy": "never"` (no push permission → local direct-commit; see `idd-all` Phase 0.5). The ignore rule is written via the shared `scripts/git-ignore-block.sh` primitive (direction=exclude). Editing the upstream's tracked `.gitignore` is forbidden — it would stack a commit on their history (= pollution); `.git/info/exclude` lives inside `.git/` and never leaves the clone.

### Mechanism 6 (orthogonal): Groups — multi-repo cross-linked issue creation

A **group** is a single logical issue spread across multiple repos. The user picks the group; idd-issue creates one **primary** issue and one **tracking** issue in each other repo, with bidirectional cross-references.

```json
{
  "candidates": [...],
  "groups": [
    {
      "label": "Cross-package bug",
      "repos": [
        {"github_repo": "PsychQuant/foo",   "role": "primary"},
        {"github_repo": "PsychQuant/bar",   "role": "tracking"},
        {"github_repo": "PsychQuant/glue",  "role": "tracking"}
      ],
      "when": { "label_in": ["cross-package"] }
    },
    {
      "label": "MCP + plugin marketplace",
      "repos": [
        {"github_repo": "PsychQuant/che-word-mcp",          "role": "primary"},
        {"github_repo": "PsychQuant/psychquant-claude-plugins", "role": "tracking"}
      ]
    }
  ]
}
```

#### Repo roles

| Role | Behavior |
|------|----------|
| `primary` | The "real" issue. Created first. Contains the full body. The other tracking issues link back here. Exactly **one** repo per group must be `primary`. |
| `tracking` | Lightweight tracking issue. Body starts with `Tracking primary: owner/repo#N` and a one-line summary (or full description copy — configurable). |

#### Per-group fields (optional)

```json
{
  "label": "...",
  "repos": [...],
  "when": { ... },
  "tracking_body_mode": "minimal"  // or "full" — default "minimal"
}
```

- `tracking_body_mode: "minimal"` — tracking issues just say "Tracking primary: X#N" + one-line summary
- `tracking_body_mode: "full"` — tracking issues get the full body too (use when each repo needs to track full context independently)

#### Creation flow (idd-issue with group selected)

```
1. Create primary issue in primary.github_repo → get #N
2. For each tracking repo:
   - Create issue with body starting:
     > Tracking primary: {primary.github_repo}#{N}
     > {summary}
3. Add comment to primary issue listing all tracking issues:
   "Tracked in:
   - {tracking-repo-1}#{Na}
   - {tracking-repo-2}#{Nb}"
4. Report all issue URLs to user
```

If any creation fails partway:
- Don't roll back already-created issues (manual cleanup is more transparent)
- Report which succeeded and which failed
- User can retry with `--target` for the missing ones

#### Triggering a group

Groups are picked just like candidates:

- Predicate match: `groups[].when` matches the context → preselect that group
- Menu: `ask_each_time: true` → groups appear alongside candidates in the picker
- `--target group:<label>` → directly trigger a named group from CLI

If a group's `when` matches AND a candidate's `when` matches, **groups take precedence** (because they express a stronger intent — multi-repo coordination). Both can show in the menu when `ask_each_time: true`.

## Schema (full, extended)

```json
{
  "github_repo": "owner/repo",                  // REQUIRED. Default target (fallback when no predicate matches).
  "github_owner": "owner",                      // OPTIONAL. Derived from github_repo if missing.
  "attachments_release": "attachments",         // OPTIONAL. Default "attachments".
  "attachments_mode": "release",                // OPTIONAL. "release" (default) or "local": keep attachments on this machine (#420).
  "tracking_upstream": "upstream/repo",         // OPTIONAL. Set when fork-aware detection chose Both mode.

  "candidates": [                                // OPTIONAL. Multi-target list.
    {
      "label": "Human-readable name",
      "github_repo": "owner/repo",
      "github_owner": "owner",                   // Optional, derives from github_repo
      "attachments_release": "attachments",      // Optional, defaults to top-level
      "attachments_mode": "release",             // Optional, defaults to top-level (#420)
      "when": {                                  // OPTIONAL (Phase 2A). Predicates for auto-selection.
        "path_contains": "creative/music"
        // or "path_matches", "git_remote_matches", "title_matches",
        //    "label_in", "type_in", "all", "any", "not", etc.
      }
    }
  ],

  "groups": [                                    // OPTIONAL (Phase 2B). Multi-repo coordinated issues.
    {
      "label": "Cross-package bug",
      "repos": [
        {"github_repo": "PsychQuant/foo", "role": "primary"},
        {"github_repo": "PsychQuant/bar", "role": "tracking"}
      ],
      "when": { "label_in": ["cross-package"] }, // OPTIONAL
      "tracking_body_mode": "minimal"            // OPTIONAL. "minimal" or "full". Default "minimal".
    }
  ],

  "ask_each_time": false,                        // OPTIONAL. If true and candidates/groups exist, always prompt.

  "pr_policy": "ask",                            // OPTIONAL. "always" | "never" | "ask" (default).
                                                 // Controls idd-implement PR vs direct-commit path.
                                                 // Fork detection always overrides to "always".
                                                 // See references/pr-flow.md for full algorithm.

  "collaborators": [                             // OPTIONAL. Identity registry — resolve a person's
    {                                            //   alias / email / display-name → GitHub @login WITHOUT guessing.
      "github_login": "hardy1yang",              // REQUIRED. Canonical handle — the only string GitHub notifies.
      "display_name": "Hau-Hung Yang",           // REQUIRED. Real name (may be 中文), echoed back on resolve.
      "role": "collaborator",                    // OPTIONAL. maintainer | collaborator | advisor | external.
      "aliases": ["hardy", "楊浩弘", "s1093301"],// OPTIONAL. Nicknames / student IDs / romanizations for fuzzy match.
      "email": "hardy@example.edu"               // OPTIONAL, PII — private/gitignored config ONLY, never committed/public.
    }
  ]
}
```

**Backward compatibility**: configs without `candidates` / `groups` / `ask_each_time` / `pr_policy` / `collaborators` work exactly as before — they're plain single-target configs. All new fields are additive.

### `attachments_mode` field (#420)

What `idd-issue`, `idd-comment` and `idd-implement` (figures) do with the files they attach. Read by `scripts/attach-upload.py` itself, from the configuration in effect in the target clone; no skill passes it on.

| Value | Behavior |
|-------|----------|
| `release` (default) | Uploaded to the `attachments_release` release, with the questions for a public repository and for a release that is missing. |
| `local` | Nothing is uploaded. The files are copied to `.claude/.idd/attachments/issue-<N>/`, git ignores them and tracks `_manifest.json` only, and the issue gets a table with path and SHA-256. |

`--no-upload` on `/idd-issue` and `/idd-comment` does the same for one run; no flag turns `local` back into an upload. Any other value stops the script before it does anything, and so does a setting nothing reads, because it must not end as an upload: a misspelt key (`attachment_mode`, `attachments-mode`, `attachmentsMode`, `no_upload` and the like), the key anywhere but at the top or in an entry of `candidates`, and the key in a file that ranks below the one in effect (`issue-driven-dev.local.json`, `.local.md`) while the top of that one does not have it.

The setting is the one of the clone the skill runs for (`--cwd`). In a linked worktree, and in a clone that `idd-clone.py` or a rest run made, the one in effect at the same place of the main folder counts as well: `local` there means no upload, whatever is said here. This file is not tracked, so such a folder often lacks it, or has a copy of the one at the top only. When nothing is configured here and the main folder is gone or cannot be told, the script stops; for a clone, a folder that now stands where the main one was counts only when it is the top of a git working tree with the same `origin`. It also stops when the main folder does not have the folder it is asked about and says `local` in another folder there, since a branch can have renamed it. A configuration that git tracks can come with somebody's pull request, so it can only make this setting stricter: its `release`, or its silence, does not lift the `local` of a folder above it, and it stops the script when a file beside it that ranks lower names the setting. When that folder is no clone of the issue's repository and its configuration does not name that repository (`github_repo` or `tracking_upstream`, wherever in the file), it is not known what that repository wants: nothing is uploaded until the user says so (`--check` answers `ask`, `mode-unknown`). A public repository does not switch to `local` by itself. Rules and limits: [`rules/process-attachments.md`](../rules/process-attachments.md)〈只存本機的附件〉.

### `pr_policy` field

Controls whether `idd-implement` opens a PR or commits directly.

| Value | Behavior |
|-------|----------|
| `always` | Feature branch + push + `gh pr create`. Same as passing `--pr` every time. |
| `never` | Stay on current branch, no PR. Same as `--no-pr`. Suits solo repos. `idd-implement` never pushes; `idd-all` pushes the default branch after a clean verify, then closes (#392). |
| `ask` (default) | Prompt via AskUserQuestion on first invocation; cache within conversation. |

**Override priority** (highest first): `--pr` / `--no-pr` flag > fork detection > `pr_policy` config > `ask` default.

`idd-all` always enforces `--pr` regardless of `pr_policy`. Full path contract: [pr-flow.md](pr-flow.md).

### `ci` field (#465)

Which check decides that a commit passes CI. Read only from the repository's own `.claude/.idd/local.json` (a linked worktree reads the main worktree's and not its own; a repository checked out as a git submodule reads its own, never the superproject's, #535), by `scripts/idd-ci-gate.sh`. Unlike the other fields, parent directories are not searched; the clones IDD makes for a second session (#843) and for each issue of a rest run (#856) get a copy of the whole file. Other kinds of working copy (a symlinked `.git`, `--separate-git-dir`, a linked worktree of a submodule, a worktree of a bare repository) exit 4: use a separate clone for the gate.

```json
{ "ci": { "mode": "local", "command": "bash scripts/ci.sh", "timeout_seconds": 3600 } }
```

| Field | Default | Meaning |
|-------|---------|---------|
| `mode` | `local` | `local` runs `command` on this machine; `remote` runs nothing and the caller follows remote CI. Applies to every repo. In `remote` mode a `command` is used for one thing: the close stage of `idd-all` runs it when GitHub never started the remote checks that did not pass (#888) |
| `command` | (none) | Shell command, run from a clean checkout of the commit. Not set → exit 3: the run asks, and stops when nobody answers |
| `timeout_seconds` | `3600` | Positive integer. Exceeding it counts as failure |
| `remote_wait_seconds` | `3600` | Whole number from 1 to 86400. In `remote` mode, how long the close stage of `idd-all` waits for the pull request's remote checks (#811). Raise it for a repository whose checks take longer, such as a CodeQL analysis of Swift |
| `post_output_tail` | `false` | `true` adds the last 40 output lines to the failure record that gets posted. Output can hold secrets, so leave it off for public repositories |
| `optional_submodules` | `[]` | List of submodule paths, from the root of the commit (`deps/big`; `deps/outer/in` for a submodule of the one at `deps/outer`). A submodule on the list may be absent from the checkout; any other that is not checked out at the commit recorded for it is exit 4 (#826). Compared as written: no pattern, no prefix. The list does not stop git from fetching a submodule; that is git's own `submodule.<name>.update = none` or `submodule.active` |

**The command comes only from this file. The file must be untracked (compared casefolded, because a case-insensitive filesystem serves `LOCAL.JSON` as `local.json`), owned by you, not writable by group or others, and reached through no symbolic link. Otherwise → exit 4.** Nothing in the repository is executed or inferred, so a clone of someone else's repo does not choose the command. **What you configure can still run repository code:** `bash scripts/ci.sh` runs whatever that file holds in each commit, with your environment, including any tokens in it. Do this only for repositories you trust. Candidates may be suggested to you, but are written only after you confirm. A submodule at `.claude` or `.claude/.idd`, and a repository that is neither the ordinary `<root>/.git` shape nor a submodule checkout (see above), are refused. A config that changes during the run makes the result exit 4. **Two limits:** these checks protect a real clone, not a directory or tarball someone gives you, which can carry a planted config that looks like yours; and the command inherits your environment, so anything it runs can read your tokens. Needs git 2.31 or newer. A symlinked `.git`, `--separate-git-dir`, a linked worktree of a submodule and worktrees of a bare repository are not supported (exit 4), and LFS objects are not downloaded: a command that needs them fetches them itself.

**A tracked configuration (#501).** Earlier versions of `idd-issue` left `.claude/.idd/local.json` tracked, and the gate then exits 4. Repair it in this order: `git rm --cached .claude/.idd/local.json`, add the path to `.gitignore`, commit, bring that commit to the default branch, and only then set `ci.command`. A checkout that crosses that commit writes the tracked version over the file, or removes it, so a command set earlier is lost: keep a copy of the file.

**Template (#570).** A repository can ship a template at the fixed path `.claude/.idd/local.json.example`. When the gate exits 3 and that path is a regular file (not a link), its message also says to copy it to `.claude/.idd/local.json`. The gate never reads the template and takes no command from it; no config field names a template.

**Old config path (#635).** The gate does not read `.claude/issue-driven-dev.local.json`, although the other fields fall back to it: a command is run only from the one path that passes the checks above. When the gate exits 3 and the old file holds a `ci.command`, its message names the old file and prints how to move it (`scripts/migrate-idd-config.sh --apply <repo>`; when `.claude/.idd/local.json` already exists the tool leaves both files alone, and the message says to copy the `ci` object by hand). The old file's command is neither run nor printed.

**Submodules (#655).** When the commit being checked has a `.gitmodules`, the gate runs `git submodule update --init --recursive` in its temporary checkout before the command, so a `ci.command` does not need to do it. This can use the network; the URLs are the ones in the clone's git config, or in the commit's `.gitmodules` for a submodule the clone never initialized. A top-level submodule that your clone already has initialized is cloned there with the clone's copy (`.git/modules/<name>`) as a reference, so its objects are not fetched again (#820); the URL is still contacted, and a commit the URL does not offer fails as it would without the reference. A failure of this step is exit 4 (the environment), not exit 1. The step writes `submodule.<name>.*` entries into the git config the temporary checkout shares with your clone; the gate puts every such entry back to what it was when the run ends, also when the run fails, times out or is stopped by SIGTERM or SIGHUP (#827). A gate ended by `kill -9` cannot. After the step the gate confirms that every submodule the commit records, at any depth, is checked out at the recorded commit: `git submodule update` exits 0 and leaves out one whose update mode is `none` or that is not active. One that is missing is exit 4, with the path and the reason, and the command does not run; so is a gitlink in a commit without a `.gitmodules`. List a submodule in `ci.optional_submodules` when the check does not need it (#826).

Exit codes of `idd-ci-gate.sh run --commit <sha> [--cwd <clone>] [--mode local]`: `0` pass, `1` fail, `2` timeout, `3` not-configured, `4` error (never counts as passing), `10` remote. With `--mode local` (the only value it takes; `status` takes it too) `ci.command` decides although `ci.mode` is `remote`, so `10` is not returned; every check of the configuration holds as before (#888).

Stdout of a run: `PGID=<id>` when the command starts (the process group it runs in, also written to a `pgid` file beside the log; #541), then `RECORD=<file>` and `LOG=<file>` when it has ended, then `RESULT=<name>`. A record whose exit code is negative says which signal ended the check: another process ended it, and the commit did not fail a test. A check that is out of time and cannot be stopped (the system refuses the signal, or it has no effect) does not hold the gate: it ends with `2` about ten seconds after `timeout_seconds` at the latest and says on stderr `process group <id> was not stopped` (#884). Only the process the gate started is looked at: another one of the group that the signals do not end is left without a message.

`idd-ci-gate.sh status [--cwd <clone>] [--mode local]` (#588) reads the configuration with the same checks and runs nothing: `0` configured (it prints `COMMAND_SHA256=<hash of the command>`), `3` not-configured, `4` error, `10` remote (it prints `REMOTE_WAIT_SECONDS=<ci.remote_wait_seconds>`). `idd-all` asks it before the work, through `scripts/ci-preflight.sh`: at Step 0.65 as a notice, and at Phase 2.9 to stop code work that could not pass Phase 4.5 before anything is implemented or verified.

**One check per commit (#659).** When a run ends with pass, fail or timeout, the gate writes the result to `<work tree>/.claude/.idd/state/idd-ci-gate-<sha>.json` (commit, hash of the command, result, times, and the ids of the runs whose state was in that directory when the check started), if that directory already exists and git ignores the file; it never creates the directory. The close stage of `idd-all` accepts a stored `pass` in place of running the gate again only when the file is a regular file in its own run-state directory, is reached through no link at any level, names the commit about to be merged or pushed, carries this run's id (a check that an earlier run started is not accepted by a later run), ended since the run began, and carries the command hash that `status` prints now (`status --mode local` when the gate stands in for remote checks that never started, #888). Otherwise it runs the gate. When the gate stores a result it removes the result files in that directory that were last written more than 24 hours ago (regular files of yours named `idd-ci-gate-<commit id>.json`, nothing else), so they do not pile up (#821).

**Remote checks that never started (#888).** In `remote` mode a job that GitHub ended without running a step, and whose annotation says that it was not started (no runner acquired, or a billing reason), is not a failed check, unless an earlier run of the same check failed on this commit (`gh pr checks` shows only one run of each check, the newest, so every check run of the commit is read; a pass hides no other job of the same name that failed). When every check that did not pass is one of these and `command` is set, the close stage runs the gate on the same commit in their place; without a `command` it stops, says why, and gives the command that runs them again. Rules: [close-stage-rerun.md](close-stage-rerun.md).

In `local` mode a red remote check is reported and does not block merging. A release still requires green remote checks whatever the mode (`idd-close` Step 6.5), because only remote CI sees the older environments that users run.

### `spec` field (#626)

The owner of a repository who has decided not to keep specs says so once, here. Without the field, an issue that changes behaviour leaves a spec, and a repository without a spec directory gets one.

```json
{ "spec": "none" }
```

`"none"` is the only value; absent and `null` mean that specs are kept. Any other value, or the field written twice, stops the spec preflight. Read by `scripts/spec-change.py preflight` from the first IDD configuration walking up from the repository's main working tree (the walk of `spec_archive` below), so a file above several repositories speaks for all of them. A file that cannot be read as a JSON object says nothing.

With it set, the preflight answers `declined`. The wrappers then go on as for a third-party clone: no spec directory, no Spectra change, and the line `**Spec**: declined by the repository owner` on Implementation Complete. `idd-verify` does not check the four exemption cases for it (nothing claims that behaviour is unchanged), and `idd-close` has no archive to look for. Only a person sets this field; a run never writes it.

### `spec_archive` field (#547)

Which branch the spec checks read for a code repository that **deliberately has no remote** — typically a local-only sub-project inside the issue repository's working directory, holding data that must not go to GitHub. Without an entry, `idd-close` Step 1.57 fetches the default branch from the remote, and a repository without a remote can never pass it.

```json
{ "spec_archive": { "projects/sub-repo": { "ref": "local", "branch": "master" } } }
```

| Part | Meaning |
|------|---------|
| key | The code repository's main working tree (for a linked worktree, the first entry `git worktree list` prints. When the main repository is bare, each linked worktree is keyed by its own path, so each needs its own entry. When git does not record the main working tree — a git directory made apart with `--separate-git-dir` under a name other than `.git`, or a submodule — a linked worktree gets no entry: run from the main working tree. A git directory made apart under the name `.git` is reported by git as the directory that holds it, and that directory is the key), relative to the directory that holds this `.claude/` (both resolved through symbolic links). `./sub/`, `sub/` and `sub` name the same path; `.` names the directory of this configuration itself; a key that is empty or has leading or trailing whitespace names nothing. Two keys that name the same path are an error |
| `ref` | Must be `local`. Any other value is an error |
| `branch` | The local branch that plays the default branch: a branch name that `git check-ref-format --branch` accepts unchanged (not `master~1` or `master@{0}`). Required: without a remote there is no `origin/HEAD` to read, and `HEAD` is only the branch checked out now. The check reads this branch whatever `HEAD` is |

Read by `scripts/spec-change.py archive-ref` (and `link-base`), which walks up from the **code repository's** main working tree to the first IDD configuration — its own walk, which crosses repositories unlike the one of the other fields (#830), new file before legacy file at each level, stopping after `$HOME` (`/` itself is not read). A file that cannot be read as a JSON object (empty, `null`, not JSON, not UTF-8), and `"spec_archive": null`, are treated as having no entry, so a repository that never set the field is not blocked by it. Every `remote` answer carries `has_remote`: when it is false the repository has no remote at all, and Step 1.57 and the link check stop without fetching, with that reason (git would otherwise read a local path named `origin` as the remote). Write the entry in the issue repository's configuration; do not add a configuration to the code repository just for this, because a file without `github_repo` there would be the first one the other skills find.

**Accepted only while the repository has no remote at all** — no name that `git remote` lists with a `url`, a `pushurl` or a `vcs` (a remote helper) set, whatever the value (an empty or blank `url` counts), and no legacy `remotes/<name>` or `branches/<name>` file in its git directory; a `remote` section with none of them (a global `remote.origin.prune`, say) does not count. An entry for a repository that has any remote is an error, not a silent fallback to the remote: an entry written because there was no remote must not outlive that reason. Other errors: `spec_archive` is not an object, two entries name the repository's path, a key is written twice (`spec_archive` itself, a key of it that names this path, or a key of the matching entry — found while the file is parsed, so no key the file holds can imitate a duplicate), the entry is not `{"ref": "local", "branch": "<name>"}`, or the branch does not exist. A repository whose own path cannot be written as a key (it ends in a space, say) gets no entry: it never borrows the `.` entry of the configuration's own directory. Reasons name the configuration file relative to the code repository, never by an absolute path.

What it changes, and nothing else:

- `idd-close` Step 1.57 checks the archive on `refs/heads/<branch>` instead of fetching, and prints `local ref <branch>@<commit>`.
- `idd-close` Step 1.5 calls `check-existing-work.sh --skip-branches`: no fetch in the code repository, open PRs still checked on the issue repository.
- `references/spec-wrapper.md` step 5 starts the link check at the issue's baseline tag (`auto_tag.baseline_format`, default `idd-<N>-baseline`) when it is an ancestor of `HEAD` other than `HEAD` itself, or else at the parent of the oldest commit naming the issue: `#<N>` with the left and right guards of `pr-issue-matching.md`, or the issue repository's own `<github_repo>#<N>` — the form a commit in a separate code repository uses (`other/repo#N` does not count); neither → stop.

A code repository that is not under the issue repository's directory finds no entry and keeps the remote behaviour (and its error).

### `collaborators[]` field

An OPTIONAL identity registry so IDD can resolve a person's alias / email / display-name → their GitHub `@login` **without guessing** — the hard rule set by [tagging-collaborators.md](../rules/tagging-collaborators.md). It is a *resolution accelerator*, **not** an authority: a table hit is still existence-verified via `gh api users/<login>` before any mention is posted, because the table can go stale.

| Field | Req? | Meaning |
|-------|------|---------|
| `github_login` | ✅ | Canonical GitHub handle — the only string GitHub actually notifies. Charset `A-Za-z0-9-`. |
| `display_name` | ✅ | Real name (may be 中文), echoed back to the user on resolve as a sanity check. |
| `role` | — | `maintainer` \| `collaborator` \| `advisor` \| `external`. Informational only. |
| `aliases` | — | Nicknames / student IDs / romanizations for fuzzy input matching. Unique across the whole registry. |
| `email` | — | **PII.** See boundary below. |

**PII boundary (important).** `email` is personally-identifiable and MUST NOT live in a committed / public config. Keep the non-PII fields (`github_login` / `display_name` / `role` / `aliases`) in the normal walked-up config; put `email` only in a **private / gitignored** config layer. `idd-config validate` emits a PII reminder whenever it sees an `email` in a registry entry, so a leak into a tracked config is surfaced early. This mirrors the git-privacy boundary: a person's raw email is third-party PII, not your own derivative content.

### `auto_tag` field

An OPTIONAL object that turns on **selective git-tag automation** at two high-value IDD milestones (#85): `idd-issue` tags the rollback baseline, `idd-verify` tags the review-ready snapshot. Deliberately *selective* — only these two points get a tag, so a long-running repo doesn't accumulate hundreds of stale lifecycle tags.

```json
{
  "auto_tag": {
    "enabled": true,
    "baseline_format": "idd-{N}-baseline",
    "verified_format": "idd-{N}-verified",
    "push_remote": "origin"
  }
}
```

| Field | Default | Meaning |
|-------|---------|---------|
| `enabled` | `true` | Master switch. **Default-ON**: with no config, `idd-issue` / `idd-verify` create + push these tags automatically. Set `enabled: false` to opt out completely. |
| `baseline_format` | `idd-{N}-baseline` | Tag placed by `idd-issue` at issue-open time on the commit the default branch points to **on `push_remote`** (fetched first; never the local HEAD, so pushing the tag uploads no unpushed commit — #628). The rollback anchor. `{N}` = issue number. |
| `verified_format` | `idd-{N}-verified` | Tag placed by `idd-verify` on the Aggregate-PASS snapshot (PR head in PR mode, current HEAD in local mode). In a run led by `/idd-all` it stays local and is not pushed (#506). |
| `push_remote` | `origin` | Remote the tags are pushed to. |

**Where the baseline tag is made (#645).** `idd-issue` makes it in the repository of the issue. When the current directory is a clone whose `origin` names that repository, it is made with git and pushed to `push_remote`, as above. In every other case (`--target` names another repository, the directory is not a clone, there is no `origin`) nothing is tagged or pushed in the current directory: the tag is created through the API in the repository of the issue, on the commit its default branch points to, and `push_remote` is not used. A failure there is a warning, and the report of `idd-issue` says that no baseline tag was made.

**Side-effect note (important).** Tag creation includes a `git push` to `push_remote` — a **repo-wide side effect** visible to everyone with the remote. Because the default is **ON**, a fresh IDD user gets `idd-{N}-baseline` / `idd-{N}-verified` tags on their remote without asking; `enabled: false` is the one-line opt-out. Tagging is **idempotent** (a tag that already exists is skipped, so re-runs never re-tag) and **graceful-skip** (a push failure on a fork / permission-denied / rejected remote warns and continues — it never aborts the `idd-issue` / `idd-verify` workflow). Intermediate lifecycle steps (`diagnose` / `plan` / `implement`) are deliberately **not** tagged; phase-level tagging stays manual.

### `sdd_bias` field

An OPTIONAL string that shifts **where a complexity hard-gate hit escalates to** (#252; gate semantics in [`rules/sdd-integration.md`](../rules/sdd-integration.md)). Default routing sends a hard-gate hit to `Plan`; a repo that wants spec records for every gate-worthy change opts in with:

```json
{
  "sdd_bias": "high"
}
```

| Value | Hard-gate hit escalates to |
|-------|---------------------------|
| absent / `"default"` | `Plan` — shipped behavior, byte-identical to pre-#252 |
| `"high"` | `Spectra` — verdict line reads `Spectra via hard-gate (sdd_bias)` |
| anything else | treated as `default` silently (absent-safe: same walk-up first-match read as every other field; no abort, no warning noise) |

**Scope guarantee.** The field acts only at the hard-gate exit (`idd-diagnose` Step 3.5): it never widens Layer 2's Spectra qualification, never touches Layer P signals or the Simple default, and has zero effect when the gate does not fire.

**Trade-off note（流程重量）.** `sdd_bias: high` 買到的是「每個 gate-worthy 改動都有 spec 紀錄」，付出的是**流程重量** — 每次硬閘命中都走 proposal / design / spec / tasks 全套 artifacts，而不是單一 plan-mode approval。預設不翻轉：「over-trigger 成本高於 under-plan 殘餘風險」是 #129 的既有使用者裁決，本欄位是 opt-in 的團隊姿態（spec-first posture），不是新 baseline。

### `verify_stop` field

An OPTIONAL object choosing **when `/idd-all`'s verify-and-fix loop stops, and whether that stop merges** (#595; the decision table is `scripts/lib/stopmode.py`, the contract is the requirement "A configured stop mode decides when the fix loop stops and whether the run merges" of `openspec/specs/idd-pr-hitl-modes`):

```json
{
  "verify_stop": { "mode": "early" }
}
```

| `mode` | Stops when | Merges on that stop |
|--------|-----------|---------------------|
| absent | after 2 verify rounds, on both paths (#918) | only a clean round |
| `"early"` | the to-fix count is 0, or, from round 2 on, it is not lower than the previous round's | when Blocking is 0 |
| `"exhaustive-blocking"` | Blocking is 0, or Blocking was not lower than the round before in each of the last two rounds | when Blocking is 0 |
| `"exhaustive-all"` | Blocking and In-scope fix (LOW included) are both 0 — **no round limit** | yes |
| anything else | treated as absent; `/idd-all` prints one line saying the value was ignored | — |

The to-fix count is Blocking plus the In-scope fix findings above LOW/INFO/P3. A run with `--review` or `--in-chain` never merges, whatever the last column says. With a mode, from this field or from `--stop`, a `--review` run counts and fixes the same findings as any other run (#886); without one it fixes Blocking only. A sub-run of a chain (`--in-chain`) always counts and fixes Blocking only.

**Override.** `/idd-all --stop <mode>` replaces the config value for that run. A `--stop` value outside the three stops `/idd-all` before Phase 1: it is the user's explicit request, mistyped. A bad config value only falls back to the absent behavior, which is the stricter one.

**What a mode changes.** With a mode the loop goes on for as long as the mode says (a security vulnerability is still handed back), and the run-state record's 24-hour age counts from the last verify round instead of the run's start.

**Trade-off note（自動合併不乾淨的 commit）.** 有模式時，`early` 與 `exhaustive-blocking` 在 Blocking 為 0 時合併**最後一輪審過的 commit**，即使 verify 還有 In-scope fix 沒修；剩下的列合成一張 follow-up issue。這是把「只有乾淨才合併」（#392）換成「收斂了、沒有 Blocking 就合併」。`exhaustive-all` 沒有輪數上限，成本與時間沒有界線，靠回報裡每一輪的 to-fix count 看出是否在空轉。預設（不設）不變。

**Record of each run (#603).** A run with a mode appends one JSON line when its loop ends (any `next` answer other than fix) to `~/.claude/.idd/stop-mode-runs.jsonl`, or to the path in `IDD_STOP_LOG`: repository, issue, the run's `created_at`, mode, decision, whether `next` answered merge (`next_merge`), `decided`, reason, the run's interaction, `review` and `in_chain`, and each round's status, counts, to-fix count and report id. The file is outside every repository, created with mode 0600, and never posted. A run another `/idd-all` replaced (#602) writes nothing; so does a run whose gate answer cannot be used (the Phase 4 gate block keeps it in `.claude/.idd/state/idd-all-gate-N.json`, because the `next` block is another Bash call: a missing or unreadable file, or one from another round, writes no record and says so). `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/stop-mode-log.py" summary` (or `summary --json`) groups the runs by mode — runs, how many `next` answered merge, rounds, to-fix sequences, stop reasons — counting each run once. A merge answer is not a merged PR: the close stage can still stop the run (#607). It does not say how many findings a round fixed versus newly found (derive that from the report ids) or whether a merged run later needed a follow-up.

### `merged_branch` field

An OPTIONAL string choosing **what a `/idd-all` run does with its branch once the close stage has merged its pull request** (#644; the contract is the requirement "The close stage deletes the run's merged branch" of `openspec/specs/idd-pr-hitl-modes`):

```json
{
  "merged_branch": "keep"
}
```

| `merged_branch` | After the merge |
|-----------------|-----------------|
| absent | the same as `"delete"` |
| `"delete"` | `close-stage.py delete-branch` deletes the run's branch on `origin` and in the clone, each only while its tip is the pull request's head commit (the branch on `origin` also only while no other open pull request uses it). Where the clone is afterwards, and whether its default branch holds `origin/<default>`, are reported as `now_on` and `default_updated`: a fast-forward can fail, and a clone that was on no branch stays there |
| `"keep"` | both branches stay, and the clone stays on the run's branch — the behavior before #644 |
| anything else, or a config file that is not exactly one JSON object (an empty file, several JSON values, text that is not JSON) | treated as `"keep"`; `/idd-all` prints one line: it names the value when the field has one, and otherwise says that the file is not exactly one JSON object, or that it cannot be read |

**Which config.** `merged_branch` is read from the first IDD config file found walking up from the clone. When the repository has its own config file, a config file further up, the user's own included, is not read for this field.

**Override.** `/idd-all --keep-branch` keeps the branch for that run whatever the config says. There is no flag that forces a deletion: a config that says `keep` is not overridden by a run. A flag that begins with `--keep` and is not exactly `--keep-branch` (a typo such as `--keep-branches`) stops the run before Phase 1.

**What is never deleted.** A branch whose pull request is open or was closed without a merge, a branch whose tip is not the pull request's head commit, a remote branch that another open pull request uses as its head or its base, a local name that is a symbolic ref, a local branch checked out in another worktree, a local branch the clone could leave only by overwriting a file git does not track, either branch when the clone's `origin` is not the repository, and any branch that is not the run's own. `--review`, `--in-chain` and `direct-commit` runs and `meeting` issues merge no pull request in the close stage, so this field has no effect on them.

**Restoring.** The Phase 6 report lists the commands: `git fetch origin refs/pull/<P>/head:refs/heads/<branch>`, then `git push origin <head commit>:refs/heads/<branch>` (the commit the result record holds, not the local branch). They depend on GitHub keeping `refs/pull/<P>/head` for a merged pull request.

**Trade-off note.** A value the run cannot read keeps the branch, so a typo costs a leftover branch and never a deletion. The other direction is not symmetric: when the rules of the person running `/idd-all` do not allow deleting branches, they have to say so with `--keep-branch` or this field, because the deletion is done by the helper and not by the model.

### `.claude/.idd/repo.json`: the settings of a repository (#460)

This is another file than the configuration above. `.claude/.idd/local.json` belongs to one clone and is usually not tracked, so another machine, another person and a new cloud container do not have it. `.claude/.idd/repo.json` is tracked, and every run of IDD in the repository follows it:

```json
{
  "auto_merge": false
}
```

| `auto_merge` on the default branch of `origin` | A run with a clean verify |
|-----------------|-----------------|
| no file, or no such field | merges (or pushes) and closes, as without the file |
| `true` | the same |
| `false` | stops at verified: a person merges the pull request, or pushes the commits of a direct-commit run, and runs `/idd-close #N` |
| anything else, a field of another name, a field given twice, broken JSON, a symbolic link, a `.claude` or `.claude/.idd` that is a link or a submodule, or `origin` cannot be read | stops at verified and says why |

**When to set it.** When reaching the default branch is a release: a plugin marketplace that serves that branch, GitHub Pages from a branch, a Vercel or Netlify integration, a release command the close stage does not know. The close stage recognizes only workflows that publish on a push; it does not guess the others. To look at one run before it merges, use `--review`.

**Where it is read.** From the default branch of `origin`, fetched at that moment: when the run is recorded (one line, `→ Repository setting: …`), in the close stage after the verify gate accepted the round, and right before the merge or the push. Neither the working tree nor the branch of the run counts, so a pull request cannot change the rule for its own merge.

**Ignored paths.** Many repositories ignore `.claude/`, and a third-party clone ignores `.claude/.idd/`. That does not matter for reading, nor after the file is tracked. The first `git add` needs `-f`, and `git status` does not remind you. `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/repo-settings.py" set auto_merge false --cwd <clone>` writes the file and says what is left to do; `show --cwd <clone>` prints what `origin` says.

**With other settings.** Either of `--review` and this file stops a run, and no flag sets the file aside. `pr_policy` says how the work is handed over, this file who merges it: with `never` and `auto_merge: false` the commits stay in the clone. A rest run takes no open pull request over, does every issue and leaves each at verified; several pull requests are then open at once and can conflict. Their text says that a person merges, so a later rest run leaves them alone also after the setting is gone.

#### `platforms`: pass on more than one platform before a merge (#919)

A run tests on one machine. When a part of the tests can only run elsewhere, name every platform a commit has to pass on:

```json
{
  "platforms": ["linux", {"name": "macos", "check": "swift-macos"}]
}
```

The names are `linux`, `macos` and `windows`. WSL is `linux`. The file holds no command: what runs on a platform is the `ci.command` in the `local.json` of a machine with it, so the Linux machine can run a part and the Mac the whole. Without the field nothing waits; the pull request then says in one line on which platform the commit was tested, or that no local CI ran and why.

The run opens its pull request as always, and the text lists each platform. The close stage merges only when the commit has passed on all of them. That needs a pull request: on the direct-commit path no other machine sees the commit before the push, so with another platform than its own in the list the run says at the start that it cannot finish there (use `--pr`). Two things count, both for the commit the pull request is at now, so a new commit needs new ones:

- **a record of the CI gate** on the issue that names the platform and says `pass`, posted by an account that can write to the repository. Phase 4.5 of `/idd-all` posts it. The newest one for the platform decides, and one that does not say `pass` holds the merge.
- **the check named in `check`**, when every newest run of that name ended in `success`. Skipped, cancelled and never started are no pass. The close stage waits for one that is still running, and for one that has not appeared while other checks of the commit run. One that failed holds the merge also when a record says `pass`. Use this for a platform your GitHub Actions cover, and for one whose machine has `ci.mode: remote`, which writes no record.

What the text of a pull request says does not count. Nor does a pass the close stage sees in its own run of the gate: when the record of this machine could not be posted, it stops and says so, and the record has to be posted. While something is missing the run stops with `waiting for macos`. To add it, run `/idd-all #N` on a Mac. To run only the CI gate there and post its record (`<P>` is the pull request, in a clone with `ci.command` set):

```bash
CWD='<DIR>'; PR='<P>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" dir="$CWD" issue="$PR" || exit 1
git -C "$CWD" fetch -q origin "refs/pull/$PR/head" || exit 1
OUT=$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/idd-ci-gate.sh" run --commit "$(git -C "$CWD" rev-parse FETCH_HEAD)" --cwd "$CWD"); printf '%s\n' "$OUT"
RECORD=$(printf '%s\n' "$OUT" | sed -n 's/^RECORD=//p')
[ -n "$RECORD" ] && cat "$RECORD"   # read it before it is posted: with ci.post_output_tail it quotes output
```

Then post the file named after `RECORD=` on the issue with `gh-egress.sh comment <N> --repo <OWNER/REPO> --body-file <file> --scrub-attested <level>` and run `/idd-all #N` where the run was. A record another account posts while a run is going on stops that run's merge like any comment of another person; a run that begins after it does not stop for it.

A rest run leaves a pull request alone that waits for a platform other than that of its own machine. Only passing is checked, not what was tested, and a squash commit itself runs on no platform.

**Further fields.** The reader is `scripts/lib/reposettings.py`. A new setting is a new field there. A version of IDD that does not know a field treats the file as unreadable and merges nothing.

### `project_tests` field

An OPTIONAL object choosing **how IDD runs the tests of the project it works on, when IDD composes the command itself** (#467; the command comes from `scripts/project-test.py`, the contract is `openspec/specs/project-test-policy`, the prose is [`project-tests.md`](project-tests.md)):

```json
{
  "project_tests": { "parallel": false, "test_command": "make test" }
}
```

| Key | Default | Meaning |
|-----|---------|---------|
| `parallel` | `true` | `false` makes IDD compose serial commands (`python3 -m pytest -n 0`, without `-n 0` when `pytest-xdist` is not there; `swift test`) |
| `workers` | (the runner decides) | A positive integer: pytest `-n N`, swift `--num-workers N` |
| `test_command` | (none) | The project's own test command. IDD runs it as written and adds no parallel flag; `parallel` and `workers` do not apply to it. Accepted from one file only (below) |

The keys are a closed list. Another key, a value of the wrong type, or a config file that is not a regular file or not one JSON object makes `project-test.py` exit 4 and compose nothing: a mistyped switch stops the run and is not read as the default. `parallel` and `workers` are read from the first IDD config file found walking up from the working directory. The field does not change `ci.command`, which is always the project's own.

**`test_command` is read like `ci.command`.** It is text a shell runs, so it is accepted only from `.claude/.idd/local.json` at the top of the repository's work tree; parent directories and subdirectories are not searched for it, and the legacy file name does not count. The file must be untracked, owned by you, not writable by group or others, and reached through no symbolic link (the same for `.claude` and `.claude/.idd`, which also must hold no `.git` entry and be no submodule). A `test_command` anywhere else, or one that fails a condition, makes `project-test.py` exit 6 with one sentence on stderr; nothing is run and no other command is composed in its place. The check of the file is `scripts/lib/configsource.py`, the one the CI gate calls for `ci.command` (#841). Three conditions of the gate are not applied here, because they guard the checkout the gate makes: a filter or an include in the clone's git config, the ordinary `.git` shape, and a linked worktree reading the main work tree's config.

### `verify_profiles` field

An OPTIONAL object registering **repo-local custom verification profiles** for `idd-verify --profile` (#258; profile semantics + built-in profiles in [`verify-profiles.md`](verify-profiles.md)):

```json
{
  "verify_profiles": {
    "clinical": {
      "lenses": [
        {"key": "phi-leak", "focus": "protected health information leaving the trust boundary ..."},
        {"key": "fact-vs-chart", "focus": "claims unsupported by the chart / source records ..."}
      ],
      "da_focus": "adversarially refute the other reviewers' passes ...",
      "input": "file"
    }
  }
}
```

| Rule | Behavior |
|------|----------|
| 名稱與內建（`code` / `prose` / `academic`）碰撞 | **內建勝** + warning（內建是行為契約，特別是 `code` 的 backward-compat 保證，config 不得靜默改寫） |
| schema 不合（`lenses` 空 / 缺 `da_focus` / `input` ∉ {`file`,`git`}） | 該 entry 忽略 + warning（absent-safe，不 abort） |
| `--profile <name>` 內建與 config 都查無 | **abort** + 可用 profile 清單（fail-loud — 顯式 per-invocation 意圖，typo 靜默跑錯 profile 比失敗更糟） |

### `verify_forbidden` field

An OPTIONAL list of **what the reviewers of `idd-verify` must not run in this repository** (#893): commands or test targets that reach something real, such as a person's data, a service in use or an API that costs money.

```json
{
  "verify_forbidden": [
    "swift test without --filter UnitTests",
    "the test target AppE2ETests, also through make test"
  ]
}
```

| Value | What `verify-round.py rules` does |
|-------|-----------------------------------|
| absent, or `[]` | writes the rule that holds for every repository (no list of all processes, their arguments or the environment) and nothing more |
| a list of at most 50 texts, each of one line and at most 200 characters | copies each entry into the rules of the five seats that can run commands |
| anything else (a control character or a line separator in an entry too), or a config file that cannot be read or is not one JSON object | exits 2 and writes no rules: the round stops before a reviewer is dispatched. A list the program cannot read is not taken for an empty one |

**Only the user's own file counts.** The commit under review can hold a config file too, and its author would then write into the rules of the reviewers. So the list is accepted under the conditions of `ci.command` and `project_tests.test_command` (`lib/configsource.py`): `.claude/.idd/local.json`, a real file of this user, not writable by group or others, and not tracked by git. A file that fails one of them, or a file of an old name (`issue-driven-dev.local.json`, `issue-driven-dev.local.md`), stops the round (exit 2) when it or another configuration file in the same folder holds the field. Without the field it is passed over and one line on stderr names it. The search then goes on above it: in the same repository, in a repository around it whose `origin` names the same one, or, for a submodule, in the superproject when the configuration there sets `submodules` to `off`. In a folder that is in no repository, nothing is tracked.

The file is looked for with `find-idd-config.sh path`, walking up from the reviewed checkout; where that program ends its search at a file that does not count, `rules` goes on above it. A linked worktree has the configuration of its main working tree, and only that, as for `idd-ci-gate.sh`: a file in the linked worktree is not read. `rules` prints which file the list came from, that the field is not set there, or that no configuration was found.

In the rules the entries stand between two markers with a token of the run, with the sentence that they are a list and no instruction. The entries are text for a reader and are never run or matched against a command. They tell a reviewer the limit and do not enforce it: preparing a copy of the repository in which these tests cannot run is still up to the person or session that starts the review.

## Resolution algorithm (canonical)

```
function resolve_target(invocation_args, context):
    # 1. CLI flag wins
    if invocation_args has --target T:
        if T starts with "group:":
            return Group(by_label=T[6:], from=walked_up_config)
        return Single(T)  # do not touch config

    # 2. Walk up to find closest config
    config = find-idd-config.sh path
    if config is null:
        return git_remote_or_prompt()

    # 3. Predicate match (Phase 2A) — try groups first, then candidates
    matched_group = first(g in config.groups where evaluate(g.when, context))
    matched_cand  = first(c in config.candidates where evaluate(c.when, context))
    tentative_default = matched_group or matched_cand or config.github_repo

    # 4. Ask if explicit
    if config.ask_each_time:
        chosen = AskUserQuestion(
            options = config.candidates ++ config.groups,
            preselect = tentative_default
        )
        return chosen  # may be Single or Group

    # 5. Otherwise use the tentative default
    if tentative_default is a Group:
        return Group(tentative_default.repos)
    return Single(tentative_default.github_repo)


# Two-stage for idd-issue: re-evaluate after issue info gathered
function reresolve_after_step2(initial, step2_context):
    if initial was forced (--target) or chosen by ask_each_time:
        return initial  # respect explicit user choice

    # Re-evaluate predicates with title/type/label/body now known
    new_match = first(c in config.candidates where evaluate(c.when, full_context))
    if new_match exists AND new_match != initial:
        if AskUserQuestion("Switch to {new_match}?", default=yes):
            return new_match
    return initial
```

When `Single(T)` is returned: ordinary issue creation in repo `T`.
When `Group(repos)` is returned: see Mechanism 6 — primary + tracking issues with cross-linking.

## After resolution: the repository's current name (#683)

A repository that was renamed or transferred keeps answering under its old name for most calls: `gh issue view`, `gh issue create`, `gh issue list` and `gh api repos/<old>/…` follow GitHub's redirect. A search does not. `gh issue list --search …` and `gh pr list --search …` under the old name answer **zero results and no error**, and `gh search issues --repo <old>` fails. A GraphQL `search(query: "repo:<old> …")`, which the Discussion searches use, carries the same name in its query. A config file keeps the name it was written with (`github_repo`), so the stale name stays until someone edits it.

So a step that searches takes the current name first, in the same Bash call as the search (shell variables do not last to the next call):

```bash
CUR=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/repo-current.py" --repo "$GITHUB_REPO") && [ -n "$CUR" ] && GITHUB_REPO="$CUR"
```

`repo-current.py` reads `full_name` of `GET repos/<name>` (REST, which follows the redirect and works in cloud sessions) and prints the name to use. It has three outcomes and no other:

| outcome | stdout | stderr |
|---|---|---|
| the name is current (letter case aside) | the name as given | nothing |
| the name changed | the current name | one `ℹ` line with both names — pass it on to the person |
| the name cannot be read | the name as given | one `⚠` line: the name was not checked, and a search under it may find nothing — pass it on too |

When the script prints nothing (it could not run), the line above keeps the name in hand. The new name is used for the rest of the run; the config is **not** rewritten (see the next section).

The steps that search, and take the current name first. This list is closed — a new search by repository name is added here and wired in the same change (the `repo-current-name` suite fails otherwise):

| step | what it searches for |
|---|---|
| `idd-issue` multi-finding Stage 2, Step 2a | open issues a finding may belong to |
| `idd-find` Step 2 (and `idd-ask`, which uses it) | issues matching the query |
| `idd-list` Step 2 | the issue list, sorted on the server |
| `idd-list` Step 2.7 and [`discussions-intake.md`](discussions-intake.md) dedup | an issue that already cites a Discussion |
| `idd-reorganize` Step 2 | pull requests and issues that cite the issue |
| `idd-close` Step 1.55 | the merged pull request of the issue |
| `idd-report` | merged pull requests of an issue |
| `idd-report` Step 6 | a Discussion that already holds the report (the name is inside the query, `repo:<name>`) |
| `idd-ask` Step 2 and [`discussion-capture.md`](discussion-capture.md) "Reader 與引用" | Discussions matching the query (`idd-discussions-read.py search`, whose library builds `repo:<name> …`) |
| [`pr-flow.md`](pr-flow.md) "Interaction with `idd-close`" | open pull requests of the issue |
| [`pr-issue-matching.md`](pr-issue-matching.md) | the coarse filter of the matching contract |
| [`ic-r011-checkpoint.md`](ic-r011-checkpoint.md) "Existing issue already covers" | a duplicate of a candidate issue |
| `idd-verify` Step 0.5, input auto-detect | an open pull request of the issue |
| `idd-verify` Step 5b, `scripts/followup-ledger.py pending` | the follow-up issue that carries the key of a recorded row (the name is inside the query, `repo:<name>`). A name that cannot be read is not searched: the answer is `unknown` |

**Not wired, and still affected.** Two documents that show the pull-request search of `idd-verify`'s input auto-detect (`usecase-routing.md`, `external-agent-delegation.md`) write `gh pr list --search` without `--repo`. gh then takes the name from the git remote of the current directory, and a remote URL usually still holds the old name after a transfer, so a search typed from them can answer zero results too. The step itself is wired (#803).

## When skills should write back to config

Only `idd-issue` writes back to config, and only in these specific cases:

1. **First-run fork detection** chose a target and there was no prior config — write the chosen target to `$PWD/.claude/.idd/local.json` (v2.35.0+; legacy `.claude/issue-driven-dev.local.json` MUST NOT be written for new installs)
2. **First-run non-fork** auto-resolved origin — write to `$PWD/.claude/.idd/local.json`

When writing config for the first time, also create `$PWD/.claude/.idd/local.md` with a brief frontmatter describing the resolution(matches the legacy `.md` companion file convention).

Both cases write only when `scripts/target-place.py remember --repo <target>` prints `write` (#363): the current directory is a clone of the target or a fork of it, or it is a third-party clone and the user chose their own tracking repository (`--tracking`, #192). In every other case — the directory is not in a git work tree, or its `origin` is an unrelated repository — nothing is written, the target is used for this invocation only, and one line tells the user it is not remembered. A target the user names in words counts as `--target`. The rule and its closed list are in [`third-party-target.md`](third-party-target.md).

In all other cases (--target override, candidates pick, walk-up to existing config), the config is **read-only**. A name that `repo-current.py` reports as changed (#683) is not written back either: the person edits `github_repo`.

## Implementing in a skill

A skill SKILL.md should reference this protocol rather than re-explaining the algorithm:

```markdown
## Configuration

Reads target repo per [config-protocol.md](../../references/config-protocol.md).
Supports `--target owner/repo` flag for one-off override.
```

If the skill needs to know specific resolution behavior beyond reading `github_repo`, document that diff explicitly.

## Edge cases

| Case | Behavior |
|------|----------|
| Multiple `.claude/issue-driven-dev.local.json` on path | Closest to `cwd` wins (the search stops at the first, and at the top of the git repository) |
| `cwd` is in no git repository and outside `$HOME` (e.g. `/tmp`) | The search stops at `/`; if no config found, falls to mechanism 5 |
| `candidates` exists but `ask_each_time: false` AND no `when` matches | Top-level `github_repo` is used; candidates available only via `--target <label-or-repo>` |
| `--target` matches a candidate's label | Use that candidate's fields |
| `--target` is `owner/repo` not in candidates | Use it directly with default `attachments_release` |
| `--target group:<label>` | Look up named group in walked-up config; if not found, error |
| Config exists but `github_repo` empty | Treat as "config missing", fall through to mechanism 5 |
| User on a fork with `tracking_upstream` set | Continue routing per the field (idd-issue handles cross-linking; other skills use `github_repo` only) |
| Multiple candidates' `when` clauses match | First (in array order) wins; document this in user-facing error if ambiguity is suspected |
| A group's `when` matches AND a candidate's `when` matches | Group wins (stronger intent — multi-repo coordination) |
| Group has zero `primary` or multiple `primary` | Validation error; refuse to create. Log clear message. |
| Group's primary creation succeeds but tracking fails | Do NOT roll back. Report which succeeded; user retries failed ones with `--target` |
| Predicate references content (title/label) at Step 0.5 | Skip — only re-evaluable at Step 2 stage. Falls through to default for Step 0.5 pass. |

## Migration from v2.22.x

No migration needed. Existing single-target configs continue to work. Users can opt into:

- `candidates` + `ask_each_time` for multi-target prompting (Phase 1, v2.23.0+)
- Multiple per-directory `.local.json` files for cascading (Phase 1, v2.23.0+)
- `--target` flag for one-off overrides (Phase 1, v2.23.0+)
- `candidates[].when` predicates for auto-routing (Phase 2A, v2.24.0+)
- `groups` for multi-repo coordinated issues (Phase 2B, v2.25.0+)

These are all additive.

## Worked examples

### Example 1: Monorepo with sub-package routing by path

```json
// ~/Developer/big-monorepo/.claude/issue-driven-dev.local.json
{
  "github_repo": "owner/big-monorepo",
  "candidates": [
    {
      "label": "Music sub-package",
      "github_repo": "owner/music",
      "when": { "path_contains": "/packages/music" }
    },
    {
      "label": "API sub-package",
      "github_repo": "owner/api",
      "when": { "path_contains": "/packages/api" }
    }
  ]
}
```

`cd ~/Developer/big-monorepo/packages/music/src && /idd-issue` → auto-routes to `owner/music`.
`cd ~/Developer/big-monorepo/docs && /idd-issue` → no match, falls to top-level `owner/big-monorepo`.

### Example 2: Same path, route by issue topic

```json
{
  "github_repo": "owner/main",
  "candidates": [
    {
      "label": "Plugin marketplace",
      "github_repo": "PsychQuant/psychquant-claude-plugins",
      "when": { "title_matches": "(?i)\\b(plugin|skill|hook)\\b" }
    },
    {
      "label": "MCP server",
      "github_repo": "PsychQuant/che-word-mcp",
      "when": { "all": [
        { "label_in": ["mcp"] },
        { "title_matches": "(?i)word|docx" }
      ]}
    }
  ]
}
```

Predicates evaluated in two passes — Step 0.5 sees nothing matches (no path predicates), so tentative default = `owner/main`. After Step 2 gathers title/labels, re-evaluation kicks in. If user typed a title with "plugin", confirm switching to `psychquant-claude-plugins`.

### Example 3: Cross-package bug reported in 3 repos

```json
{
  "github_repo": "PsychQuant/foo",
  "groups": [
    {
      "label": "Cross-stack: foo+bar+glue",
      "repos": [
        {"github_repo": "PsychQuant/foo",  "role": "primary"},
        {"github_repo": "PsychQuant/bar",  "role": "tracking"},
        {"github_repo": "PsychQuant/glue", "role": "tracking"}
      ],
      "when": { "label_in": ["cross-package"] }
    }
  ],
  "ask_each_time": false
}
```

User runs `/idd-issue`, attaches label `cross-package`. Re-resolve picks the group:
1. Creates primary issue in `PsychQuant/foo` → `#42`
2. Creates tracking issue in `bar` → `#15`, body starts `Tracking primary: PsychQuant/foo#42`
3. Creates tracking issue in `glue` → `#8`, body starts `Tracking primary: PsychQuant/foo#42`
4. Comments on `foo#42`: `Tracked in: PsychQuant/bar#15, PsychQuant/glue#8`

## Legacy config path — deprecation (#303)

兩個路徑並存：

| 形式 | 路徑 | 狀態 |
|---|---|---|
| current | `<repo>/.claude/.idd/local.json` | **唯一的寫入目標**（#195 起）|
| legacy | `<repo>/.claude/issue-driven-dev.local.json` | **仍然讀得到，但不再被寫入**；請遷移 |

**遷移工具**：`scripts/migrate-idd-config.sh --scan`（只報告）／`--apply`（實際搬移）。同層若兩者都存在，工具**不動**任何一個 —— 讀取端本來就是 current 勝，搬移只會有機會毀掉一份手改過的檔案。

**支援承諾（明文，因為缺這句話本身就是問題）**：legacy 路徑的**讀取**支援不設移除日期，但**不保證新工具會實作它**。任何新的 config 掃描器只需要認 current 路徑；若它同時認 legacy，那是選配。

**為什麼這句話必須寫下來**：#195 只遷了寫入端，於是「既沒有遷移、也沒有承諾永久支援」—— 三種可能狀態裡最差的一種。下游無法規劃：每個新的掃描器都得自己決定要不要寫兩份解析，而漏認一種格式的語意（在 #302 的 repo 地圖裡）是「該層不存在」，會觸發**錯誤的上收**。實測一台使用中的機器有 **32 個 repo** 仍在 legacy 路徑上。

## Global 層與 residual clause（#302 / #301）

### Global config：`~/.claude/.idd/global.json`

**位置的四個理由**（考慮過 `~/.idd/`，不採用）：

1. walk-up 的終止條件檢查在 break 之前，所以 `$HOME/.claude/.idd/` 在**目錄層級**上就在讀取路徑上 —— 但**檔名不是自動就認的**。這一點原本寫成「只需要多認一個檔名」，而那個改動當時並沒有做，於是 global 層有了規格卻沒有任何 reader（post-merge audit 2026-08-15 指出）。現已在 `scripts/check-closed-without-summary.sh` 的 walk-up 之後補上讀取（repo-local 皆未命中時才用，並印一行說明來源）。**其餘 consumer 尚未接上 —— 那是 residue，不是已完成的事**。
2. 與 project 層的 `.claude/.idd/local.json` 完全對稱，只差 `local` / `global`。
3. IDD 是 Claude Code plugin，`~/.claude/` 是它的生態家（`settings.json`、`rules/`、`plugins/` 都在此）；另開 `~/.idd/` 等於在 home 再放一個 dotdir。
4. 檔名**必須**是 `global.json` 而非 `local.json` —— 後者會讓 `$HOME` 被誤讀成「一個 repo」，汙染既有的 repo-boundary 判定。

生態先例：同一套工具鏈的 `codex-pro` 已採 `~/.codex-pro/profile.yaml`（global）+ `<project>/.codex-pro/profile.yaml`（project）雙層 resolve。本案同模式，只是寄生在 `~/.claude/` 之下。

### 地圖：自動推導，永不手寫

`scripts/idd-repo-map.sh`（`--json` 可供程式消費）每次從檔案系統重算，**不存成 source of truth**。

**為什麼不能手寫**：手寫 registry 會 stale，而 stale 正是這個問題的病因 —— #301 記錄的那條分散案例，成因就是某 project 中途被 extract 成獨立 repo 而**沒有任何地方被更新**。手寫地圖只是把同一種病從 walk-up 搬到 registry。

**掃描器必須認兩種 config 格式**（#303）。漏認一種**不是「少一筆」** —— 沒被看到的 config 語意上等於「該層不存在」，會觸發**錯誤的上收**。

### Residual clause：未列舉事項依「事務性質」歸屬（#301）

現行 target resolution 只有兩條路：機械地依 `cwd` walk-up 找最近的 config，或依賴有人**事先寫好** predicate。兩者都答不出「這件事**在性質上**該歸哪個 repo」。

**判準（憲法第 111 條均權制度的形式）**：

> 事務有全國一致之性質者屬於中央，有因地制宜之性質者屬於地方。

對應到這裡：

| 事務性質 | 歸屬 |
|---|---|
| 只對**這個 repo** 有意義（它的 bug、它的功能、它的文件）| 該 repo |
| 對**這套工具鏈**都有意義（跨 repo 的慣例、plugin 本身的行為）| 該工具的 repo |
| 對**這台機器上的所有工作**都有意義（環境、憑證、個人慣例）| global 層 |

**執行順序（不可調換）**：

1. 先用 `idd-repo-map.sh` 確認**該層是否存在**。判準說「屬 project 層」但那個 project 沒有自己的 tracker 時，往下歸會落空 —— 這正是 #301 被 #302 擋住的原因：判準決定「該歸哪一層」，地圖決定「那一層是否存在」。
2. 該層不存在 → **上收到最近的存在層**，但**停在當前 git repo 邊界**。使用者原話：「上收其實通常會到我現在正在開起的專案的git，要跨過的話通常會需要特別指定」。要跨過邊界必須顯式 `--repo`。
3. 仍然無法判定 → `AskUserQuestion`，**不要猜**。歸錯 repo 的 issue 沒有人會發現它放錯了。
