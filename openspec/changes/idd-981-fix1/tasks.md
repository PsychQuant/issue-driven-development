## 1. 測試

- [x] 1.1 Example「a path is read back as git names it」：新的 `any-path.py` 用種子 981 產生 40 個檔名，經過真正的 `check` 與 `history` 走三輪；驗證：改動之前表格列不出 git 裡的名稱，8 個各審一次都回 `no loop seen`
- [x] 1.2 Example「what became of the file of the earlier rounds」：位置改寫在 code span 裡；沒有 code span 的舊報告另有兩項；另加兩筆輸入：檔案只是被刪掉，以及第二輪已經在別的檔、前一個檔之後才刪掉；驗證：把比對改成一律看最新的 commit，後一筆就失敗
- [x] 1.3 Example「what the answer says about the rule」：兩列的原因都比對到句尾；驗證：改動之前 `fix` 的那一項失敗
- [x] 1.4 requirement「A report shows where each round was held and whether the rounds go round」：同一個檔三輪都有、另一個檔最後一輪也有時，原因只寫一個檔；帶直線、反引號或換行的路徑不接受；驗證：改動之前兩項都失敗
- [x] 1.5 `fix-rounds.md` 的三種 `**Rule**:` 寫法、「問過人才刪」與「reviewer 舉的例子不是來源」各有一項檢查，叫修正補 Example 的兩處也各有一項；驗證：改動之前後兩項失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.4] requirement「A report shows where each round was held and whether the rounds go round」：`verifyhistory.py` 把位置與類別寫在 code span 裡，讀回來的路徑換成 git 的名稱，coordinator 寫的路徑也是，原因選檔案最少的一組；驗證：`verify-round` suite
- [x] 2.2 [after: 1.3] requirement「Rounds that go round get one fix that writes the spec first」：`stopmode.py` 的兩句原因；驗證：`idd-all-phase4-count` suite
- [x] 2.3 [after: 1.5] `references/fix-rounds.md`、`references/verify-round.md`、`references/spec-wrapper.md` 與兩份 SKILL.md：刪特例的程式在看到檢查失敗之後，`**Rule**:` 那一行沒有 plan 時另貼一則，位置要寫到行號，刪掉的檔案也算不在了；驗證：與規格逐句對照過

## 3. 收尾

- [x] 3.1 [after: 2.1, 2.2, 2.3] `CHANGELOG.md` 寫明路徑寫在 code span 裡，以及會有更多 run 停下而不合併；驗證：文字與程式一致
