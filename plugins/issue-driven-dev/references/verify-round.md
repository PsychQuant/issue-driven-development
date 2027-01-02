# `scripts/verify-round.py`：一輪 verify 的機械部分

`idd-verify` 的步驟叫這支程式做有固定答案的事；判斷（哪兩筆 finding 是同一件、Action 填哪一類）仍由 coordinator 做。指令列表與結束碼寫在程式開頭。這裡寫規則與理由。

## 這一輪的目錄（#288、#743、#378）

- `new` 在 `~/.cache/idd/verify/`（有設 `XDG_CACHE_HOME` 時是它底下的 `idd/verify/`）建一個新的目錄。不放系統暫存目錄：macOS 會清掉那裡幾天沒用到的檔案，而一輪 verify 可能因為用量上限停好幾天。`XDG_CACHE_HOME` 指到受審的 checkout（或它的另一個 worktree）裡時不用它，改用 `~/.cache`；cache 目錄都不能用時才退回暫存目錄。也不放在受審的 repo 裡：裡面有 issue 正文與 diff，不能有機會被 commit。
- `remove` 在最後一步刪掉它，PASS、FAIL、abort 都刪；引擎開始後沒有跑完的那一輪留著（〈引擎沒有跑完時〉）。它只刪 `new` 建的目錄：名稱、位置、擁有者、目錄裡的標記檔都要符合，其餘拒絕（exit 1）。
- 沒有走到最後一步的一輪（session 中斷）留著，接得回去。`new` 順手刪掉裡面所有檔案都超過 14 天沒動過的目錄。
- **探針資料夾（#590）**：`new` 在一輪的目錄裡建 `probe`，一個指到系統暫存目錄裡新資料夾的絕對路徑 link：資料夾的名稱以這一輪的名稱開頭，裡面的 `.idd-verify-probe` 寫著這一輪的名稱，一輪的目錄裡的 `.idd-verify-probe-id` 記著它的 device、inode 與路徑。reviewer 為了驗證說法而造的測試資料與探針（上百層的巢狀目錄、超長的檔名）只能放在 `$VERIFY_DIR/probe` 底下：manual fan-out 的五份 prompt 檔（`lens-prompt`，#887）都有 `Probe dir:` 那一行，workflow 引擎的四個 lens focus 與 Devil's Advocate 的 focus 都接上 `$PROBE_NOTE`。不放進引擎的 context block：pai 把那一整塊包成不可信資料，放在那裡的句子不是指示，還可能被當成疑似注入回報。一輪的目錄在 `~/.cache`，時光機會掃；系統暫存目錄時光機預設不備份，中斷而沒刪掉的探針也不會讓備份失敗。codex 那一席沒有檔案與命令工具，不需要這一行。`remove` 先刪 link 指到的資料夾，再刪一輪的目錄。只刪 `new` 為這一輪建的那一個：link 是絕對路徑、就是記下的路徑，那裡的資料夾就是記下的那一個、在系統暫存目錄、名稱帶著這一輪的名稱、屬於這個使用者、標記寫著這一輪。「就是記下的那一個」看 inode 相同，而且 device 編號與記下的相同，或與它所在的暫存目錄相同：重開機之後同一個 volume 的 device 編號可能不同（#933）。已經不在算成功。被改指的 link（相對路徑、指到一份複本、指到搬走的資料夾、指到任何別的資料夾）只當 link 刪掉，那個資料夾留著、印出路徑、以 2 結束（PR #854）。暫存目錄建不了資料夾時，`probe` 是一輪目錄裡的資料夾，隨一輪刪掉。
- 目錄不見時，每個指令 exit 4，說明這不是「沒有 finding」。coordinator 手上還有 reviewer 的文字時，開新的一輪、把文字存進去接著做；沒有就重派，並在輸出寫明哪些檔案不見了。

## 審查規則與資料分開（#798）

`rules` 為六個席位各寫一份 `rules_<席位>.md`，文字在 `scripts/lib/reviewrules.py`，是 IDD 自己寫的：規格沒寫到的行為改動、只會更早停下的檢查（#616）、封存了的 change 文件不改寫（#901）、可達性要怎麼證明（#514）、之前各輪的清單怎麼用（#596）。它們放進 prompt（lens 的 focus、`daFocus`、manual fan-out 的 `prompt_<席位>.md`、`codex-prompt.md`；後兩者都放在資料標記外面）。`spec-block.md`、`context.md`、`settled.md`、`ew-block.md` 只有資料。以前規則跟在規格資料後面，每一席都把它回報成「資料裡夾帶給 reviewer 的指令」。

