## 1. 模式、來源與表格

- [x] 1.1 四個地方的順序、別的值、標籤、五種來源的寫法、表格的讀寫與結案檢查寫成 `scripts/tests/evidence/test.sh` 的 a 到 e 段；驗證：程式還沒有時 suite 失敗，寫好之後 0 失敗
- [x] 1.2 [after: 1.1] `scripts/lib/evidencemode.py` 與 `scripts/evidence.py`；驗證：同上，另有 `by_chance.py` 以隨機的正文比對表格讀寫
- [x] 1.3 [after: 1.2] `references/evidence-modes.md`，以及 `config-protocol.md`、`idd-config` 的欄位說明；驗證：`evidence` suite 確認五種寫法只在這一份 reference 裡

## 2. 寫的人

- [x] 2.1 [after: 1.3] `idd-issue` Step 2.7 與 `idd-diagnose` Step 2.6；驗證：suite 確認兩個 skill 指到 reference，並執行 reference 裡的指令
- [x] 2.2 [after: 1.2] `diagnosis-resume.py` 的摘要不算這張表；驗證：`diagnosis-resume` suite，沒有表格的正文摘要與以前相同

## 3. 檢查的人

- [x] 3.1 [after: 1.3] `verify-round.py evidence`、`reviewrules.py` 的規則與 `idd-verify` 的接法；驗證：suite 在三個 profile 下執行 `idd-verify` 的步驟，只有 `requirements` 拿到規則，沒有要求來源時一輪的檔案不變
- [x] 3.2 [after: 1.2] `idd-close` Step 1.58；驗證：suite 抽出區塊照原樣執行
- [x] 3.3 [after: 1.2] `close-stage.py` 在合併與 push 之前的檢查；驗證：`close-stage` suite 的 `evidence-*` 情境

## 4. `/idd-all`、文件與 spec

- [x] 4.1 [after: 3.3] `/idd-all` 與 `rest-queue.py` 認得旗標，並傳給每一個 skill；驗證：`rest-queue`、`skill-arg-parsing` 與 `evidence` suite
- [x] 4.2 README、`docs/commands.md`、`usecase-routing.md`、`verify-profiles.md` 與 `CHANGELOG.md`；驗證：`docs-catalog-sync` suite 與內容審閱
