## 1. 區塊

- [x] 1.1 Example「the silent gates in a new shell」新增的列；驗證：suite `self-contained-gates`，對照修改前的 SKILL.md 失敗
- [x] 1.2 [after: 1.1] requirement「A gate that was silent on an empty value stops, and prints what the next block reads」：`idd-verify` Step 0.5 收下 `none`，`idd-issue` Step 3.B、Step 3.5 與 Stage 4.5；驗證：suite `self-contained-gates`
- [x] 1.3 Example「what stops a converted block」；驗證：suite `self-contained-gates`，新寫的列對照修改前的 SKILL.md 失敗
- [x] 1.4 [after: 1.3] requirement「A converted block stops before its first write when something it needs is missing」：`idd-issue` Step 1、Step 3.B 與 Stage 4.5，`idd-close` Step 3.6；驗證：suite `self-contained-gates`

## 2. 掃描

- [x] 2.1 Example「what the scan counts」新增的列；驗證：suite `cross-block-vars`，寫程式前失敗
- [x] 2.2 [after: 2.1] requirement「The scan sees functions, arguments and unlabelled fences, and exempts no skill」：`scripts/lib/skillblocks.py`、`scan.py`、`limits.tsv`；兩個虛擬碼區塊改標 `text`；驗證：suite `cross-block-vars`
- [x] 2.3 讀 `idd-all` 區塊的兩支測試也讀有工具呼叫的 `text` 區塊；驗證：suite `spectra-install`，以及 `cloud-session` 的文字檢查

## 3. 測試與文件

- [x] 3.1 `block-values` 新增的種類也檢查 stdout；驗證：在複本裡讓 helper 印出這些值，測試失敗
- [x] 3.2 `references/self-contained-blocks.md`、`.claude/rules/self-contained-bash-blocks.md`、`CHANGELOG.md`
