所有測試都寫在 `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`（用 `scripts/lib/assert-helpers.sh`，留言以 `--comments` 檔與 `--me` 餵入，不連 GitHub）。每個 Example 的檢查上方有一行註解 `spec-example: verify-followup-ledger / <Example 標題>`。每個測試 task 都先寫測試、先看到它失敗，再做同一組的實作 task。

## 1. 讀出現行的對照表（`read`）

- [x] 1.1 為 requirement "The current ledger is the newest marked comment by an account with write access" 的 Example "which comment is the current ledger" 寫測試：表中五列各建一個留言檔，斷言 `read` 印出的 `status` 與 `comment_id`，以及第五列的結束碼是 3；驗證：`bash plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh` 在 script 還不存在時這五項都失敗
- [x] 1.2 [after: 1.1] 新增 `scripts/followup-ledger.py` 的 `read`，照設計「現行對照表是有寫入權的帳號貼的最新一則」與「資料放在第一行的 HTML 註解，表格只給人看」：只認第一個非空行帶標記、作者有寫入權的留言，取最新一則，只讀第一行的 JSON，印出 Implementation Contract 規定的一行 JSON（含 `editable` 與 `legacy`）；驗證：1.1 的五項通過，另加一項斷言引數錯誤時結束碼是 64

## 2. 算出新的留言內容（`apply`）

- [x] 2.1 [after: 1.2] 為 requirement "The ledger comment carries its data on the first line" 的兩個 Example（"two rows after the second round"、"a title that would end the comment early"）寫測試：斷言輸出的第一行、第二行、兩列表格、`Filed: #801` 與 `Already tracked: F1 (#778)`，以及含 `-->` 的標題經 `apply` 再 `read` 之後原樣讀回；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.2 [after: 2.1] 為 requirement "Row identifiers are issued once and rows are never removed" 的三個 Example（"three rows survive an empty round"、"identifiers continue after the highest one"、"decisions that are refused"）寫測試：斷言空的一輪之後三列不變且稽核行只有 `(none surfaced)`、新編號接在最大的編號之後、三種被拒的 decisions 都回 `error`、結束碼 3、沒有寫出檔案；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.3 [after: 2.2] 為 requirement "A round is identified by its verify report" 的 Example "the same report applied twice" 寫測試：同一個 `--report-id` 與同一份 decisions 跑兩次，斷言兩次輸出逐位元組相同、`round` 相同；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.4 [after: 2.3] 為 requirement "Issues filed in comments without the marker are imported" 的 Example "an unmarked comment is imported once" 寫測試：斷言第一次的 `imported` 是 `[778, 779, 790]`、`F1` 的標題來自 `--titles`、沒有 issue 999 的列、第二次的 `imported` 是 `[]`；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.5 [after: 2.4] 為 requirement "Only a ledger posted by the session account is rewritten in place" 的 Example "which action apply reports" 寫測試：表中三列各斷言 `action` 與 `comment_id`，第三列另斷言輸出含那兩列；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.6 [after: 2.5] 為 requirement "A ledger that cannot be read does not block the verify round" 的 Example "a ledger past the size limit" 寫測試：以 300 列、標題各 120 字元的對照表跑 `apply`，斷言 `status` 是 `error`、理由提到 60000、結束碼 3、沒有寫出檔案；驗證：測試在 `apply` 還不存在時失敗
- [x] 2.7 [after: 2.6] 在 `scripts/followup-ledger.py` 實作 `apply`，照設計「輪次綁 verify 報告的留言 id」「沒有標記的舊留言每一輪都匯入」「只就地改寫自己帳號貼的對照表」：發編號、更新對到的列、以 issue 號碼與同輪標題去重、匯入舊留言、決定 `create` 或 `edit`、超過 60000 字元時回 `error`、把留言全文寫進 `--out`，而且不執行任何寫入 GitHub 的指令；驗證：2.1 到 2.6 的測試全部通過，另加一項斷言 script 原始碼裡沒有 `gh issue comment`、`gh api -X`、`gh api --method` 這三種寫入呼叫
- [x] 2.8 [after: 2.7] 為 Example "a finding that matches an imported issue" 與 "a title that looks like a mention" 寫測試，並修好後者：標題含 `@State` 時 JSON 寫 `\u0040`、表格寫全形 `＠`；驗證：`apply` 的輸出經真正的 `gh-egress.sh` 與假的 `gh` 走完 `comment` 與 `edit-comment` 兩種呼叫，結束碼都是 0

## 3. 就地改寫與合併閘門

- [x] 3.1 [after: 2.7] 為 requirement "Only a ledger posted by the session account is rewritten in place" 的 Example "a rewritten ledger does not stop the close stage" 寫測試：以 `python3` 匯入 `scripts/lib/intent.py`，用 Example 的時間與帳號呼叫 `check_others`，斷言 `alice` 的留言不會丟出例外、同一則留言換成 `bob` 會丟出；驗證：測試通過，而且把留言的 login 改成 `bob` 的那一半確實丟出例外（證明這項測試讀得到修改時間）

