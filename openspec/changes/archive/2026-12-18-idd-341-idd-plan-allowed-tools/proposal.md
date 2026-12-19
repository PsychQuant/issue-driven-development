**GitHub-side tracker**: #341

## Why

actionability gate 的四個 consumer（`idd-list`、`idd-all`、`idd-implement`、`idd-plan`）的 `allowed-tools` 同時太寬也太窄。太窄的一部分可以單獨修：`idd-plan` 的步驟會呼叫 `EnterPlanMode`、`ExitPlanMode`（Step 4，這個 skill 存在的理由）、`AskUserQuestion`、`TaskCreate`、`TaskUpdate`、`TaskList`、`Skill` 與 `Read`，清單裡卻只有 Bash 的前綴。`allowed-tools` 是預先核准、不是限制，缺一項就是一次權限提示，unattended 時會卡住。

## What Changes

- `idd-plan` 的 `allowed-tools` 加上它的步驟會呼叫的非 Bash 工具：`Read`、`EnterPlanMode`、`ExitPlanMode`、`AskUserQuestion`、`TaskCreate`、`TaskUpdate`、`TaskList`、`Skill`。不加 `Write`、`Edit`。
- `actionability-gate` suite 從 frontmatter 讀清單，逐一檢查。

## Non-Goals

這張 issue 的其餘三項不在這個 change，等維護者決定：

- 把四個 consumer 的 Bash 前綴縮窄（拿掉 `Bash(python3:*)`、`Bash(git:*)`，`gh` 只留用到的子命令）。既有的測試釘住四個 consumer 都有 `Bash(python3:*)`，而這些 skill 的 bash 區塊大量以 `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/…"` 執行；縮窄之後 unattended run 會不會卡在權限提示，沒有測試抓得到。
- 讓 gate 區塊的第一行（`. "$CLAUDE_PLUGIN_ROOT/scripts/lib/actionability.sh"`）符合某一條清單。
- 四個 consumer 共用同一份清單。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `actionability-gate`: 新增一條：`idd-plan` 預先核准它的步驟會呼叫的非 Bash 工具。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
