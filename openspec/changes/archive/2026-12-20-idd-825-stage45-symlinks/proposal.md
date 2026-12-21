**GitHub-side tracker**: #825

## Why

#447 讓 `git-ignore-block.sh` 拒絕 symlink 的 `.gitignore`，但 `idd-issue` Stage 4.5 的 add-exception 分支自己還有三處寫入不檢查：`touch` 會把懸空 symlink 指到的檔案建出來（例如一個 git hook），兩處固定檔名 `.gitignore.tmp` 若是 tracked 的 symlink，`>` 會把 `.gitignore` 的內容寫進它指到的檔案。

## What Changes

- 分支一開始就檢查 `.gitignore` 是不是 symlink；是就不寫任何東西，退回 skip-commit。
- 兩處暫存檔改用 work tree 外的 `mktemp`，寫回時保留 `.gitignore` 的權限。
- suite 直接執行 skill 裡的那一段，不再維護一份複本。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `git-ignore-block-writer-helper`: 新增一條 requirement。

## Impact

- Affected specs: `git-ignore-block-writer-helper`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/stage45-carveout-migration/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
