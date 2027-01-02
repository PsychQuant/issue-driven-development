## Context

issue #625 指定了四個地方的順序、五種來源、四個 skill 各做什麼，以及「預設的輸出逐 byte 相同」。沒有指定的是：規則放在哪裡、表格怎麼讀寫、`/idd-all` 先合併才結案時誰來擋、Diagnosis 之後才加的一列算不算改了 issue。

同時有十多個 PR 在改 `idd-all`、`idd-verify` 與 `close-stage.py`，所以那些檔案的改動要少而集中。

## Goals / Non-Goals

**Goals:**

- 選了 `sourced` 的 issue，沒有一句事實陳述會在沒有來源、也沒有被列出來的情況下走到結案
- 沒選的 issue，一個 byte 都不變
- 五種來源與它們的寫法只寫在一個地方

**Non-Goals:**

- 不把嚴格的規則推給沒有選它的 issue
- 不檢查改動本身。issue 帶來的文字若也要有來源，寫成那張 issue 的需求
- 不做引文管理：不抓論文、不產生參考文獻

## Decisions

### 程式只判斷它判斷得了的

`file` 的來源由 git 確認：commit、路徑、行號都在。另外四種只檢查寫法齊不齊，打開來讀是 reviewer 的工作。程式印 `ok`、`broken` 加原因，或 `open it`。`ok` 只代表那幾行存在；那幾行說的是不是那件事，仍由 reviewer 判斷。

### 結案檢查自己讀 issue

`evidence.py gate --repo --issue` 自己向 GitHub 讀 issue，不從 stdin 收正文。從 stdin 收的話，讀不到的 issue 會變成空字串，空字串沒有表格，就通過了。讀不到時以 3 結束，skill 停下。

替代方案：照計畫從 stdin 收正文。否決，原因如上。

### `/idd-all` 在合併前就檢查

結案的檢查在 `/idd-close`，而 `/idd-all` 先合併再呼叫它。只在結案時擋，改動已經進了預設分支。所以 `close-stage.py run` 用同一份判斷（`lib/evidencemode.py`）再做一次：開始時一次，合併或 push 前重讀 issue 再一次，因為中間可能等一小時的 CI。開始時沒有要求來源的 issue 不重讀，所以它的請求數與以前相同。

`init` 只記錄旗標，不記錄算出來的模式：標籤可能在那之後才貼上。

### 驗證的規則是另外一份檔案

`verify-round.py evidence` 在要求來源時寫出 `rules_sources.md` 與 `sources.md`，平常什麼都不寫。這樣 `rules_*.md` 與 `context.md` 在兩種模式下相同，不必證明「多傳一個旗標沒有改到別的」。規則只給 `requirements` 一席：同一個來源開五次只會多花五倍的用量，而且 `prose` 與 `academic` 的四席共用同一份規則檔，寫進那一份就會變成四席都做。

替代方案：在 `rules` 與 `context` 各加一個旗標。否決：既有的兩個指令會多一條路，每一條都要證明預設沒有變。

### 表格只由程式改

列的新增與結清由 `evidence.py rows` 做，它只改表格那幾行，其他行逐 byte 相同。表格放在 `## Current Status` 的 `---` 之上，因為 `/idd-update` 會重寫那一段。讀不懂的表格不改，也不算通過。

放在關好的 code fence 裡的表格是範例，不算。沒有關的 fence 不藏任何一列：GitHub 會把後面整段當成程式碼，若照那樣讀，少打一行 fence 就能讓檢查通過。

### 後來才找到來源的陳述留在表格裡

`sourced` 的列帶著日期與來源留在表格，陳述不搬回正文。正文改了，下一次 `/idd-all #N` 就會重新診斷（capability `idd-pr-hitl-modes`），為了補一個來源而重新診斷不值得。

同一個原因，診斷的摘要不算這張表：`idd-diagnose` 先取摘要才加列，不排除的話，每一次診斷都會讓自己失效。

### 設定檔讀不懂就停

`evidence_mode` 打錯、放錯位置、或寫在舊的 `.md` 設定檔裡，都以 2 結束並說出兩個合法的值。安靜地當成 `credible` 的話，使用者會以為有檢查而其實沒有。這一項只在使用者自己寫了那個欄位時才會發生，所以沒有選的人不受影響。

linked worktree 與 IDD 自己建的 clone 也問主資料夾，任一邊寫 `sourced` 就算：工作副本沒有設定檔時不該變寬鬆。問不出主資料夾在哪裡時不停，當成那裡沒有設定，在 stderr 說一行：較舊的 rest 模式建的 clone 就是這樣，而且多半是沒有選的 issue。選了 `sourced` 的 issue 還有標籤。

## Implementation Contract

**行為**：見 `specs/evidence-modes/spec.md`。結束碼：`evidence.py` 以 0 表示成功，1 表示還有沒結清的列或建不了標籤，2 表示值不合法、來源的寫法不對或用法錯誤，3 表示 GitHub、設定檔或表格讀不到，4 表示沒有那一列。

**驗收**：

- 四個地方、它們的順序與別的值，各有測試
- 結案檢查說出沒結清的那一列；`sourced` 與 `withdrawn` 的列通過
- `credible` 時，`evidence.py` 沒有輸出，`close-stage.py` 照常合併，一輪 verify 的檔案沒有多也沒有變

**範圍外**：改動本身、PR 內文、Closing Summary、副本的上傳。

## Risks / Trade-offs

- [reviewer 沒有真的打開來源] → 規則要它對每一個來源寫下「陳述是什麼、那段文字說什麼」，協調者看得到；程式沒辦法證明它讀過
- [來源只在另一台機器打得開] → 算對不上，並寫出哪裡打得開。會擋住結案，但放行就等於沒有檢查
- [一張 issue 有很多列] → 沒有上限；每一列都要有人結清或撤回，這就是這個模式的用途
- [標籤在 `/idd-all` 合併的那一刻才貼上] → 合併不會停，`/idd-close` 仍會擋

## Migration Plan

沒有設定、標籤與旗標的 repo 不用做任何事。撤回方式是 revert；issue 裡已經寫下的表格只是 Markdown。

## Open Questions

無。診斷列出的三個問題都採用預設的答案，寫在 PR 的〈請特別看〉。