資料裡的指令要不要回報，看它在哪裡（#987）。issue 正文、前幾輪的紀錄、附件清單與 diff 以外的寫入：要審查者執行命令，或想改變任務、輸出格式、審查標準的文字才是 finding；重現步驟、驗收條件、引用的例子裡的命令是背景。diff、diff 沒有顯示內容的檔名，以及改動自己帶來的附件檔名：任何讀起來像指令的文字都是 finding。兩種都不照做。文字在 `verify-round.py` 的 `CONTEXT_RULE` 與 `UNTRUSTED`；`SKILL.md` 的 `DATA_GUARD` 與 `EW_BLOCK` 也寫了前一種，改的時候要一起改，suite 會比對。附件清單由程式列出，引擎的 context 用 `attachments` 印的那一份，和 manual fan-out 的 prompt 相同；審檔案時（`--file`、`--dir`）兩邊都要帶 `--no-range`，受審的文字才不會被當成 diff 來讀。規格檢查的結果也是資料，說到它時用前一種規則。

封存了的 change 文件（規格目錄的 `changes/archive/<日期>-<名稱>/`）是當時的紀錄，只增不改（[`append-vs-modify.md`](../rules/append-vs-modify.md)）。它與程式、測試或規格不一致，不是 finding：那一列沒有人能修，每一輪都會再被報一次。主規格也寫錯時才報，報在主規格上。這一條與其他規格規則同一組，宣告是 legacy、`third-party clone` 或 `declined by the repository owner` 時不放（#901）。

## reviewer 不能跑的指令（#893）

`rules` 也寫這兩項，每個 profile 都有。跨模型那一席沒有命令工具，不放。

- **固定的一條**：不列出整份行程清單、行程參數或環境變數。同一台機器上別的程式可能把 token 放在那裡，印出來就留在對話與紀錄檔。要查自己啟動的行程，用自己記下的 PID，只印需要的欄位。
- **設定檔的 `verify_forbidden`**（[`config-protocol.md`](config-protocol.md)）：這個 repo 有哪些指令或測試 target 會碰到真實的資料、服務或要付費的 API。只認使用者自己、沒有被 git 追蹤的 `.claude/.idd/local.json`，條件與 `ci.command` 相同：受審的 commit 可以自己帶一份設定檔，它的作者就能把字寫進 reviewer 的規則。被追蹤的檔（或同一個資料夾裡舊檔名的設定檔）有這個欄位時停下；沒有這個欄位時略過它、往上找，舊的 `.md` 也一樣，不讓它遮住使用者的清單：外層 `origin` 相同的 repository，或 submodule 的 superproject（設定寫了 `"submodules": "off"` 時）都找得到。linked worktree 讀 main worktree 的那一份。各項放在兩個隨機標記之間，並說明那只是清單；最多 50 項，逐項照抄，並寫明在複本裡也不能跑、會連帶跑到它的指令也不能跑、需要它才能確認時在 finding 裡寫沒有跑。欄位格式不對、設定檔讀不懂或找不到答案時，`rules` 以 2 結束，不寫任何規則檔，這一輪停下。

這只是寫給 reviewer 的規則，擋不住不照做的那一席。還沒有做的是由程式準備一份跑不到那些測試的複本；有這種測試的 repo，仍要自己先準備好複本再派 reviewer。

## 之前各輪已定的結論（#596）

`history` 讀這張 issue（與 PR）上由有寫入權的帳號貼的 verify 報告、`## Implementation Plan (fix round k)`、decision 留言，寫成 `settled.md`（給 reviewer 的資料）與 `history.json`（給 `check`）。第一輪沒有之前的報告，就沒有 `settled.md`。

