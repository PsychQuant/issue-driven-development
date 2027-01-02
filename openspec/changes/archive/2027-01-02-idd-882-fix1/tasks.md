## 1. 先前的 verify

- [x] 1.1 Example「what Phase 5 pushes」：在真的 repository 跑 skill 的 Phase 5，從第一行到寫出 verify 那一行；驗證：修正前的程式把有安全漏洞列的 branch push 到 origin，修正後不 push
- [x] 1.2 [after: 1.1] requirement「A run that stopped before verify goes by the newest verify report」：`earlier-verify.py` 與 Phase 5 的呼叫；驗證：`earlier-verify` suite 0 失敗，bash 與 zsh 都跑
- [x] 1.3 [after: 1.2] Example「who merges the pull request」：`Needs decision`、`Rejected` 的列與原本寫由人決定的正文；驗證：同一個 suite

## 2. 規格與程式一致

- [x] 2.1 Example「what the field and the flag give」：讀不懂的設定檔；驗證：測試從 Step 0.2 找設定檔的那一行跑起，run 以那裡的 abort 結束
- [x] 2.2 Example「what the close stage does」：從真的 `init` 與 Phase 6 的清理留下的紀錄開始；驗證：只帶 `--accept-report` 停下，跑過 `gate` 之後合併
- [x] 2.3 Example「which run stops before verify」新增值遺失的兩列；驗證：Phase 4 的區塊以 1 結束並寫出是哪一個值
- [x] 2.4 Example「what the pull request says」：讀不到停止模式時寫由人決定；驗證：把紀錄的 `verify_stop` 改成不認得的字，用真的 `next` 跑
- [x] 2.5 [after: 1.3] `idd-all-rest` 的「Open pull requests are handled before the issues」指到新的 requirement；驗證：`rest-queue` 的「every text Phase 5 can write」多兩列
