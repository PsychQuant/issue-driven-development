測試在新的 suite `plugins/issue-driven-dev/scripts/tests/prepend-note-placement`，執行的是每一個檢查本身，不是它的複本；上方有 `spec-example: append-vs-modify-discipline / where a prepended note goes`。

## 1. 測試

- [x] 1.1 每一種開頭的留言，在加附註之前、加一次、加兩次之後，都讓認它的檢查跑一次；留言的內容一行不少；不在列舉裡的開頭照舊放最上面；驗證：實作前 63 項失敗，而「加附註之前」的全部通過

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-edit-helper.py`：兩份封閉列舉、`_opening_end`、`_prepend_note`；驗證：suite 全過
- [x] 2.2 [after: 2.1] `skills/idd-edit`、`skills/idd-comment`、`rules/append-vs-modify.md`、CHANGELOG

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 prepend-note-placement、edit-run、residue-prepend-note、in-place-correction；驗證：皆 0 失敗