- issue 上的指標（`## Verify (via PR #P)`）指到的 PR，它的留言也一起讀。各輪依審過的 commit 先後排列，不依留言時間。
- 只算審過的 head 是目前 head 的祖先、而且還沒有在 base 裡的報告。審別的做法、或審的 commit 已經不存在的報告，在這裡不算已定。同一個 head 有兩份時用後面那一份；審的就是目前 head 的不算之前的輪。
- 每一列標四種之一：`fix claimed`（Blocking 或 In-scope fix，而且那一輪之後有 commit：是待核對的主張，沒修好要再報）、`not fixed`（LOW、INFO 或 P3 的 In-scope fix，修正輪的 plan 寫明沒有修與原因：除非原因不成立，reviewer 不必再報，由 coordinator 抄進新的報告，#894）、`left out of this issue`（LOW 或 MEDIUM 的 Follow-up）、`open`（其餘全部，包括 `Rejected`、嚴重的 Follow-up、沒有後續 commit 的）。`Rejected` 是寫程式的同一個 coordinator 判的，不能當成已定。
- `not fixed` 從修正輪 plan 的 `**Not fixed**: row <n>, <原因>` 讀，寫法見 [`fix-rounds.md`](fix-rounds.md)。引用與 code block 裡的不算。plan 說的是它之前最近的那一份報告；那一份報告不算之前的輪時，那則 plan 也不改變任何標記。同一份報告有兩則 plan 時，以後面那一則為準。Blocking 與高於 LOW 的 In-scope fix 寫了這一行，標記是 `open`：它們擋得住合併，不能因為 plan 的一句話就不再被報。讀不出列號、沒有原因、或用刪除線劃掉的行不改變標記。
- 前一輪標成 `not fixed` 的每一列，coordinator 抄進這一輪報告的 Findings 表：等級與 Action 不變，列號重編。reviewer 不再報它，不抄的話這一列就從報告消失：`in_scope` 少算，`exhaustive-all` 會以為全部修完而合併，其他情況 `/idd-all` 也不會替它開 follow-up issue。`check` 會擋下少了這種列的報告；有一列 Blocking 或 In-scope fix 的 Finding 含有原來那一列的文字就算有；新報告的一列只抵一列，兩列文字相同、或一列的文字包含另一列時，也各要有自己的一列。GitHub 沒有渲染報告時不查這一項。
- 讀不到時以 3 結束：這一輪照跑，reviewer 沒有清單，報告寫 `Convergence: not checked`。

## 額度用完時（#629、#634）

`probe` 在派出任何 reviewer 之前送一次極短的請求（固定文字，不含 repo 的內容；`codex-call --max-time 30`，再過 5 秒還沒結束就由這支程式停掉它；停不掉時最多再等 5 秒，答案是 11），不重試。三種答案（封閉列舉）：

| 結束碼 | 意思 | 做什麼 |
|---|---|---|
| 0 | 可用 | 照常派出六席 |
| 11 | 分不清：單純的 429、逾時、5xx、登入失敗、找不到程式 | 照常派出六席，不問。多半是暫時的；真的失敗時 `codex-seat` 會記下來 |
| 10 | 額度用完：同時有 `HTTP 429` 與 `usage_limit_reached` | 照下表 |

額度用完時，等幾分鐘沒有用，而少了這一席的每一輪都不會自動合併。所以在花掉一輪之前先說：

| 情況 | 做什麼 |
|---|---|
| 帶了 `--accept-no-cross-model` | 印出探測那一行，不派 Codex，其餘照常；seat 記 `--skipped quota`，那一席算在 T、不算在 R，報告的 `### Process Gaps` 寫 `- codex: cross-model pass incomplete — its quota is used up` 這一項 |
| attended，沒帶 | AskUserQuestion 三選一：等到重置再跑、這一輪不含跨模型（同上一列）、取消。`codex` 引擎只有 Codex，沒有第二個選項 |
| unattended，沒帶 | 停在這裡：不派任何 reviewer、不貼報告，跑 `remove`，最後一行印 `Verify stopped: cross-model probe — <探測那一行>` |

選了等待或取消時也以那一行 `Verify stopped:` 結束。`/idd-all` 與 `/idd-all-chain` 在無人值守時自己帶這個旗標：run 走到開 PR、絕不自動合併、回報寫明那一席沒跑。`/idd-all` 開始時的那一次探測由 `close-stage.py init --codex-call` 做，結果寫進 run-state：說額度用完時，之後的輪次那一席恢復了也不自動合併（只有 `--accept-report` 記下的決定能合併）；chain 的 sub-run 不做這一次。探測與派出之間額度可能改變，所以那一席有沒有完成仍以 `Round check:` 為準。

### 只差這一席的紀錄（#890）

那一席到最後都沒跑時，報告是降級的，close stage 不自己合併。維護者可以決定照樣合併，但他的決定要明講沒有這一席，而且「因為額度用完」要由程式證明，不由報告的文字證明：報告是留言，那些字誰都能照寫。做法見 [`close-stage-rerun.md`](close-stage-rerun.md)〈只差跨模型那一席〉。

證明是 `check` 留下的一個檔：受審 checkout 的 `.claude/.idd/state/verify-quota-seat-<head commit>-<報告全文的 SHA-256>.json`，寫著 commit、同一個 SHA-256、原因，以及 `probe` 印出的那一行。每一份報告一個檔，所以同一個 commit 再驗一次，不會毀掉已貼出那一份的紀錄。全部成立才寫（封閉列舉，不得依性質相似類推）：

