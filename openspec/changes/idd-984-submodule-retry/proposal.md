**GitHub-side tracker**: #984

## Why

A Git transport interruption during recursive submodule checkout aborts a whole
rest run, even when the same checkout would succeed if tried again.

## What Changes

- On the observed HTTP/2 curl 92 or fetch-pack unexpected-disconnect diagnostic,
  retry recursive submodule update once in the same pinned temporary clone.
- An unsuccessful retry or an unrecognized failure still hands out nothing,
  retains the final Git diagnostic, and preserves the existing resumable exit 3.
- Keep hooks disabled and terminal credential prompts off for both attempts.

## Non-Goals

- No skipping required submodules, changing Git configuration, or removing
  partial directories.
- No automatic advance to the next issue after a persistent error. The existing
  stop/resume semantics remain intact.
- No claims about clone speed, nor submodule reference/object sharing before
  measuring it. The retry count, not the duration of each Git invocation, is bounded.

## Capabilities

- Modified: `idd-all-rest`.

## Impact

- `scripts/rest-queue.py` and the existing submodule scenario in its fixture suite.
- No genuine network failure or full remote repository benchmark is required by
  the deterministic fault injection tests.
