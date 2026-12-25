## 1. idd-diagnose

- [x] 1.1 Example「what a failed author lookup does」：採信區塊失敗時再查一次，兩次都查不到而本文宣告 meeting 時以 1 結束；驗證：`actionability-gate` 切出區塊執行，九種情況的結束碼、查詢次數與最後一行都對
- [x] 1.2 [after: 1.1] skill 寫明停下時不貼 Diagnosis、不跑後面的步驟，以及區塊讀不到 issue 時由誰判斷；驗證：同一個 suite 的斷言

## 2. idd-all

- [x] 2.1 Phase 2 在 gate 之前處理 `Diagnose stopped:`，〈Failure Modes〉加一列；驗證：同一個 suite 斷言它在 gate 區塊之前

## 3. 收尾

- [x] 3.1 [after: 1.2, 2.1] `references/actionability-gate.md` 與 requirement「Diagnose records meeting only from a trusted source」照新行為寫，`CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