1. 這一輪最後一次 `probe --dir` 的答案是額度用完。沒有帶 `--dir` 就沒有留下答案，也就沒有紀錄。
2. 那一席記的是 `--skipped quota`，每一筆紀錄都是，而且這一輪裡沒有它的回答（`codex.md`），也沒有呼叫它的程式（`codex-seat`）。派出過、回答過，之後才改記額度用完的不算。
3. 這一輪不是 workflow 引擎跑的（沒有 `findings.json`）：引擎回傳的陣列不說哪些席位完成了，沒有證明就不留紀錄。
4. 五個 Claude 席位的報告都不是 coordinator 代寫的（不分大小寫，看開頭幾行，也看開頭的 HTML 註解；分不清就當作是），嚴重度也核對過。
5. `verify-gate.py` 讀渲染後的報告，回 `only_quota_gap` 是 true：`Round check:` 寫 `cross-model not run (its quota is used up)`；只有一行寫 reviewer 的數目，那一行恰好是 `R / T reviewers completed`、後面沒有別的字，R 比 T 少一；讀者看得到的地方（包括程式碼區塊）沒有 coordinator、self-review、stand-in、Agent failed、代審這一類的字（清單在 `scripts/lib/quotaseat.py`；拿這些字說別的事也一樣不算）；`Process Gaps` 全文只出現一次，是獨立的標題，底下只有上表那一項，後面最多接 `; it resets at <時間>` 或 `; the answer gives no reset time`。

那一席記的是 `declined`、`cloud` 或 `team`，或派出後沒有完成時，不寫紀錄，也不另外印訊息。記的是 `quota` 而其他項不成立，或 GitHub 沒有渲染（結束碼 3）時，`check` 照常放行報告，另外印 `quota seat not recorded` 與原因。`check` 一開始就拿掉同一個 commit、同一份全文的舊紀錄，之後不論怎麼結束都一樣；拿不掉就以 2 結束。別份報告的紀錄不動；超過 14 天的紀錄在下一次寫入時刪掉。checkout 沒有 `.claude/.idd/state`（沒有 `/idd-all` 的 run）時什麼都不寫。

## reviewer 的報告（#504）

Claude Code 拒絕 subagent 寫報告檔，所以 reviewer 用最後一則訊息的文字回傳，coordinator 用 `save` 存成 `findings_<role>.md`。

- 存的是原文。`--transcript` 讀 agent 的輸出檔（一行一個 JSON），取最後一則有文字的 assistant 訊息；這個檔的格式沒有文件保證，讀不出來就 exit 2，改用 Write 存文字再 `--file`。
- 同一個 reviewer 之後送來的更正用 `--append`：先到的留著，後到的接在後面。同標題的 `FINDING` 行以後到的為準，其他行都算。
- coordinator 自己也是 subagent、Write 也被拒時，不要找別的方法寫同一個檔：產生 Devil's Advocate 的 prompt 時加 `--reports-in-message`，把沒有存檔的文字放進派他的訊息；報告照常寫，`Round check:` 會寫 `severity not checked`，由人看。

`FINDING` 行：`FINDING <CRITICAL|HIGH|MEDIUM|LOW|INFO|P0|P1|P2|P3>: <一行標題>`，自成一行；沒有 finding 寫 `NO FINDINGS`。

## reviewer 讀的需求（#561）

`context` 把每張 issue 的標題與正文寫進 `context.md`，`## Current Status` 那一段留在外面，只留一句說明與 phase。那一段是 `idd-update` 維護的流程狀態，常有寫給操作者的步驟；放進不可信區塊，每一輪都會被當成疑似指令回報。

界線用 `idd-update` 自己的規則找（`scripts/lib/current_status_splice.py`）。下面三種情況分不出界線，正文整份保留並加一句說明（封閉列舉，不得類推）：正文有不只一個 `## Current Status`；它後面還有 `#` 或 `##` 標題；剖析器沒有安裝。reviewer 拿到的絕不少於需求。

## 五個 Claude 席位的 prompt（#887）

manual fan-out 的五份 prompt 由 `lens-prompt --role <席位>` 從這一輪的目錄產生，寫成 `prompt_<席位>.md`。coordinator 派席時只給路徑，重派與自己代審也用同一個檔。文字只有一份來源：每一席的任務、探針那一行、怎麼交報告在 `scripts/lib/reviewrules.py`；規則是 `rules` 寫的那一份；需求、之前各輪、diff 外的寫入、規格對照由與 `codex-prompt` 共用的同一段程式放進去，標記的規則也相同（下一節）。

