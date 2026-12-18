**GitHub-side tracker**: #407

## Why

PR #799 的審查指出：read guard 放行「整個指令就是 `git clean -fx`」這一種寫法，理由是不帶 `-d`、不接路徑時 git 不會進入歸檔目錄。但歸檔所在的目錄裡有被追蹤的檔案時 git 會進去，`-x` 仍會刪掉歸檔（git 2.55 實測）。從指令看不出是不是這種情況。

## What Changes

- 拿掉那一種放行：在歸檔附近，指令有 git clean 加上帶 `x` 或 `X` 的短旗標就擋，試跑（`-nx`）也擋。
- requirement 的「git 何時會刪」由兩種改為三種，第三種是歸檔目錄有被追蹤的檔案時單獨的 `-x`／`-X`；加上 Example「a tracked file in the archive directory」。
- 拒絕訊息、hook 的 docstring、`skills/idd-edit/SKILL.md` 與 CHANGELOG 同步。

## Non-Goals

- 不帶 `x`、`X` 的 `git clean`（`-fd`、`-f`、`-n`）照舊不擋。
- 範圍仍只看工作目錄。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `correction-archive`: git clean 規則不再有放行的寫法。

## Impact

- Affected specs: `correction-archive`
- Affected code:
  - Modified: `plugins/issue-driven-dev/hooks/archive-read-guard.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-edit/SKILL.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
