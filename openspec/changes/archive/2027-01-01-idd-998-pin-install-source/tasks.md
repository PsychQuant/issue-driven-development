## 1. 測試

- [x] 1.1 Example「the plugins of this repository」、「a merge after the release」：新的 suite `marketplace-pins` 讀真正的 `marketplace.json`，並用測試自己建的 repo 確認合併之後仍裝到上一個發布的版本；驗證：改 `marketplace.json` 之前失敗
- [x] 1.2 Example「the answer for each source」：同一個 suite 逐列比對輸出與結束碼；驗證：把比對 tag 或版本的那一行拿掉會失敗
- [x] 1.3 Example「the commit and its tag」：同一個 suite 執行 README 寫的指令；驗證：拿掉 `--atomic` 會失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「Every plugin is installed from a released version」：新增 `scripts/marketplace-pins.py`，`marketplace.json` 的兩個 `source` 改成指定 tag 與 commit，`tests.yml` 加一個 job；驗證：對 GitHub 跑 `marketplace-pins.py check`，兩個都是 ok
- [x] 2.2 [after: 1.3] requirement「A release moves the entry and its tag together」：README 加「發布新版」與怎麼試 `main`，`skills/idd-all/SKILL.md` 的已知限制改成現在的情況，`CHANGELOG.md` 加一條；驗證：suite 0 失敗