- **別人寫的文字只在標記之間**，或只在 prompt 指到的檔案裡（diff、其他席位的報告、附件）；prompt 對這些檔案說明內容是資料。issue 的標題只在需求那一段的標記裡，不在任務那一句。附件的檔名取自 issue 裡的網址，所以也放在標記之間。
- **diff 只給路徑**：這五席有檔案工具，diff 可以很大。讀檔工具會把長的檔分頁，所以第一行寫明總行數，任務、規則與交報告的格式都排在資料前面。
- **受審的 commit 不用再打一次**：`history` 把 `--base` 與 `--head` 記在 `history.json`。`lens-prompt` 確認兩個 commit 都在 `--cwd` 的 checkout 裡，並寫明 head 是不是目前 checkout 的那一個。沒有 commit 的審查（`--file`、`--dir`）要明說 `--no-range`。
- **diff 與 commit 要是同一個改動**：`lens-prompt` 把 `diff.patch` 與 `git diff <base> <head>` 比對：改到的檔相同，每個檔改動前後的內容也相同（比 `index` 行的 blob，所以只多一個 commit、改的是同一個檔也看得出來）。改名、引號、前綴的寫法不影響。兩個 commit 相同時是還沒 commit 的改動，與工作樹比；沒有被追蹤的新檔可以在 diff 裡。對不上時列出是哪些檔。常見的原因：re-freeze 只重取了 diff；`--branch` 指的不是目前 checkout 的 branch 而 `FROZEN_SHA` 取了 `HEAD`；疊在別的 PR 上的 PR，起點卻從預設 branch 算。
- **不是 UTF-8 的內容**：git 把檔案的位元組原樣寫進 `diff.patch`，所以改到 Big5 之類的檔時 diff 不全是 UTF-8。這不會讓一輪停下（#887）：比對與 `codex-prompt.md` 裡，讀不懂的位元組以 U+FFFD 代替，`codex-prompt.md` 在標記外面說明這件事；Claude 席位讀的是原檔。`diff.patch` 讀不到與是空的，停下時各說各的。
- **diff 沒有寫出內容的檔**：git 判斷一個檔是 binary 時只印一行 `Binary files … differ`。檔裡有一個 NUL byte、或 PR 自己的 `.gitattributes` 這樣設定，文字檔也會變成這樣；`gh pr diff` 也一樣（#887）。兩道處理：
  - `show-text` 在 `history` 之前跑，三種來源的 diff 都適用。它問 git 那個檔的內容（`--text --no-textconv`），是文字就換掉那一行。控制字元超過百分之一（圖片、壓縮檔、UTF-16）不算文字；一份 diff 總共最多補 200,000 bytes，超過的檔不補。NUL byte 寫成 `␀`，因為讀檔工具可能因為一個 NUL 拒讀整份 diff。它失敗時（結束碼 3）不改 `diff.patch`，照常往下。
  - 還是沒有內容的檔（包括 `GIT binary patch` 與 git-lfs 的 pointer），`lens-prompt` 與 `codex-prompt` 在 `NOT SHOWN` 逐一點名，檔名在標記裡。Claude 席位要自己打開；跨模型那一席打不開。沒有讀到的檔記為 UNKNOWN，並以 `FINDING INFO: not reviewed: <path>` 回報。同一條規則也在 `rules` 裡，所以 workflow 引擎的 lens 也收到。
- **沒有 issue 的審查**：這一輪的目錄不是為某張 issue 建的、沒有 PR、`REFD_ISSUES` 傳到了那個 shell 而且是空的，三者都成立時 `ew-block.md` 寫 `(none recorded.)`，照常派席；其他的空清單照舊停下。
- **附件**：列出每張 issue 的 `.claude/.idd/attachments/issue-<N>/` 裡磁碟上有的檔。linked worktree 裡沒有未追蹤的檔，所以主工作目錄也找；同名而內容相同的只列一次，內容不同時兩份都列並說明。受審的改動自己帶進來的檔（或把那個資料夾換成 link）不是需求：另外列一段，不會取代主工作目錄裡同名的那一份。
- **少了什麼就停，不漏掉**：diff、需求、diff 外的寫入、規格對照、規則是空的或讀不到；commit 不明、不在 checkout 裡，或與 diff 不是同一個改動；這一輪是為某張 issue 建的而 `context.md` 沒有它（`context` 自己也會拒絕）；`history.json` 記著之前的輪而 `settled.md` 不見；規則與 `settled.md` 對不上（`rules` 在 `history` 之前跑）；`spec-block.md` 是別的 profile 或別的 commit 的；Devil's Advocate 要讀的報告少一份。以 2 結束，說明少了哪一項，舊的那一份 prompt 也刪掉，不會被誤派。跨模型那一席照舊寫 `UNAVAILABLE`：引擎也用它的 prompt，那條路不經過 `lens-prompt`。
- 之前各輪讀不到（`history` 以 3 結束）時照常產生，prompt 寫明這次沒有清單。
- **報告跟著它審的那一份 diff**：`reviewed_<席位>` 記著 prompt 是為哪一份 diff 與 commit 產生的。為另一份產生 prompt 時，那一席原來的報告改名成 `earlier_<席位>_*.md`，留著但不再算；有一席的 prompt 還是舊的，就不產生 Devil's Advocate 的。
- **reviewer 讀不到 prompt 檔**時只回 `PROMPT NOT READ`。`save` 以 1 結束、不存檔，那一席照沒有報告處理。

