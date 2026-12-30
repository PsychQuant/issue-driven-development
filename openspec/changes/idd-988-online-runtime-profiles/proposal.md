# Portable online IDD runtime profiles and single/multi mode

**GitHub-side tracker**: #988

## Why

Claude Cloud's existing online case is host-specific. Reading the canonical
skills in another host is useful but must not imply loaded hooks, authorization,
or completed independent review.

## What Changes

- Add a shared, side-effect-free preflight and handoff contract with separate
  environment, interaction, host, single/multi and chain/node choices (chain default).
- Add portable named-issue and direct-request intake entry guidance to the canonical skill, preserving
  unqualified Claude/local invocation.
- Distinguish missing runtime capabilities, local test results and independent
  review. Only actual canonical gate results authorize external writes or
  verification.
- Specify approval-bound new issue intake and dedup, draft PR evidence and exact-head handoff, with live adapter
  integration and native end-to-end verification as explicit remaining work.

## Capabilities

### New Capabilities

- `online-runtime-profile`: deterministic offline planning and handoff
  routing; fail closed when required observations are missing.

### Non-goals

This first change does not implement another SDK pipeline, modify credentials,
automatically install runtime dependencies, implement duplicate queue dispatch,
or permit publication without the canonical gates. It does not claim completed
three-host live integration or relax the native cloud rest/chain guard.
