**GitHub-side tracker**: #748

## Why

spec preflight 的區塊照 session 的 PATH 找 `gh`、`python3`、`jq`。PATH 有空的或相對的項目時，會先執行 repo 裡同名的檔案。

## What Changes

- 契約第 1 步的區塊、`idd-all` 的複本與 `spec-preflight-early.sh` 只用 PATH 的絕對項目。不採「有相對項目就停下」：這種 PATH 很常見，停下會擋住與這件事無關的 run。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/spec-preflight-early.sh`, `plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh`
