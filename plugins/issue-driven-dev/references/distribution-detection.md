# Distribution Detection Contract

> Canonical contract for detection helpers used by `/idd-close` Step 6.5 (Distribution Sync chain) and any future skill that needs to know whether a repo ships its changes to a user-facing distribution channel.

**Source**: `idd-close-distribution-sync` change for issue #45 — close-tier checkpoint that complements `che-claude-config/rules/common-release-flow.md` (release-tier).

## Purpose

For repos whose fixes reach users via plugin marketplace / MCP binary / CLI binary distribution, IDD lifecycle close has a one-more-mile dropped step: bumping `marketplace.json` or invoking `mcp-deploy`. Without a mechanical checkpoint at close time, "fixed but not shipped" anti-pattern recurs.

This contract specifies how `/idd-close` Step 6.5 detects whether the closing repo is distributed and which sync skill to chain to. Detection is **read-only** — no state changes, no network calls beyond `gh repo view` style metadata.

## Distribution types

| Type | Detection signal | Sync skill |
|------|-----------------|-----------|
| `plugin` | Some ancestor `.claude-plugin/marketplace.json` has a `plugins[]` entry that is this repository: a path `source` that is the repository root or a directory inside it, or an object `source` (`github`, `url`, `git-subdir`) whose repository is this repository's `origin` | `/harness-devtools:plugin-update <plugin-name>` |
| `mcp` | A regular file directly under `$REPO_ROOT/bin/` (any name — `foo-wrapper.sh` or a bare `foo`) contains GitHub release URL pattern (`gh release download` / `gh api .../releases` / `api.github.com/.../releases` / `github.com/.../releases/(download\|tags\|latest)` — line-agnostic, matches variable-substituted URLs) AND a file name under `bin/` contains `mcp` (`*-mcp-wrapper.sh`, or a bare `che-transport-mcp`) | `/harness-devtools:mcp-deploy` |
| `cli` | Same wrapper detection as MCP, but wrapper script name does NOT match MCP heuristic | `/harness-devtools:cli-deploy` |
| `plugin+mcp` | Both signals trigger | `/harness-devtools:mcp-deploy` → then `/harness-devtools:plugin-update <plugin-name>` (D3 v1: explicit ordering, see below) |
| `plugin+cli` | Both signals trigger | `/harness-devtools:cli-deploy` → then `/harness-devtools:plugin-update <plugin-name>` (D3 v1: explicit ordering, see below) |
| `n/a` | None of the above, or a marketplace host whose commits citing the issue touched no plugin and that has no wrapper (#574) | — silent skip |

## Detection helpers

The marketplace half has one implementation, `scripts/marketplace-members.py`; `idd-close/SKILL.md` Step 6.5 and `scripts/lib/resolve-plugin-candidates.sh` call it and hold no copy of its logic. The wrapper half (`has_binary_wrapper`, `infer_distribution_type`) is written out here and inlined in Step 6.5; `scripts/tests/distribution-detection` runs both copies.

### `marketplace-members.py scan --repo-root DIR [--cwd DIR] [--issue N [--github-repo R]]` (#549, #574, #816)

Is this repository a plugin of some marketplace, and under which name. It walks from `DIR` up to `$HOME` (inclusive; `/` is the bound when `DIR` is not below `$HOME`, a walk of its own: it looks for marketplaces, not for the IDD configuration) and reads each `.claude-plugin/marketplace.json` on the way. It stops at the first one that lists this repository; one that does not list it does not end the walk. Paths are compared after resolving links.

**The source forms that are judged.** Only these four, and no other form is judged by its likeness to one of them:

| `source` | Compared | A member when |
|----------|----------|---------------|
| a string, such as `"./plugins/<name>"`, or a bare name such as `"<name>"` | the directory it names, by the two rules below | it is the repository root or a directory inside it (a repository that hosts several plugins gives several members); a directory elsewhere is judged and is not a member |
| `{"source": "github", "repo": R}` | `R`, which is `OWNER/REPO` on github.com | it is the repository `origin` names |
| `{"source": "url", "url": U}` | `U`, a git URL (`https://`, `http://`, `ssh://`, `git@host:owner/repo`); the shorthand is not accepted, as in Claude Code | it is the repository `origin` names |
| `{"source": "git-subdir", "url": U, "path": P}` | `U`, a git URL or the `OWNER/REPO` shorthand (github.com) | it is the repository `origin` names. When `P` is a directory in the checkout with files that git tracks, that is the directory of the plugin, as for a path |

**A string source is read by two rules, and no third (#815).** They are Claude Code's ([Marketplace reference](https://code.claude.com/docs/en/plugins/marketplace-reference), "Bare names under pluginRoot"):

1. A bare name (no `/`, and not `.` or `..`) is read under `metadata.pluginRoot` when the marketplace sets one: with `"pluginRoot": "./plugins"`, `"formatter"` is `./plugins/formatter`.
2. Every other string is a path from the marketplace root. So is a bare name when the marketplace sets no `pluginRoot`, or when the name is no directory under it (the reading before #815, kept for older manifests).

`pluginRoot` does not apply to a source that starts with `./` or holds a `/` (`team-a/formatter` is a path from the root). Until #815 only rule 2 existed, and a bare name under `pluginRoot` read as "names another directory": when it was the only entry for the repository, the audit said `not a distribution repo`.

"The repository `origin` names" is what `git remote get-url origin` prints in `DIR`, read as host and `OWNER/REPO` by `gh_rest.split_repo`. Two repositories are the same when host and `OWNER/REPO` are equal, letter case and a trailing `.git` aside; an ssh alias is resolved the way `gh` resolves it. An object entry that names another repository is judged, and is not a member.

**Entries that are not judged.** "Not judged" is not "not a member", and the audit never writes `not a distribution repo` for it. This list is closed too:

- the source types `npm`, `archive` and `command`: they name no repository;
- an object whose `source` type is any other word, or is missing or not a word;
- a `repo` or `url` that cannot be read as a repository (a path with more than two parts, a `file://` URL, the shorthand in a `url` source);
- every `github`, `url` and `git-subdir` entry when the origin of the repository cannot be read (no remote named `origin`, a local path, a URL that is not a repository);
- a `source` that is neither a string nor an object, and an entry that is not an object;
- a string that names no existing directory by either rule above, and an empty string (#815; before, such an entry read as "not a member");
- a bare name when `metadata.pluginRoot` is set but cannot be used (not a string, empty, an absolute path, a path that leaves the marketplace) or `metadata` is not an object: where Claude Code would look is not known;
- an entry that would be a member but has no name, or a name with a control character;
- a `marketplace.json` that is not valid JSON, cannot be read, or whose `plugins` is not a list.

A URL is never printed: it can hold a credential.

**Output** (stdout, tab-separated rows, exit 0; exit 2 with nothing on stdout when `--repo-root` is missing or not a directory):

| Row | Meaning |
|-----|---------|
| `verdict` + `member` \| `none` \| `undetermined` \| `untouched` | Exactly one, first. `member`: at least one candidate. `none`: no `marketplace.json` on the way up, or every entry was judged and none is this repository. `undetermined`: no candidate, and at least one entry was not judged. `untouched`: a marketplace host where the change of issue `N` touched no plugin (no candidate) |
| `candidate` + name | The plugin names. Plugins whose directory is an ancestor of `--cwd` come first, deepest first, then the rest in manifest order (#68; a directory whose name begins with another's is not inside it) |
| `unjudged` + name + reason | One row for each entry that was not judged. An entry without a usable name is `entry <position>` |
| `detected` + text | The text of the `- **Detected**:` audit line when nothing is distributed: `not a distribution repo (skipped)` for `none`, `not determined: N marketplace entry/entries could not be judged (skipped)` for `undetermined`, `no plugin touched (skipped)` for `untouched`. Absent for `member` |
| `note` + text | Further audit bullets, for any verdict: `**Marketplace entries not judged**: name (reason); …` when there is an `unjudged` row; `**Commits read**: <what was read> changed no plugin source directory and not .claude-plugin/marketplace.json` for `untouched`; `**Plugins touched by <what was read>**: names (of M in this marketplace)` when a host's candidates were narrowed to some of them; `**Commits read**: … could not be read whole; the candidates were not narrowed` when a declaring pull request exists and its files (or the list of pull requests) were not read whole. `<what was read>` is `the K commit(s) citing #N (short hashes)` for the local history alone, `merged PR #P of OWNER/REPO (F files) and the K commit(s) citing #N in the local history (short hashes)` with a pull request, and with `--github-repo` a note about the local history alone ends with `; read from the local history (<why>)` (#816) |

**Callers.** `is_plugin_marketplace_member` is "there is a `candidate` row"; `resolve_plugin_name` is the first `candidate` row; the Step 6.5 caller contract for several candidates is unchanged (0 → not a plugin close; 1 → proceed; more than one, attended → AskUserQuestion with the first three and Other; unattended → the first, with an audit note). A caller that gets no rows at all (the scan did not run) writes `not determined: the marketplace check gave no answer (skipped)`. Tests: `scripts/tests/marketplace-members/`, `scripts/tests/resolve-plugin-candidates/`, and the Step 6.5 block as written in `scripts/tests/distribution-detection/`.

**A marketplace host (#574, #816).** A repository that holds its own `marketplace.json` and its plugins was `plugin` for every close, whatever the issue changed. With `--issue N` the candidates are narrowed to the plugins whose source directory holds a file that the issue's change touched; when it touched no plugin the verdict is `untouched`, and with no wrapper in `bin/` the distribution type is `n/a`. This turns a sync offer into a silent skip, so it happens only on positive evidence. All six conditions hold, or nothing is narrowed and the answer is the one without `--issue`. The list is closed, and a case is not narrowed by its likeness to one of these:

1. `N` is a number.
2. The `marketplace.json` that lists the candidates is `DIR`'s own (`DIR/.claude-plugin/marketplace.json`), and the directory of every candidate in the repository is known: a path entry, or a `git-subdir` of this repository whose `path` is a directory in it with files that git tracks, whatever `ref` or `sha` it names. The plugin that is installed is a released version of that directory, and the next release takes what the issue changed in it (#998).
3. `DIR` is the top of a git working tree.
4. The issue's change was found: a merged pull request that declares the issue and whose file list was read whole (only with `--github-repo R`), or the commit lookup of `idd-close` Step 1.6 (bounded, #348: `git log -E --grep` with the pattern of `scripts/issue-ref.py --repo`) finds at least one commit.
5. What was found changed at least one file.
6. When no candidate was touched: every entry of that `marketplace.json` is accounted for. None was left not judged, and every path entry is a directory in the repository. Otherwise the change may be about the entry that is not accounted for, and the candidates stay as they were.

Every changed path of every commit is read: a moved file counts at its old and its new path, and a merge commit counts with what it changed against its first parent. A plugin is touched when a changed file is inside its source directory (a directory whose name begins with the plugin's is not inside it; a plugin at the root, `"./"`, is touched by every file). When `.claude-plugin/marketplace.json` itself was changed, every candidate is kept. The lookup counts a commit that only mentions the number; `#31` does not find `#310` (#348). A wrong `untouched` needs `HEAD` to lack some of the issue's own commits; the `Commits read` note names the commits used.

**The merged pull request is read first (#816).** The local history can lack the issue's commits: the pull request was squash-merged on GitHub and the local default branch was not updated, and the feature branch is not checked out. Then the lookup found nothing (an unnecessary sync question), or it found an older commit that only mentions the number (`follow-up filed as #N`) and that commit stood for the issue (a wrong skip). With `--github-repo R`, where `R` is the repository the issue lives in, the scan looks up the merged pull requests that **declare** the issue (a line of the body outside a code fence that begins with `Refs`, `Closes`, `Fixes` or `Resolves` and holds the reference; created at or after the issue) through `scripts/lib/issueprs.py`, and reads the files of each from GitHub. A pull request that only mentions the issue is not read. The outcomes are these four, and no fifth:

| What the lookup gave | What is read | The note says |
|---|---|---|
| at least one declaring pull request, every file list read whole (the number of files read equals the pull request's own `changed_files`) | the files of those pull requests **and** of the local commits citing the number | `merged PR #P of OWNER/REPO (F files) and the K commits citing #N in the local history (…)`, or `(F files; no commit citing #N in the local history)` |
| a declaring pull request whose file list was not read whole (a failed request, a count that does not match, 3000 files or more), or a list of pull requests that was cut with a declaring one in it | nothing is narrowed | `**Commits read**: the files of merged PR #P of OWNER/REPO could not be read whole; the candidates were not narrowed` (or `the list of merged pull requests of OWNER/REPO was not read whole; …`) |
| at least one declaring pull request read whole, and `git log` of the local history failed (review of PR #860) | nothing is narrowed: the local commits may touch another plugin | `**Commits read**: the local history could not be read; the candidates were not narrowed` |
| the list was read whole and no pull request declares the issue (the direct-commit path) | the local commits alone | `…; read from the local history (no merged pull request declares #N)` |
| the lookup failed, the list was cut with no declaring one in it, or `origin` is not a repository on github.com | the local commits alone, as before #816 | `…; read from the local history (the merged pull requests could not be read)` or `(origin is not a repository on github.com, its pull requests were not read)` |

The files of the pull requests and of the local commits are read together, not one in place of the other: a commit pushed to the default branch after the merge can touch a plugin the pull request did not, and more files can only add a touched plugin. Where the pull requests are looked for: in `R` when `origin` of `DIR` is `R`, and a pull request cites the issue as `#N` or `R#N`; in `origin`'s repository when that is another repository on github.com (a separate code repository), and a pull request there cites the issue only by the full form `R#N` (a bare `#N` there is that repository's own number). Without `--github-repo` nothing is asked of GitHub and the notes are the ones before #816. With one that names no repository, the empty one included, nothing is narrowed: `**Commits read**: the repository of the issue is not known; the candidates were not narrowed` (#993).

**The number is matched with the bounded rule (#816, #348).** A local commit cites the issue when its message holds `#N` as [`scripts/lib/issuerefs.py`](../scripts/lib/issuerefs.py) defines it (the rule of [`pr-issue-matching.md`](pr-issue-matching.md)): `#31` does not find `#310`, and `other/repo#31` is not this issue. With `--github-repo R`, `R#N` in any letter case is this issue too (#993): the form for a separate code repository (#813), and the one some commits use in `R` itself. The pattern is `issuerefs.git_ere`, the one the commit lookup of `idd-close` Step 1.6 takes through `scripts/issue-ref.py --repo`.

Every changed path is read: a moved file counts at its old and its new path (for a pull request, `previous_filename`), and a merge commit counts with what it changed against its first parent. A plugin is touched when a changed file is inside its source directory (a directory whose name begins with the plugin's is not inside it; a plugin at the root, `"./"`, is touched by every file). When `.claude-plugin/marketplace.json` itself was changed, every candidate is kept. A commit that only mentions the number still counts in the local history: more commits can only add touched plugins. A wrong `untouched` now needs the pull request lookup to fail (or the issue to have no declaring pull request) while `HEAD` lacks the issue's own commits and another commit mentions the number; the note names what was read and says that only the local history was.

**History.** Until #549 this was a jq filter, written out here and in Step 6.5, that kept string sources only (`select(type == "string")`): 37 of 37 marketplaces inspected at the time used strings, so an object source was skipped without an error. The first real one (a `git-subdir` entry) was closed with `not a distribution repo` in its audit.

### `has_binary_wrapper(repo_root) -> bool`

Scan every regular file directly under `$REPO_ROOT/bin/` (not recursive) for known distribution patterns. The extension does not decide: a wrapper that is run as a bare command has none (`bin/che-keychain`), and a `*.sh` glob never saw it (#344).

```bash
has_binary_wrapper() {
  local repo_root="$1"
  local bin_dir="$repo_root/bin"

  [ -d "$bin_dir" ] || { echo "false"; return; }

  # Real-world wrappers (e.g. `che-apple-mail-mcp-wrapper.sh`, `agent-cacher`)
  # construct GitHub URLs in variables (`API_URL=https://api.github.com/...`,
  # `asset_url="https://github.com/.../releases/download/..."`) then call
  # curl on a separate line. Line-anchored regex misses these. The pattern
  # below matches any line containing GitHub release URL patterns OR explicit
  # `gh release download` / `gh api .../releases` invocations.
  # Match either explicit gh CLI invocations or GitHub URL patterns. Use .* between
  # github.com and `releases` to accept variable-substituted single-segment paths
  # (e.g. `https://github.com/${GITHUB_REPO}/releases/...` where the variable holds
  # the full `owner/repo`); grep is line-based so .* won't span lines.
  local pattern='gh release download|gh api[[:space:]]+.*/releases|api\.github\.com/.*/releases|github\.com/.*/releases/(download|tags|latest)'

  # Glob may not match — guard with a 2>/dev/null + null-check.
  # `*`, not `*.sh` (#344). `[ -f ]` leaves directories out; `-I` leaves binary
  # files out, so a compiled binary that happens to embed a release URL is not
  # read as a wrapper script.
  local match="" f
  shopt -s nullglob 2>/dev/null
  for f in "$bin_dir"/*; do
    [ -f "$f" ] || continue
    if grep -qIE "$pattern" "$f" 2>/dev/null; then
      match="$f"
      break
    fi
  done
  shopt -u nullglob 2>/dev/null

  [ -n "$match" ] && echo "true" || echo "false"
}
```

**Why `bin/` only**: build/dev scripts typically live under `scripts/` or `Sources/`;user-facing distribution wrappers conventionally live under `bin/`. False-positive on a non-distribution file in `bin/` is covered by AskUserQuestion `not applicable` opt-out (see Step 6.5 prose).

**Detection keywords (broadened from v1)**: matches:
- `gh release download` — explicit GitHub CLI download
- `gh api[[:space:]]+.*/releases` — GitHub API via gh CLI
- `api\.github\.com/repos/.../releases` — direct REST API URL (real-world pattern: `che-apple-mail-mcp-wrapper.sh`)
- `github\.com/.../releases/(download|tags|latest)` — public release URLs (real-world pattern: `cacher-mcp-wrapper.sh` `asset_url=`)

Empirically validated: matches all 13 PsychQuant MCP wrappers + `idd-route` CLI wrapper. Future patterns (wget, npm) covered by Extension protocol below.

### `infer_distribution_type(repo_root, github_repo) -> string`

Orchestrator returning one of: `plugin` / `mcp` / `cli` / `plugin+mcp` / `plugin+cli` / `n/a`.

```bash
infer_distribution_type() {
  local repo_root="$1"
  local github_repo="$2"

  local is_plugin=$(is_plugin_marketplace_member "$repo_root" "$github_repo")
  local has_wrapper=$(has_binary_wrapper "$repo_root")

  local binary_kind=""
  if [ "$has_wrapper" = "true" ]; then
    # MCP vs CLI heuristic via file name — over the same files has_binary_wrapper
    # reads, so an extensionless `bin/che-transport-mcp` is `mcp`, not `cli` (#344)
    local f mcp_match=""
    for f in "$repo_root/bin"/*; do
      [ -f "$f" ] || continue
      case "${f##*/}" in *mcp*) mcp_match="$f"; break ;; esac
    done
    if [ -n "$mcp_match" ]; then
      binary_kind="mcp"
    else
      binary_kind="cli"
    fi
  fi

  if [ "$is_plugin" = "true" ] && [ -n "$binary_kind" ]; then
    echo "plugin+$binary_kind"
  elif [ "$is_plugin" = "true" ]; then
    echo "plugin"
  elif [ -n "$binary_kind" ]; then
    echo "$binary_kind"
  else
    echo "n/a"
  fi
}
```

## D3 — Mixed-type handling (v1: explicit ordering, fallback-safe)

When `infer_distribution_type` returns `plugin+mcp` or `plugin+cli`, **chain BOTH skills with explicit ordering**: binary-deploy first (`mcp-deploy` or `cli-deploy`), then `plugin-update` to bump plugin shell pointing at the new binary version.

**Rationale (v1)**: ordering binary-first is correctness-safe regardless of whether `plugin-update` cascades. If cascade exists (per `common-plugins.md` claim), calling binary-deploy first means `plugin-update`'s Phase 1.5 detection sees the already-bumped binary and skips its own cascade prompt (idempotent). If cascade doesn't exist or has changed, calling both ensures both shells stay in sync — exact anti-pattern #45 was designed to prevent.

**Why not v2 superset rule yet**: the original Plan tier proposed "chain `plugin-update` only" relying on Phase 1.5 cascade per `che-claude-config/rules/common-plugins.md`. PsychQuant/issue-driven-development#66 audit was filed during /idd-plan to verify this claim empirically before relying on it. Until #66 confirms cascade behavior matches doc claim, **v1 default is "chain both" for safety**.

**Future v2 (post-#66 audit)**: if #66 confirms `plugin-update` v1.11+ Phase 1.5 reliably cascades to `mcp-deploy` / `cli-deploy`, this contract may change to "chain `plugin-update` only" superset rule. v2 contract would document explicit cascade dependency on `plugin-update` v1.11+ and include version check.

## Skill resolution table (v1)

| `infer_distribution_type` returns | Sync skills to chain (in order) |
|----------------------------------|---------------------------------|
| `plugin` | `/harness-devtools:plugin-update <plugin-name>` |
| `mcp` | `/harness-devtools:mcp-deploy` |
| `cli` | `/harness-devtools:cli-deploy` |
| `plugin+mcp` | `/harness-devtools:mcp-deploy` → then `/harness-devtools:plugin-update <plugin-name>` |
| `plugin+cli` | `/harness-devtools:cli-deploy` → then `/harness-devtools:plugin-update <plugin-name>` |
| `n/a` | — silent skip, no chain; the audit line is the `detected` row of the scan |

**Plugin name resolution** (when `<plugin-name>` is needed): the first `candidate` row of `marketplace-members.py scan`, which is the `name` field of the matched `marketplace.json` entry.

## Caller skill `--source-issue` flag

`/idd-close` Step 6.5 v1 invokes target skill **without** `--source-issue` flag — caller skills (`plugin-update` / `mcp-deploy` / `cli-deploy`) in `psychquant-claude-plugins` repo don't yet support it (deferred to sister issue per #45 Step 4.7 scope clarification). Graceful: target skills ignore unknown flags.

When sister issue lands flag support, this contract gains a v2 invocation form: `/harness-devtools:plugin-update <name> --source-issue $NUMBER` so the resulting marketplace commit message includes the source issue ref for traceability.

## Escape hatch / rollback

Env var `IDD_DISTRIBUTION_SYNC_PROMPT=false` silently skips Step 6.5 prompt entirely (still 1-line audit `Distribution sync prompt skipped (IDD_DISTRIBUTION_SYNC_PROMPT=false)` in closing comment for traceability).

**Detection-based silent skip** (nothing to sync: a non-distribution repo, or a marketplace scan that could not judge) is **always-on** — env var only suppresses the prompt for distribution-detected repos.

Rationale: CI / batch runs need disable to avoid AskUserQuestion blocking. Pattern-symmetric with IC_R011 `AI_LOW_BAR_ISSUE_FILING=false` rollback (see `references/ic-r011-checkpoint.md` §5).

## Extension protocol — adding distribution patterns

The marketplace half is extended in `scripts/marketplace-members.py` alone (a new source form is added to its closed list, to the table above and to `scripts/tests/marketplace-members`). For the wrapper half: if a user's wrapper uses unlisted keyword (e.g. `wget`, `npm install`, `brew install`):

1. **Update the regex in TWO places** (helpers are inlined in skill, not sourced from this doc):
   - `has_binary_wrapper` regex in this contract (canonical spec)
   - `has_binary_wrapper` regex inlined in `plugins/issue-driven-dev/skills/idd-close/SKILL.md` Step 6.5 detection block
2. Document the new pattern in this contract under "Detection keywords" section
3. Smoke-test against the repo that has the unusual wrapper

**Rationale**: this contract is the canonical spec — Step 6.5 inlines the algorithm rather than sourcing the doc at runtime (skills don't `source` reference markdown). Two-location update is unavoidable until skills gain a doc-import mechanism;the contract doc is the source of truth that drift checks should compare against.

## Test fixtures (manual smoke matrix)

(`scripts/tests/distribution-detection` runs `has_binary_wrapper` and `infer_distribution_type` as written here and in `idd-close` Step 6.5 — wrapper detection and the MCP/CLI name heuristic. The marketplace half is run by `scripts/tests/marketplace-members`; rows 1 and 4 below remain a manual check of real repositories.)

| # | Repo | Setup | `infer_distribution_type` returns |
|---|------|-------|-----------------------------------|
| 1 | `issue-driven-dev` plugin via marketplace | `cd ~/Developer/issue-driven-development;` `marketplace.json` ancestor at `~/Developer/psychquant-claude-plugins/.claude-plugin/marketplace.json` lists this repo | `plugin` |
| 2 | Pure MCP binary | `cd ~/Developer/some-mcp;` `bin/some-mcp-wrapper.sh` contains `gh release download` | `mcp` |
| 3 | Pure CLI binary | `cd ~/Developer/some-cli;` `bin/install.sh` contains `curl https://github.com/.../releases/download/...` | `cli` |
| 4 | Mixed plugin + MCP (`che-zotero-mcp`) | both signals | `plugin+mcp` |
| 5 | Non-distribution (this repo without marketplace context) | no file in `bin/` matching, no marketplace.json ancestor | `n/a` |

## Cross-references

- `idd-close/SKILL.md` Step 6.5 — primary consumer of this contract
- `che-claude-config/rules/common-release-flow.md` — complementary release-tier trigger (post-release marketplace sync)
- `references/ic-r011-checkpoint.md` — canonical 3-option AskUserQuestion pattern that Step 6.5 conforms to
- `scripts/marketplace-members.py` — the marketplace half (#549)
- PsychQuant/issue-driven-development#66 — audit of `common-plugins.md` plugin-update Phase 1.5 cascade claim that D3 superset rule depends on
- PsychQuant/issue-driven-development#62 — test infra follow-up (will eventually validate the smoke matrix above)

## Versioning

This contract is **v1**. Breaking changes (e.g. adding required fields to `infer_distribution_type` output) increment to v2 and require coordinated update of all consumers (currently only `idd-close/SKILL.md`).
