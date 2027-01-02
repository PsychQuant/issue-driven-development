# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **A SHA-256 for the binary (PsychQuant/issue-driven-development#463).** With `binaries.idd-route.sha256` in `plugin.json` the wrapper compares the download before it makes it executable; a file that is not the recorded one is not installed and nothing is run. It compares the installed file on every run too: another file, an older version included, is downloaded again, and is not run when that fails. The value of v0.3.0 is recorded: it is the file of that release as GitHub served it on 2027-01-01, not compared with a build of the source. Change `idd-463-route-binary-check`.

### Changed

- **The candidates of `/idd-route:recommend` are the recorded agents (PsychQuant/issue-driven-development#950).** The default was a list of 4.x models, so records of newer ones, and of `claude-fable-*`, matched no candidate. The skill now asks `scripts/route-candidates.py` of the `issue-driven-dev` plugin; without that plugin, pass `--candidates`. The README, `CLAUDE.md` and the descriptions name no model list any more.
- `/idd-route:backfill` says that the pinned binary writes `claude-opus-4.7` for every branch that is not a codex one, whichever model did the work.
- **`/idd-route:backfill` counts first and writes only after you agreed (PsychQuant/issue-driven-development#964).** The first run is a dry run. Before the question, which names the repository and the stats file, it tells you what the records are worth: the score of a record is the highest one unless the report used `P1` or `BLOCKING`, five records of one agent keep the global records out of a recommendation for a small `Simple` issue, the records of codex do not count, a Closing Summary with the text `Verify:` is taken for a report, nobody checks who wrote the comment, and the agent is one of two fixed names, whichever model did the work. A run that ends with an error is not reported as 0 records, and may have written a part of them. Without `--since` there is no lower date any more; the skill used to pass 2026-01-01. Of `gh`, only `gh issue list` is approved in advance now.

### Fixed

- **`/idd-route:backfill` and `/idd-route:stats` run as they are written (PsychQuant/issue-driven-development#964).** The backfill passed `--gh-token`, an option that the binary does not have, so every run ended with an error and wrote nothing. Both read a folder that nobody had set, so `stats` looked at a file that is not there and said that there is no data. Both blocks now carry their values at the start, and stop with one line that names the value when one is missing or wrong; the folder has to be a full path. The text of the backfill says what v0.3.0 does: Complexity, round trips and outcome are fixed values and are not read from the issue, `HIGH` and `CRITICAL` findings are not counted, and a run never ends when the comments of one issue are longer than 64 KB. The text of `stats` no longer says that its half-life changes a recommendation, says that the agent names in its tables are data, and says that a backfilled record has the same round trips, outcome, scope and Complexity whatever the issue was like, a fixed agent name, and no `HIGH` or `CRITICAL` finding in its average of blocking ones. Changes `idd-964-route-blocks`, `idd-964-fix1`, `idd-964-fix2`, `idd-964-fix3` and `idd-964-fix4`.
- **`/idd-route:backfill` no longer presents a guessed `Simple` as a parsing rule (#338).** The skill said that a diagnosis
  without a tier falls back to `Simple`. It now says what the Complexity column of backfilled records is: a best-effort
  value for statistics, in which `Simple` can also mean "no usable tier", and which must not be read as the verdict of the
  actionability gate. It also says what the binary should write instead, `unknown`; the pinned v0.3.0 does not do that yet.
  Change `idd-338-backfill-complexity-not-a-verdict`.
- **The wrapper installs the version the plugin names or nothing (PsychQuant/issue-driven-development#463).** When that release was missing it took `releases/latest` without a word and still recorded the named version; now nothing is installed, an older binary goes on with a warning (not when a SHA-256 is recorded, see below), and no version is recorded. An HTTP error page is no longer saved as the binary (`curl -f`, https only). The asset has a fixed address, so `gh` and the API are not asked any more. An interrupted download leaves no temporary file in `~/bin`.

## [0.2.0] - 2026-05-02

### Changed
- Pinned binary version `binaries.idd-route.version`: 0.2.0 → 0.3.0. Wrapper auto-downloads new binary on next invocation (atomic swap; `~/bin/.idd-route.version` sidecar tracks installed version).

### Added
- `/idd-route:backfill` skill is now functional (was placeholder in v0.1.0 — the underlying `idd-route backfill` command shipped in idd-route-swift v0.3.0).
- Companion: idd-close Step 4.5 in issue-driven-dev v2.38.0+ now successfully calls `idd-route update-outcome` instead of gracefully no-op'ing on command-not-found.

## [0.1.0] - 2026-05-02

### Added
- Plugin shell for `PsychQuant/idd-route-swift` Swift binary (v0.2.0).
- `bin/idd-route-wrapper.sh` — version-aware auto-download (mirrors `che-word-mcp` pattern). Reads `binaries.idd-route.version` from `plugin.json`, compares against `~/bin/.idd-route.version` sidecar, atomic-downloads from GH release if stale. Uses `gh api` if available (auth'd, high rate limit), falls back to `curl` (60/hr unauth limit).
- `/idd-route:recommend` skill — ad-hoc agent recommendation lookup. Reads per-repo `routing-stats.jsonl` + optional `~/.cache/idd-route/stats.jsonl` global mirror; falls back to static heuristic when < 5 data points (exit code 3).
- `/idd-route:stats` skill — markdown summary of routing-stats by agent + by `(agent × complexity × scope_class)` bucket.
- `/idd-route:backfill` skill — placeholder for binary v0.3.0's backfill command (one-shot seed from GH verify comment history). Skill ships now; binary support lands in P2 of the rollout plan.
- `references/signal-vocabulary.md` — controlled vocabulary for `--signals` flag (12 named signals: explicit_acceptance, single_handler, design_negotiation, sibling_sweep_needed, etc) with detection heuristics + per-signal scoring weights.
- `references/static-heuristic.md` — full static fallback rubric documentation, calibration notes, update procedure when data shows the rubric needs adjustment.
- `CLAUDE.md` — plugin design philosophy, three-tier config injection, stats data flow, why-separate-plugin rationale.

### Changed
- Plugin is intentionally thin — the 3 skills are mostly argv-passthrough to `~/bin/idd-route`. Interesting logic lives in the Swift binary (`PsychQuant/idd-route-swift`).
- `issue-driven-dev` plugin (sibling in this marketplace) doesn't need this plugin to be installed for its core workflow, but if installed, `idd-diagnose` / `idd-verify` / `idd-close` call `~/bin/idd-route` directly to record + recommend.