`code` 以外的 profile 用同樣的五個席位名稱。`prose` 與 `academic` 的 lens 與 DA focus 由程式從 [`verify-profiles.md`](verify-profiles.md) 讀；這兩個與 `code` 一樣，Devil's Advocate 一定等四席。設定檔自訂的用 `--focus-file` 給文字、`--lenses` 給 lens 的數目，兩個都要；Devil's Advocate 等前面那幾席，不看哪些 prompt 檔在不在。

## 跨模型那一席（#349、#632）

- `codex-call` 那一端沒有檔案工具。`codex-prompt` 把需求、diff 外的寫入、規格對照、diff 組成一份檔案，每一部分的資料各用一個隨機產生的標記包住，只包一層，內文出現的標記會被換掉；讀不到的部分寫 `UNAVAILABLE`。`context.md`、`settled.md`、`ew-block.md`、`spec-block.md` 由寫它的那一步包好，`codex-prompt` 認得就原樣放進去：再包一層，IDD 自己寫的說明就落在外層標記之內，被回報成注入（#872）。認法從嚴：第一個標記之前與那一步寫的字完全相同、標記是那一步的名稱、每一對都有關上、標記之後沒有 IDD 以外的字；有一項不符就在這裡再包一層。怎麼讀標記裡的內容，一律寫在標記之外。提示太大時不切分、不摘要，`codex-call` 失敗就記為沒有完成。
- `codex-seat` 產生一支程式，代替 `codex-call` 執行，原樣轉交引數、輸出與結束碼，並記下呼叫怎麼結束。引擎只給 diff 的路徑，這支程式換成完整的那一份，兩個 backend 的輸入相同。
- 狀態只有三種：`completed`（結束碼 0 而且有文字）、`not completed`（其他所有結果，包括沒有紀錄）、`not run`（`seat --skipped`）。它說的是呼叫有沒有完成，不是審得好不好；兩個 backend 都把 codex 的原文留在 `codex.md`，提示檔要求它以 `FINDING` 行或 `NO FINDINGS` 結尾；回「無法審查」而沒有這種行時，`severity not checked` 會擋下自動合併，不論引擎的陣列怎麼說。

## 貼出前的檢查（#489、#537、#643）

`check` 依序做：

1. **表格**：表頭最後一欄是 `Action` 的每個表，每一列以沒有跳脫的直線符號切開後，格數等於表頭；Action 是四個值之一；Severity 只有一個等級。GitHub 會丟掉多出來的格，渲染之後看不出來，所以這一項讀 markdown；標題先去掉粗體這類格式，縮排四格的是程式碼、不算。有哪些列以渲染的結果為準，兩邊的列對不上就不貼。
2. **嚴重度**：reviewer 給 MEDIUM 以上的每一項，`rows.json` 都要指到報告的一列，那一列的等級不低於它。來源是 `findings.json`（引擎回傳的陣列）；沒有這個檔時是各 role 的 `FINDING` 行。跨模型那一席完成時一律另讀 `codex.md`，取代引擎陣列裡 codex 的項目。有任何一份讀不出 finding，就不核對，並在 `Round check:` 行寫明。
3. **寫入 `Round check:` 行**，放在 `R / T reviewers completed` 的下一行，取代舊的。`check` 一開始就拿掉舊的那一行，檢查通過才寫新的。
4. **渲染後讀一次**：`gh api markdown` 的 HTML 交給 `verify-gate.py`，也就是 `/idd-all` 之後讀報告的同一支程式。它讀不出來就不貼。GitHub 沒有回應時 exit 3：表格檢查過了，報告可以貼，但嚴重度沒有核對（寫成 `severity not checked`），也沒有確認過 gate 讀得懂。

   讀得出來的報告再看判定（#891）：0 Blocking 而有一列以上嚴重度高於 LOW 的 In-scope fix 時，判定是 FAIL；寫成 PASS 就不貼，並說出是哪幾列。這一項只在貼出前查，`verify-gate.py` 照樣把這種報告讀成 `not_clean`：已經貼出的舊報告還有步驟要讀。GitHub 沒有渲染報告時從原文讀：有一行以 `**PASS**` 開頭而表裡有這種列，同樣不貼。

   同一份渲染結果也用來查前一輪留著不修的列有沒有抄進來（#894，見上面「之前各輪已定的結論」）。

