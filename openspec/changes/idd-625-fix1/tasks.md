## 1. 性質與測試

- [x] 1.1 requirement「What was asked for and cannot be read counts as open」的三個 Example 寫成 `scripts/tests/evidence/test.sh` 的 H 段；驗證：同一份測試放到修正前的程式上，H 段有 112 項失敗
- [x] 1.2 `scripts/tests/evidence/by_chance.py`：隨機的正文、來源與設定鍵（種子 625），經 `evidence.py` 的入口比對輸出的結構；驗證：修正前以 1 結束，修正後以 0 結束

## 2. 程式

- [x] 2.1 [after: 1.1] `scripts/lib/evidencemode.py`：模式、表格與來源各一種寫法；`evidence.py` 照新的表格加列與結清
- [x] 2.2 [after: 2.1] `scripts/diagnosis-resume.py`：digest 只在要求來源的 issue 略過那張表，並含模式；驗證：`diagnosis-resume` suite 裡 `credible` 的兩個 digest 與 base 算出來的相同
- [x] 2.3 `skills/idd-all/SKILL.md`：沒有旗標時明寫 `none`，範本都帶 `$EVIDENCE_ARG`；驗證：H 段執行 Step 0.7 的區塊，`skill-arg-parsing` suite 執行參數的區塊
- [x] 2.4 `rest-queue.py` 拒絕 rest 形式的 `--evidence`，`issue-last.py` 收下它；驗證：兩支程式的參數表各加幾列
- [x] 2.5 `verify-round.py` 與 `lib/reviewrules.py`：規則寫出是哪幾張 issue、打開的內容是資料、可以打開什麼；驗證：`evidence` suite 的 F 段，六份 prompt 裡只有一份有這份規則

## 3. 文件與規格

- [x] 3.1 [after: 2.1] `references/evidence-modes.md` 與指到它的幾份文件、skill 的文字；驗證：`evidence` suite 執行 reference 裡的區塊，並確認五種寫法只在那裡
- [x] 3.2 [after: 2.5] Example「The order of the steps」與「What the rule tells it」各有一個測試；驗證：`evidence` suite
- [x] 3.3 六個 capability 的 delta；驗證：`spec-change.py links` 的每一個 Example 都找得到測試
