測試在 `plugins/issue-driven-dev/scripts/tests/edit-run/test.sh` 的 A18，上方有 `spec-example: issue-write-back / the label without the flag`。

## 1. 測試

- [x] 1.1 `edit-run` A18：英文、中文、只有數字、code fence 與行內 code 裡的中文、結尾的舊行、目標標題、標點、日文兩種、旗標優先；四個呼叫端不帶旗標；既有的 A5n、A5r3、A5r5、A5r8b 改成英文替換文字預期英文標籤；驗證：實作前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `idd-edit-helper.py`：`HAN_RE`、`_label_for`；驗證：suite 全過
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md`、`rules/issue-write-back.md`、CHANGELOG

## 3. 收尾

- [x] 3.1 [after: 2.2] 在 bash 5 與 `/bin/bash` 3.2 跑 edit-run、issue-write-back、in-place-correction、correction-archive、idd-edit；驗證：皆 0 失敗