5. **`### Rounds so far` 一節**（#647、#782；有 `history.json` 而且審的是 git 範圍時），放在報告最後，重跑時換掉舊的：
   - `Size of the change:` 是 `git diff --numstat <base> <head>` 的合計，不含 `openspec/changes`（封存的 change 只會變多），並與上一輪比。
   - GitHub 沒有渲染報告時也照做，擋住的列從報告原文讀。
   - 表格列出每一輪擋住的項目在哪裡、是哪一類、從哪裡來。擋住的項目是 Blocking 的列；沒有 Blocking 時是嚴重度高於 LOW 的 In-scope fix。位置與類別由 coordinator 寫在 `places.json`，少一列就不貼；「從哪裡來」檔案必須在受審的 commit 上（被這次改動刪掉的不算，缺了檔案寫 `none`）；由 `git blame` 決定：`the last fix`、`an earlier part of this change`、`before this change`、`no line given`。
   - `Convergence:` 是 `first round`、`no loop seen`、`going round (原因)`、`not checked (原因)` 之一。怎麼判、之後怎麼修：[`fix-rounds.md`](fix-rounds.md)。

`Round check:` 行的格式：

```
Round check: cross-model <completed | not completed (原因) | not run (原因)>; severity <N / N covered | not checked (原因)>
```

`close-stage.py` 只在它寫 `completed` 與 `N / N covered` 時自己合併（少了跨模型那一席的例外只有人的決定，見〈只差這一席的紀錄〉）。沒有這一行、有兩行、或讀不出來，也不合併：報告能貼、PR 能開，合併由人決定。

| reviewer 給的 | 報告寫的 | 結果 |
|---|---|---|
| HIGH | HIGH，Blocking | 過 |
| MEDIUM | HIGH，In-scope fix | 過 |
| MEDIUM | MEDIUM，Rejected | 過（gate 看到 Rejected 另外停下） |
| MEDIUM | LOW，In-scope fix | 不貼 |
| MEDIUM | 沒有對到任何一列 | 不貼 |
| LOW | 沒有對到任何一列 | 過 |

## 引擎的複本（#472）

Workflow 工具只載入它自己回過的路徑，或 session 工作目錄裡的檔案，plugin cache 與系統暫存目錄都被拒絕。`engine-copy` 把引擎複製到工作目錄的 `.claude/.idd/verify-engine/`（`--cwd` 的 clone 在工作目錄裡時放在 clone 裡），確認 git 忽略它才印出路徑；確認不了就 exit 3，改走 manual fan-out。引擎結束後用 `engine-remove` 刪掉。不要 commit 這個檔。

## 引擎沒有跑完時（#417）

parallel-ai-agents 從 2.26.0 起，引擎的每個席次邊做邊存下結果。`/idd-verify` 把位置指定在這一輪的目錄（`$VERIFY_DIR/pai-checkpoint`），所以它隨這一輪一起刪掉。不指定的話，引擎寫進 `~/.cache/pai-ensemble/` 而且不刪，裡面有整份 issue 正文；以前留在那裡的要自己刪。2.19.0 以上而較舊的引擎照樣用，只是不存結果。

**引擎停下的那一次。** `partial --dir <一輪> --stopped <Run ID>` 在 terminal 列出每個席次做到哪裡、找到什麼，並寫下「run 已經結束」的標記。Codex 那一席的紀錄裡沒有 finding，所以只印答案的檔在哪裡（這一輪的 `codex.md`）。這些不是報告：不貼、不更新 issue、不打 tag，也不自動改走 manual fan-out，因為那要多付一整輪。這一輪的目錄留著，最後一行是 `Verify stopped: workflow engine run <Run ID> did not finish — …`；下一次接得下去時才說會從存下的地方接著做。一段文字最多印 300 個字元，一個席次的檔最多讀 5,000,000 bytes。不帶 `--stopped` 只是看一看，不寫標記。

**下一次 `/idd-verify`。** 先照常準備新的一輪，再用 `resumable --dir <新的一輪>` 找同一個 issue 號碼留下來的一輪。只在這次會用引擎、而且它會存結果時找；改走 manual fan-out 時不找，留著的那一輪不動。下表全部成立才接著做，有好幾輪時取最新的：

