## 1. 測試

- [x] 1.1 Example「the hint for a missing dependency」：`runtime-compatibility` 的 suite 讀出每一個依賴的安裝指令，和 plugin.json 比對；驗證：改文字之前失敗，並用一份寫錯的文字確認會被列出
- [x] 1.2 Example「the blocks that install the plugin」：同一個 suite 讀出安裝本 plugin 的程式碼區塊，檢查三個 marketplace 都在安裝之前加入；驗證：改文字之前失敗，並用一份少一個的區塊確認會被列出

## 2. 文字

- [x] 2.1 [after: 1.1, 1.2] requirement「Install commands name the marketplaces that plugin.json declares」：`idd-verify` 的提示、`claude-code-tools.md` 的範例、`claude-code-remote-tools.md` 的 preflight 說明改成和程式一致，`CHANGELOG.md` 加一條；驗證：suite 0 失敗，照提示的指令在全新的設定目錄裝得起來
