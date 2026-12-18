測試在 `plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 的 K 段，檢查上方有 `spec-example: in-place-correction / verbatim labels`。先寫測試、看到失敗，再改。

## 1. 測試

- [x] 1.1 凍結語料：讀本 repo 的 issue 正文與 comment，每個引用區塊只留標籤形狀，逐類標註 `quote`／`other`，確認檔案不含引文與本機路徑；驗證：內容檢查
- [x] 1.2 K 段：Example 表每一列三種替換的結束碼、語料的覆蓋數與誤收數、每個重述清單的檔案列出七個標籤、Provenance 模板的標籤在區塊裡；驗證：改 helper 前 39 項失敗

## 2. 實作

- [x] 2.1 [after: 1.2] `_VERBATIM_LABELS` 改為七個；驗證：K 段的標籤與語料檢查通過
- [x] 2.2 [after: 2.1] `rules/append-vs-modify.md` 與四個 SKILL.md 的重述、`references/discussions-intake.md` 的模板、`skills/idd-issue/SKILL.md` 組 body 的區塊；驗證：`bash plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh` 全過

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條；驗證：內容檢查
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 in-place-correction、discussions-intake、discussion-seed-quote、issue-write-back、docs-catalog-sync、spec-path-refs；驗證：0 失敗
