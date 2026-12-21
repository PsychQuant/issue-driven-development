**GitHub-side tracker**: #843

## Why

`idd-clone.py create` 只把主資料夾 `.claude/.idd/local.json` 的 `ci` 欄位複製進第二個 session 的 clone。有複製時，clone 有了自己的設定檔，往上找設定的讀取端先找到它，`pr_policy`、`verify_stop`、`merged_branch`、`project_tests` 都讀成沒設定；專案自己寫的 `test_command` 被 IDD 組的指令取代，而且沒有任何訊息。沒複製時，clone 沒有設定檔，往上找到主資料夾那一份，`project-test.py plan` 遇到 `test_command` 就 exit 6。

## What Changes

- `create` 在原本檢查 `ci` 的同一組條件下，把整份檔案逐位元組複製進 clone（來源檢查是 `scripts/lib/configsource.py`，#841）。
- 檔案沒有 `ci` 欄位時也複製。
- stderr 那一行改以 `config:` 開頭，四種：`config: copied`（列出檔案設了哪些最上層欄位，不印任何值）、`config: none`、`config: not copied`、`config: kept`。
- **BREAKING**（輸出）：原本以 `ci:` 開頭的那一行不再印出。

## Non-Goals

- 沿用舊 clone 時不覆寫它已有的設定檔，包括舊版 helper 寫的只有 `ci` 的那一份。
- 檔案裡以「這個 `.claude/` 所在資料夾」為基準的相對路徑（例如 `spec_archive` 的 key）不改寫：clone 是同一個 repo 的另一份工作樹，同樣的相對路徑指向對應的位置。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `concurrent-session-tree-lock`: 改寫 requirement「The standalone clone of an escalating session」，見 delta。

## Impact

- Affected specs: `concurrent-session-tree-lock`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/idd-clone.py`, `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh`
  - Modified: `plugins/issue-driven-dev/references/worktree-isolation.md`, `plugins/issue-driven-dev/references/working-tree-writers.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/CHANGELOG.md`