## 4. `idd-verify` Step 5b 與 IC_R011 的字串

- [x] 4.1 [after: 2.7] 為 requirement "idd-verify consults the ledgers before it files a follow-up issue" 的兩個 Example（"Step 5b names the ledger steps in order"、"the lowest-numbered issue takes a finding that belongs to no section"）與 requirement "A ledger that cannot be read does not block the verify round" 的 Example "Step 5b states the fallback" 寫測試：從 `skills/idd-verify/SKILL.md` 取出 Step 5b 的段落，斷言四個字串都在、`read` 在 IC_R011 的引用之前、`apply` 在之後、有號碼最小的 issue 那條規則、有退回做法的說明，以及 `references/ic-r011-checkpoint.md` 4.2 列出 `Already tracked: F<n> (#<issue>)`；驗證：測試在 SKILL.md 與 reference 還沒改時失敗
- [x] 4.2 [after: 4.1] 改寫 `skills/idd-verify/SKILL.md` 的 Step 5b，使它依序做：對每一張被驗證的 issue 跑 `read`、協調者對應（拿不準就當成新的、對到的不再開 issue、不在 follow-up issue 上留言）、新的發現照 IC_R011 開 issue、對有變動的 issue 跑 `apply`、依 `action` 用 `gh-egress.sh comment` 或 `gh-egress.sh edit-comment` 貼出；寫明設計「cluster 的共通發現收進號碼最小的那張 issue」與「對照表讀不到時退回原本的做法」兩條規則，並保留 `**Audit trail target**` 那一行對 `### Follow-up Findings Filed` 的宣告；驗證：4.1 的 SKILL.md 檢查通過，`bash plugins/issue-driven-dev/scripts/tests/verify-external-writes/test.sh` 維持通過
- [x] 4.3 [after: 4.2] 在 `skills/idd-verify/SKILL.md` Step 0 的 TaskCreate 清單加上對照表的步驟（讀對照表、對應、重寫），使清單與 Step 5b 實際的步驟一致；驗證：內容檢查，清單裡有一項的說明同時提到 `followup-ledger.py` 的 `read` 與 `apply`
- [x] 4.4 [after: 4.1] 更新 `references/ic-r011-checkpoint.md`：4.1 的 `/idd-verify` 那一列寫明落點是被驗證的 issue 上帶標記的對照表留言（每輪重寫），4.2 新增一列 `Already tracked: F<n> (#<issue>)`，並說明它只出現在 `idd-verify` 的對照表；驗證：4.1 的 reference 檢查通過
- [x] 4.5 [after: 4.2] 在 Step 5b 寫明對到 `legacy` 列出的 issue 時怎麼記，以及 `gh-egress.sh` 拒絕對照表時怎麼做；驗證：Example "Step 5b says how to record a match with an issue in legacy" 與 "Step 5b states the fallback" 的檢查通過

## 5. 收尾

- [x] 5.1 [after: 4.4] 在 `plugins/issue-driven-dev/CHANGELOG.md` 的 `## [Unreleased]` 底下寫一段，說明 `idd-verify` 現在會在被驗證的 issue 上維護 follow-up 對照表、第二輪起不再為已開過 issue 的發現重複開、換帳號時會另貼一則，以及舊留言的匯入方式；驗證：內容檢查，該段提到 #753 且沒有承諾規格以外的行為
- [x] 5.2 [after: 5.1] 跑完整測試確認沒有其他 suite 因為新增的 script 與測試目錄而失敗；驗證（2026-12-16 經維護者同意改寫，原條件是 `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 結束碼 0）：全套 81 組中 80 組通過，摘要表裡 `followup-ledger` 一列為通過；未通過的只有 `close-stage`，失敗的都是 `rest-*` 的鎖時序檢查，各次執行失敗的場景不固定，記錄在 #757
  - 實測：全套在合併 `origin/main` 之後的 HEAD 跑一次（`IDD_SUITE_TIMEOUT=7200`），結束碼 1，`suites: 81, failed: 1`，`followup-ledger` 通過；合併前的 HEAD 同樣是 80 組通過。`close-stage` 單獨以 `IDD_TEST_JOBS=2` 再跑一次，2,203 項裡 2,202 項通過，失敗的是 `rest-lock-takeover`
  - 各次執行失敗過的場景：`rest-lock-at-recheck`、`rest-taken-meanwhile`、`rest-lock-takeover`，以及「等 CI 時被停下」的 reason 檢查。這次改動沒有碰 `close-stage.py`、`rest-queue.py` 或它們的測試
  - 沒有量到的：每次執行時機器的負載都在 110 以上（18 核），沒有在一般負載下跑過，所以「負載正常時全套結束碼 0」沒有實測
