**GitHub-side tracker**: #680

## Why

`idd-implement` 與 `idd-close` 用 `tree-$PPID` 當鎖的身分。區塊直接在 Bash 工具裡跑時 `$PPID` 是 Claude Code 的行程；同一段區塊包在自己的 shell 裡跑（`bash <<EOF`、script 檔）時 `$PPID` 是那個 shell。2026-12-20 重現：同一個 session 直接跑兩次都回 0，第三次經 `bash <<EOF` 跑回 3。session 被自己的鎖擋下，就多開一個 clone。

## What Changes

- `idd-tree-lock.sh` 新增 `--session-of <pid>`：id 取 `IDD_SESSION_ID`、`session-$CLAUDE_CODE_SESSION_ID`、`tree-<pid>` 中第一個有的；pid 取還活著的 `$CLAUDE_PID`，沒有才用傳進來的。
- 用 `--session-of` 而沒有設 `IDD_SESSION_ID` 時，鎖記的 pid 與啟動時間都跟自己相同，也算自己的鎖。
- `idd-implement` Step 0.4 的 acquire 與 `idd-close` Step 6.8 的 release 都改用它。

## Non-Goals

- `--id` 與 `--pid` 的行為不變。
- 同一個 session 的子代理之間仍不互相隔離（Case A）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 見 delta。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
- Modified: `plugins/issue-driven-dev/scripts/idd-tree-lock.sh`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-close/SKILL.md`, `plugins/issue-driven-dev/references/worktree-isolation.md`
