## 1. 清理

- [x] 1.1 Example「what a reader that breaks lines at U+2028 sees」：`idd-list-groups` 用 Step 3.7 的 block 跑六張 issue（三個字元，各放在 Blocking 與 Complexity）；驗證：改之前失敗，改之後 `splitlines()` 下只有六行第 0 欄的判定
- [x] 1.2 `_idd_scrub` 把三個字元換成 `␤`；驗證：`actionability-gate` 斷言共用位元組的其他字元與中文不變，C 與 UTF-8 locale 結果相同

## 2. 顯示

- [x] 2.1 Example「rows with a raw value」：`idd-list` Step 5 寫明引號規則，範例列照規則寫；驗證：`idd-list-groups` 斷言沒有一列範例的原文不帶引號

## 3. 收尾

- [x] 3.1 [after: 1.2, 2.1] helper 註解、`references/actionability-gate.md` 與 requirement「The blocking signal is read per bullet against a frozen corpus」不再說這三個字元會通過，`CHANGELOG.md` 列出 change；驗證：改到的 suite 0 失敗
