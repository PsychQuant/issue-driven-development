測試在 `plugins/issue-driven-dev/scripts/tests/idd-clone/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/close-routing-outcome/test.sh`。

## 1. 測試

- [x] 1.1 `scripts/tests/idd-clone/test.sh`：建 clone、重用、`ci` 欄位的每一列、停下的每一列、`in-clone`，以及 `idd-implement` Step 0.4、`idd-verify` Step 5d、`references/worktree-isolation.md` 的文字；驗證：helper 還沒有時整個 suite 失敗；helper 寫好、skill 與文件還沒改時 8 項失敗
- [x] 1.2 `scripts/tests/close-routing-outcome/test.sh`：帶 mark 的 clone 不呼叫 `idd-route`、印一行說明；沒有 mark 的照舊；驗證：對修改前的 `idd-close` 6 項失敗，修改後 93 項全過

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/idd-clone.py`：`create` 與 `in-clone`
- [x] 2.2 [after: 2.1] `skills/idd-implement/SKILL.md` Step 0.4 改呼叫 `idd-clone.py create`，刪掉「要寫規格的 issue 不能在 linked worktree 裡做」那一段
- [x] 2.3 [after: 2.1] `skills/idd-verify/SKILL.md` Step 5d 與 `skills/idd-close/SKILL.md` Step 4.5：在 clone 裡不寫、印一行
- [x] 2.4 [after: 2.2] `references/worktree-isolation.md`、`references/working-tree-writers.md`、`references/spec-wrapper.md`、`references/agent-routing.md`、`skills/idd-all/SKILL.md` 批次模式那一行、規格的 Purpose 段

## 3. 驗證

- [x] 3.1 [after: 2.4] 改到的與讀到改過檔案的 suite 在 bash 5 與 `/bin/bash` 3.2 各跑一次；`spectra validate --all`
