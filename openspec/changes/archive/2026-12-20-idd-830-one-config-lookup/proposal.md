**GitHub-side tracker**: #830

## Why

找 IDD 設定的程式有好幾份：`idd-issue`、`idd-all`、`idd-clarify`、`idd-verify`、`config-protocol.md` 各內嵌一份，`process-attachments.sh` 另有一份已經修過的（#636）。內嵌的幾份會用外層別的 repo 的設定，issue 開到外層 repo。

## What Changes

- 新的 `scripts/find-idd-config.sh` 是唯一的實作，規則照 `process-attachments.sh`：在 git repo 裡只找這個 repo 的設定。上面每一處都改成呼叫它，`check-closed-without-summary.sh` 也是。
- **BREAKING**：放在「不是 git repo 的上層資料夾」的設定，不再對底下的 repo 生效（維護者 2026-12-19 的決定）。每個 repo 要有自己的設定，否則用自己的 `origin`。
- superproject 設定裡的 `candidates` 在 submodule 裡只有寫了 `"submodules": "off"` 時才生效。
- `references/config-protocol.md` 的 mechanism 3.5、4 與相關表格照改。

## Non-Goals

- `spec_archive` 的查找（`spec-change.py`）：那個設定本來就放在 issue 所在的 repo，跨 repo 找是刻意的。
- global 層（`~/.claude/.idd/global.json`）不變，仍然只有 `check-closed-without-summary.sh` 讀。

## Capabilities

### New Capabilities

- `idd-config-lookup`: 哪一份 IDD 設定生效，由一支 script 回答。

### Modified Capabilities

(none)

## Impact

- Affected specs: `idd-config-lookup`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/find-idd-config.sh`
  - New: `plugins/issue-driven-dev/scripts/tests/find-idd-config/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/process-attachments.sh`
  - Modified: `plugins/issue-driven-dev/scripts/check-closed-without-summary.sh`
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-clarify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/config-protocol.md`
  - Modified: `plugins/issue-driven-dev/references/distribution-detection.md`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
