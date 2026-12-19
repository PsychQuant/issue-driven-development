**GitHub-side tracker**: #660

## Why

在沒有規格目錄的 repo，`links` 一律回 `error`；宣告 `no behaviour change` 的 issue 因此每一輪 verify 都有一列改什麼都消不掉的 Blocking。`archived` 對同一個宣告早就回 `pass`。

## What Changes

- `links` 多一個 `--file <留言>`：留言宣告的不是 change，而且範圍兩端都沒有任何規格檔時，回 `ok`，理由寫出宣告的形式。
- `idd-verify` 的規格對照把選出的 Implementation Complete 交給 `links`。

## Non-Goals

- 不加新的 status：`idd-verify` 把 `ok` 以外的結果都寫成 Blocking，規則不改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
