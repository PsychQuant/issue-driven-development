## 1. 先驗證交付方式

- [ ] 1.1 確認「下載來源」：雲端 session 對沒有掛上的 public repo 的 Release 檔案與 `raw.githubusercontent.com` 各下載一次，結果寫進 `plugins/issue-driven-dev/references/claude-code-remote-tools.md`，並決定要不要 `idd-binaries` 分支；驗證：該檔案寫明日期、HTTP 結果與採用的來源，內容審閱

## 2. Package 與文字層

- [ ] 2.1 「One record names the executable of a plugin」與「執行檔的版本與紀錄檔」：package 編得出 `idd`，`idd version` 印出版本；驗證：在 macOS 與 Linux 執行 `swift build` 後，`idd version` 的輸出等於 `release.txt` 的 `version`
- [ ] 2.2 [after: 2.1] 「The package builds without a network and stays small」與「不用完整的 Foundation」：PCRE2 10.50 的原始碼連同授權檔放進 package；相依套件沒有確切版本或 Linux 執行檔超過 20 MB 時測試失敗；驗證：`scripts/tests/idd-binary-release/test.sh` 裡相依套件寫法的五列與大小上限
- [ ] 2.3 [after: 2.2] 「A pattern gives the matches Python gives」與「文字層用 PCRE2」：`make_python_text.py` 產生比對表，Swift 的結果逐列相同；驗證：`swift test`，以及重新產生的 JSON 與 repo 裡的相同
- [ ] 2.4 [after: 2.2] 「Text is read the way the Python programs read it」：切行與字串相等照 Python，其他 target 用到 Swift 的 `Regex` 時測試失敗；驗證：`swift test`，以及在副本裡加一行 `Regex` 後掃描會失敗
- [ ] 2.5 [after: 2.3] 「A pattern that cannot be decided is an error」：超過回溯上限時丟出錯誤，不回「沒有符合」；驗證：`swift test` 的 `(a+)+$` 案例

## 3. 啟動程式

- [ ] 3.1 [after: 2.1] 「The launcher runs exactly the named version」與「啟動程式怎麼找執行檔」：`scripts/idd` 照順序找執行檔，參數、stdin、stdout、stderr 與結束碼原樣通過；驗證：`scripts/tests/idd-launcher/test.sh` 的五種情況，bash 5 與 bash 3.2
- [ ] 3.2 [after: 3.1] 「A download is used only when its SHA-256 is the recorded one」：核對不符、404、連不上各有明確結果，兩個同時下載也只留下一個完整的檔；驗證：同一個 suite，用假的 `curl`，不連網
- [ ] 3.3 [after: 3.1] 「Without an executable the launcher stops and says what to do」與「本機編譯」：以 69 結束，stdout 是空的，macOS 沒有開發工具時不啟動 `swift`；驗證：同一個 suite，用假的 `swift`、`xcode-select` 與 `uname`

## 4. 新舊對照

- [ ] 4.1 「The old and the new program are compared on the same cases」與「新舊對照」：`scripts/port-parity.sh` 找得出四種差異，沒有案例時以 2 結束；驗證：`scripts/tests/port-parity/test.sh` 的六列，bash 5 與 bash 3.2

## 5. 發布、CI 與說明

- [ ] 5.1 [after: 2.2] 「A release is made from main, tried, and never replaced」與「發布順序」：`scripts/release-idd-binary.sh` 在六種狀態各停在該停的地方，沒有維護者同意時不上傳；驗證：`scripts/tests/idd-binary-release/test.sh`，用假的 `gh`、`codesign` 與 `xcrun`
- [ ] 5.2 [after: 2.1] 「A changed package without a new executable is noticed」：發 plugin 新版前的檢查比對 `source`；驗證：同一個 suite 的三列
- [ ] 5.3 [after: 2.5] CI 在 Linux 與 macOS 編譯 package、跑測試，並重新產生比對表；驗證：PR 上兩個工作都通過
- [ ] 5.4 [after: 3.3] README 的 Requirements 說明執行檔從哪裡來、放在哪裡、離線時怎麼辦，並更正「其餘 suite 只在 bash 5 跑」那一句；CHANGELOG 寫在 `[Unreleased]`；驗證：內容審閱
