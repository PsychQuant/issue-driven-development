## 1. 測試

- [x] 1.1 suite `release-scope`：每個 Example 一段，用假的 `gh`、`claude` 與一個 bare `origin`
- [x] 1.2 suite `skill-description-contract`：人打的命令改成五個；驗證：改文件之前 E1、E4、E5 失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「The check puts the facts of a release side by side」「The lowest number that fits is computed, and a person may choose a higher one」「What was not read is said」：`release-scope.py check`；驗證：suite `release-scope`，以及在這個 repo 上對 7.1.0..9c48facb 與 PR 962 的內容各跑一次
- [x] 2.2 [after: 1.1] requirement「Only a person publishes」「A released version is installed once more」：`ready`、`installed` 與 `skills/idd-release/SKILL.md`；驗證：suite `release-scope`，以及用 `installed` 裝一次真的 7.2.0
- [x] 2.3 [after: 1.2] requirement「A person types a closed list of commands」：README、`CLAUDE.md`、`references/usecase-routing.md`、`docs/commands.md`、`CHANGELOG.md`；驗證：suite `skill-description-contract`、`docs-catalog-sync`