| 條件 | 不成立時 |
|---|---|
| diff、兩個 commit、issue 正文、之前各輪與 Decision、diff 以外的寫入、規格檢查、附件的清單與內容、Devil's Advocate 的指示、審查規則，都和新的一輪相同（只有 IDD 自己放的標記後面那 24 個隨機字元與這一輪目錄的名稱可以不同） | 從頭跑，`why` 說出第一個不同的是哪一項 |
| 兩輪準備的時候，checkout 都只有受審的 commit，加上 IDD 自己的檔（見下）：審的是兩個不同的 commit，checkout 停在受審的 head，沒有別的改過、stage 過或沒有追蹤的檔，也沒有叫 git 略過別的檔（`skip-worktree`、`assume-unchanged`；sparse checkout 沒有放出來的檔不算，submodule 裡面的不查）。`history` 記在 `history.json` 的 `committed`，git 說不出來就是不知道。席次會讀 checkout 裡的檔，所以有別的東西時，那些檔改了看不出來。還沒 commit 的改動、`--file`、`--dir` 的審查都不接著做 | 從頭跑。不論是哪一輪，`why` 給同一個原因，說是留著的還是新的那一輪，並指向 `git status`；不說檔名，因為檔名可能是席次取的 |
| 至少一個 lens 席次存下了結果而還沒有做完（只剩 Devil's Advocate 或 Codex 時不算：前者讀的是其他席次的結論，做完的席次會重做；後者這次不一定會跑），而且引擎還沒有回傳（沒有 `findings.json`，也沒有 `master.md`），也沒有改走 manual fan-out 存下的報告（`findings_<席位>.md`） | 從頭跑 |
| 有「run 已經結束」的標記；沒有標記時，它的目錄與它自己的探針資料夾 60 分鐘內沒有任何變動。讀不到最後的變動時間時（例如探針資料夾裡有太深的目錄），算不知道，不接 | 從頭跑。它可能還在跑：兩個 session 共用一輪會混在一起，先做完的還會刪掉目錄（#288）。`why` 印出標記它的指令；有人在場時，skill 派席次之前先問要不要標記它、再問一次 |

IDD 自己的檔只有這些，在 checkout 或它的子資料夾裡都算：`.claude/.idd/state/` 底下的；git 沒有追蹤的 `.claude/.idd/local.json`；`.claude/.idd/attachments/issue-<N>/` 裡 git 沒有追蹤的檔，不含再下一層的資料夾；`.claude/.idd/routing-stats.jsonl`，沒有追蹤，或改過而沒有 stage。其中會告訴席次的都比對：`verify_forbidden` 在審查規則裡；附件清單後面的那一行是它們內容的 SHA-256，有一個讀不出來就當成不同。名單在 `verify-round.py` 的 `OWN_FILES`。git 忽略的其他檔不看。

接著做的是舊的那一輪，新準備的那一輪刪掉。接走時標記用掉，所以兩個 session 同時問，只有一個接得到。舊的那一輪裡關於 Codex 席位的紀錄、答案與探測結果，換成新的這一輪的：報告只說這一次的情形。探針資料夾不是它自己的那一個時，換一個新的。要從頭跑，就先 `remove --dir <舊的一輪>`。

- 沒做完的席次從紀錄接著做；已經做完的席次由引擎重做，Codex 的額度可能再付一次。
- 引擎用席次讀到的文字認出紀錄，所以呼叫引擎時 `contextBlock` 與 Devil's Advocate 的那一段要從 `engine-context.md` 與 `engine-da-focus.md` 原樣交出去。文字不同的席次只是從頭做，報告不會錯。報告的 Engine 行寫出引擎說接著做的是哪些席次、哪些沒有存下結果。
- 引擎自己也寫一份 `pai-checkpoint/args.json`。它最後才寫，早一點中斷時還沒有；席次也寫得到它。所以接著做時不用它，用上面那兩個檔，而且先和新的一輪比對過。
- `agentModel`、`codexModel`、`codexEffort`、`codexEnabled` 用這一次的值，不沿用上一次的。
- 比對能防止把別的 diff 的結果混進來，不能證明紀錄沒有被席次改過。
- `resumable` 的回答說有幾席存下了結果而還沒做完，以及由引擎決定哪幾席接著做：模型或文字不同的席次，引擎從頭做。它不含席次寫的文字，名稱不是 `new` 會取的目錄也不算一輪；不接的原因也不說留著的是同一張 issue，因為別的 repo 也有同一個號碼。
- 雲端 container 被回收時，這一輪的目錄也不在了，只能從頭跑。
