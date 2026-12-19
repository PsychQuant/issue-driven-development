**GitHub-side tracker**: #437

## Why

`idd-clarify`（六個 bash 區塊）、`idd-issue`（來源外掛的檢查）與 `references/cross-repo-cwd.md` 的區塊呼叫沒有定義的 `abort` 或 `abort_source_unsupported`。每個區塊是一次獨立的 shell、沒有 `set -e`，所以只印出 command not found 就往下跑：缺 issue 號、列號不是數字、缺外掛時都沒有停。

## What Changes

- 這些區塊各自在開頭定義它呼叫的函式，與 #656 在 `idd-all` 的做法相同；`idd-issue` 的訊息就在函式裡。
- `skill-abort-defined` 掃全部的 `skills/*/SKILL.md` 與 `references/*.md`，認得寫在 case 標籤同一行的呼叫與 `abort_` 開頭的名稱。

## Non-Goals

- `abort` 不清 unattended 標記：`idd-clarify` 與 `idd-issue` 不設標記，`idd-all` 的清理照它自己的清單。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-clarify`: 見 delta。

## Impact

- Affected specs: `idd-clarify`
- Affected code:
- Modified: `plugins/issue-driven-dev/skills/idd-clarify/SKILL.md`, `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`, `plugins/issue-driven-dev/references/cross-repo-cwd.md`
