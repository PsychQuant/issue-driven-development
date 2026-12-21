**GitHub-side tracker**: #428

## Why

`openspec/specs/idd-clarify/spec.md` 仍要求 Step 4.8.A 以 `[ ! -t 0 ] || [ -n "$IDD_ALL_UNATTENDED" ]` 判定 unattended，表格欄名仍是 `Suggested canonical`。#123／#222 拿掉了 TTY 判定（harness 的 Bash 工具永遠沒有 TTY，照字面做每一次都是 unattended），skill 改用 `is_unattended`；#294 起欄名是 `Question for you`。規格與 skill、`references/unattended-contract.md` 不一致。

## What Changes

- requirement「Step 4.8.A SHALL detect unattended mode and write deferred rows with registry-cited reason」：判定改成 `scripts/lib/unattended-state.sh` 的 `is_unattended`（先看環境變數，再看 unattended run 的狀態檔），寫明 TTY 不算；五欄表的欄名改成 `Question for you`；no-TTY 那個 Scenario 改成狀態檔的 Scenario 與「standard input 不是 terminal 不算」的 Scenario；加一個 Example 與它的測試。
- requirement「Update mode SHALL preserve IC_R007 verbatim discipline」：`Suggested canonical field` 改成 `Question for you field`。
- Purpose 一段的判定式照改（不在 requirement 裡，直接改主規格）。
- skill 不改：它已經是這樣做的（#728 修好了兩處 spec 路徑）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-clarify`: 兩條 requirement 的文字對上 skill。

## Impact

- Affected specs: `idd-clarify`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/tests/clarify-unattended/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/spec-path-refs/test.sh`（#728 審查留下的兩處：掃描讀不到時回報、`mktemp -d` 失敗時停下）
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
