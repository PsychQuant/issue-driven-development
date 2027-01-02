## 1. 掃描

- [x] 1.1 Example「what the scan counts」新增的列，以及 300 個隨機檔案的比對（種子 414）；驗證：suite `cross-block-vars`，寫程式前失敗
- [x] 1.2 [after: 1.1] requirement「The scan sees functions, arguments and unlabelled fences, and exempts no skill」：`fences()` 讀引用裡的 fence，`limits.tsv` 重新量；驗證：suite `cross-block-vars`
- [x] 1.3 `skill-abort-defined` 也讀有工具呼叫的 `text` 區塊；驗證：suite `skill-abort-defined`，先失敗

## 2. 區塊

- [x] 2.1 Example「what the helper answers」每一列都看 stdout，加上含換行的路徑；驗證：suite `block-values`，新增的列先失敗，印出值的假 helper 也讓它失敗
- [x] 2.2 [after: 2.1] requirement「A block checks the values it carries」：`block-values.py` 拒絕含控制字元的路徑，範圍限定在兩份清單的區塊；驗證：suite `block-values`
- [x] 2.3 Example「what stops a converted block」新增的列；驗證：suite `self-contained-gates`，對照修改前的 SKILL.md 失敗；紀錄檔寫不成與沒有工作樹這兩列本來就通過，只補測試
- [x] 2.4 [after: 2.3] requirement「A converted block stops before its first write when something it needs is missing」：`idd-close` Step 3.6，`idd-issue` Step 1、Step 3.5 與 Stage 4.5，`idd-update` Step 4；驗證：suite `self-contained-gates`

## 3. 文件

- [x] 3.1 `idd-issue` 說明 `abort` 的文字改成會寫一份最小的紀錄；`references/self-contained-blocks.md`、`CHANGELOG.md`
