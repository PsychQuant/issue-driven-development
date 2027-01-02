## 1. 測試（先寫，先看到失敗）

- [x] 1.1 Example「what an update of the desktop app that goes wrong leaves」：suite `spectra-current`，假的 `brew` 像真的一樣先拿走 app；新版不能用、app 不見、SIGTERM、SIGKILL、留不了複本、放不回去各跑一次，前後都問真的 preflight；驗證：修正前的程式上失敗
- [x] 1.2 Example「what an update that is cut short leaves」新增的列：新版在原位確認時收到 SIGTERM；只有 script 收到 SIGTERM 而假的 `npm` 繼續跑；驗證：前一個在修正前的程式上失敗，後一個只改規格，程式本來就這樣
- [x] 1.3 Example「what happens to a copy that npm installed」新增與改寫的列：`LICENSE` 不同或不見、旁邊不能寫、看另一個日期資料夾的 run、下載途中有人裝了別的版本；把印出的查原因指令用 bash 與 zsh 各跑一次；驗證：修正前的程式上失敗
- [x] 1.4 Example「where the update is called」：契約與三個 skill 的每一句都比對整句，契約的那一段從另一個資料夾執行；驗證：在複本裡把第三輪報告列的六句改反，各有檢查失敗
- [x] 1.5 假的 `npm` 記下沒有帶 `-g` 的呼叫；驗證：在複本裡拿掉 `npm config get` 的 `-g` 時失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2, 1.3] `scripts/spectra-current.sh`；驗證：suite 0 失敗，用 bash 3.2 跑也一樣；用真的 npm、自己寫的 package 與本機 registry 再跑一次
- [x] 2.2 [after: 1.4] `references/spec-wrapper.md` 第 1 步的「保持 Spectra 最新」
- [x] 2.3 `scripts/spec-preflight-early.sh` 的說明、`references/claude-code-remote-tools.md`、plugin 的 README 與 `CHANGELOG.md`
