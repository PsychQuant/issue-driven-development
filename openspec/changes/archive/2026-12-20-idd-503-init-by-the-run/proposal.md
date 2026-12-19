**GitHub-side tracker**: #503

## Why

repo 沒有規格目錄時，preflight 叫人自己跑 `spectra init`，無人值守的 run 就停在那裡，一個 commit 都沒有。維護者的決定（2026-11-11、2026-11-16 重申）：由 IDD 自己在 repo 裡建，然後繼續。

## What Changes

- `spec-change.py init`：在最上層跑 `spectra init --tools claude`，把產生的檔案放進目前 branch 的一個獨立 commit。
- 要寫規格而 preflight 回 `init-openspec` 時，wrapper 與 `idd-all` Phase 3b 跑它、重跑 preflight，不停下。

## Non-Goals

- 不推預設 branch：PR path 的 commit 在這張 issue 的 branch 上，跟著 PR 審與合併。
- 不採用 Spectra 寫進 `.claude/settings.json` 的 `includeGitInstructions`：它改的是 Claude Code 在整個專案的行為，規格用不到，所以還原。
- third-party clone、linked worktree 與 `"spec": "none"` 的 repo 不建。
- 規格目錄在、只缺 skill 檔的 repo 不補檔：照 #648 的做法讀 `spectra instructions --skill`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `spec-on-every-issue`: 修改、新增 requirement。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/spec-change.py`, `plugins/issue-driven-dev/references/spec-wrapper.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/spec-stage/test.sh`
