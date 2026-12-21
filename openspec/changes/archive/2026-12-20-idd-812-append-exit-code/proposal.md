**GitHub-side tracker**: #812

## Why

`idd-implement` Step 5.7 呼叫 `manifest-append.sh` 之後接 `2>/dev/null || true`。沒有 manifest 本來就是結束碼 0，所以這個尾巴只會藏住真正的失敗。同樣的尾巴曾讓 `idd-close` 一個每次都失敗的呼叫好幾個月沒人發現（#539）。`idd-diagnose` 與 `idd-plan` 只用文字描述這個呼叫，suite 讀不到它們傳什麼值。

## What Changes

- 失敗時印一行，含結束碼；script 自己的訊息照樣顯示；步驟往下走。
- `idd-diagnose` 與 `idd-plan` 各有一段照原文執行的呼叫。
- suite 檢查每一個照原文的呼叫沒有藏住 stderr 或結束碼。

## Non-Goals

- `manifest-append.sh` 本身不改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-spawn-manifest`: 新增一條 requirement。

## Impact

- Affected specs: `idd-spawn-manifest`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
