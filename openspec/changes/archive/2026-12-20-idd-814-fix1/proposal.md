**GitHub-side tracker**: #814, #819, #812, #825

## Why

審查找到四處：Step 3.6 仍用前綴比對，`## Diagnosis Decisions` 會蓋過真正的 Diagnosis；`CHANGED_FILES` 看不到只在 merge commit 裡改的檔；`idd-diagnose` 的區塊一律寫 `sister-concern`；Stage 4.5 改寫 `.gitignore` 失敗時會留下半個檔，也沒人看結束碼。

## What Changes

- Step 3.6 的標題結尾照共用規則。
- `CHANGED_FILES` 讀 merge commit 相對第一個 parent 的 diff。
- `idd-diagnose` 的區塊傳 `SPAWN_KIND`。
- `.gitignore` 寫完才 rename，兩個呼叫處失敗時都退回 skip-commit。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-close-residue-acknowledgement`
- `idd-close-final-state`
- `idd-spawn-manifest`
- `git-ignore-block-writer-helper`

## Impact

- Affected specs: `idd-close-residue-acknowledgement`, `idd-close-final-state`, `idd-spawn-manifest`, `git-ignore-block-writer-helper`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/residue-prepend-note/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/close-semantic-final-state/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/prepend-note-placement/test.sh`
