# idd-route — CLAUDE.md

## Purpose

Data-driven agent routing for IDD methodology. Wraps the [`PsychQuant/idd-route-swift`](https://github.com/PsychQuant/idd-route-swift) Swift binary, distributed via plugin auto-download (`bin/idd-route-wrapper.sh`).

Recommends the best agent (Codex, or one of the Claude models) for each new IDD issue based on observed track record per `(complexity, scope_class)` bucket with exponential decay. Falls back to a static heuristic rubric on cold start (< 5 data points in bucket).

The candidates are the agents recorded in the stats files, printed by `scripts/route-candidates.py` of the `issue-driven-dev` plugin (PsychQuant/issue-driven-development#950). Do not write a list of models into a skill or a document here. That plugin is not declared as a dependency, because everything else here works without it: `/idd-route:recommend` says how to install it when it is missing, and takes `--candidates` instead.

## Skills

| Skill | Purpose |
|-------|---------|
| `/idd-route:recommend` | Ad-hoc lookup: "given this issue's features, which agent should implement?" |
| `/idd-route:stats` | Human-readable markdown summary of routing-stats.jsonl |
| `/idd-route:backfill` | One-shot seed from past GH verify comments (cold start救星)。**Requires binary v0.3.0** (P2 of plan)。 |

## Hooks

(none — `idd-route` doesn't fire on tool events; the `issue-driven-dev` plugin's `idd-verify` / `idd-close` skills call the binary directly via `~/bin/idd-route`)

## Binary

Source: [`PsychQuant/idd-route-swift`](https://github.com/PsychQuant/idd-route-swift) — universal arm64+x86_64 macOS Swift binary.

Distribution: `bin/idd-route-wrapper.sh` reads `binaries.idd-route.version` from `plugin.json`, compares against `~/bin/.idd-route.version` sidecar, atomic-downloads from GH release if stale. It downloads the asset of that version with `curl -f` from its fixed address, and no other release: when it is missing, nothing is installed and no version is recorded (#463).

**SHA-256.** Before the file is made executable it is compared with `binaries.idd-route.sha256` of `plugin.json`. Another file is not installed and nothing is run. The wrapper compares the file in `~/bin` on every run too: another file, an older version included, is downloaded again, and it is not run when that fails (exit 1). While the field is missing, the installed file is not compared, and a download is installed with one line that says it was not checked. A program that calls `~/bin/idd-route` directly gets no check. Record it whenever `binaries.idd-route.version` changes, in the same commit, from the release the maintainer built:

```bash
curl -fsSL https://github.com/PsychQuant/idd-route-swift/releases/download/v<version>/idd-route | shasum -a 256
```

The pinned version is `binaries.idd-route.version` in [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json); it is not repeated here.

## Stats data flow

```
idd-verify (in issue-driven-dev) ─→ ~/bin/idd-route record ... --outcome in_review
                                            └─→ <repo>/.claude/.idd/routing-stats.jsonl
                                            └─→ ~/.cache/idd-route/stats.jsonl (mirror)

idd-close  (in issue-driven-dev) ─→ ~/bin/idd-route update-outcome ... --outcome merged|abandoned
                                            └─→ append a new record (jsonl is append-only)

idd-diagnose (in issue-driven-dev) ─→ ~/bin/idd-route recommend ...
                                            └─→ stdout JSON {recommended, confidence, ...}
```

The `issue-driven-dev` skills invoke the binary at `~/bin/idd-route` directly (NOT via `${CLAUDE_PLUGIN_ROOT}/../idd-route/bin/...`) — decouples plugin path layout from skill code; idd-route binary can also be installed via `harness-devtools:cli-install` for non-IDD users.

## Three-tier config injection

```
1. <repo>/.claude/idd-route.json     ← per-project (highest priority)
2. ~/.cache/idd-route/config.json    ← per-machine
3. Built-in defaults                 ← in PsychQuant/idd-route-swift
```

Plus kill-switch:

```bash
touch ~/.cache/idd-route/disabled    # `idd-verify` skips record call entirely
```

Schema (all optional):

```json
{
  "enabled": true,
  "global_mirror": true,
  "decay_half_life_days": 30,
  "min_data_points": 5
}
```

## Format spec

`routing-stats.jsonl` schema documented in [`PsychQuant/idd-route-swift README.md`](https://github.com/PsychQuant/idd-route-swift#schema). Append-only; forward-compatible; reader tolerates new optional fields.

## References

- [`signal-vocabulary.md`](references/signal-vocabulary.md) — controlled signal terms used by `--signals` flag
- [`static-heuristic.md`](references/static-heuristic.md) — cold-start fallback rubric
- [`PsychQuant/idd-route-swift`](https://github.com/PsychQuant/idd-route-swift) — binary source repo
- [`PsychQuant/issue-driven-development/plugins/issue-driven-dev`](../issue-driven-dev) — IDD core plugin (consumes idd-route via direct binary calls)

## Why a separate plugin

Could be inlined into `issue-driven-dev`, but as a separate plugin:

- Binary lifecycle is independent (idd-route-swift releases on its own cadence)
- Other tools / CI / standalone scripts can depend on idd-route without bringing in IDD core
- Skills are discoverable via `/idd-route:*` namespace
- User can disable just routing (uninstall idd-route) while keeping IDD core
