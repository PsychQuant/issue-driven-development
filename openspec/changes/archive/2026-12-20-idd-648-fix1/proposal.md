**GitHub-side tracker**: #648

## Why

`idd-all` Phase 3b 還會用到 `discuss` 的內文，preflight 只確認另外三個。

## What Changes

- session 沒有 `spectra-discuss`、內文也印不出來時，略過 discuss，拿 Diagnosis 的 Strategy 直接 propose。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
