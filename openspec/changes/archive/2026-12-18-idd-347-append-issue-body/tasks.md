測試在 `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh` 的 A16 與 Part B（檢查上方有 `spec-example: append-vs-modify-discipline / --append on an issue body`），以及 `scripts/tests/in-place-correction/test.sh` 的 a6。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 A16：Example 兩張表的每一列，加上 idd-update 的 splice 重建後文字仍在、idd-clarify 的區塊不含補的文字、備份檔名與內容；Part B 在 zsh 與 bash 下經 SKILL 的區塊跑一次；a6 的 parse-args 三列；驗證：改 helper 前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `_parse_args` 與 `prepare` 讓 `issue:<N>` 接受 `--append`；`_issue_append` 找插入點、組出新正文並重新解析比對；`_edit_prepare`／`_edit_apply` 依目標種類選端點、作者閘門的引數、備份檔名與 egress 的動詞；驗證：A16 全過
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md`：目標表、mode 表、新的一節〈`--append` 到 issue 正文〉、備份檔名；驗證：A16 的 SKILL 檢查通過

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 edit-run、in-place-correction、correct-flow、idd-edit、idd-edit-contract、issue-write-back；驗證：0 失敗
