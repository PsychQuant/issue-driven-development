# 別人的 repo：IDD 不留下自己的痕跡（#363、#364、#429、#859）

issue 開在使用者不擁有的 repo 時，IDD 自己的流程產物不寫進那個 repo，也不寫進目前所在的無關資料夾。本檔是這條規則的正本；`idd-issue`、`idd-clarify`、`idd-update`、`idd-diagnose`、`idd-plan`、`idd-implement`、`idd-verify` 與 [`dashboard-comment.md`](dashboard-comment.md) 引用本檔，判定一律交給 `scripts/target-place.py`，不靠模型記憶。

## 兩個問題，分開判定

| 問題 | 指令 | 回答 | 決定什麼 |
|------|------|------|----------|
| 目前的目錄是不是 issue 所在 repo 的 clone | `target-place.py relation --repo R` | `same`、`fork`、`cross-a`、`cross-b` | target 要不要記在這個目錄的設定裡 |
| 使用者能不能寫 issue 所在的 repo | `target-place.py access --repo R` | `write`、`third-party` | IDD 的內部註記能不能寫進那張 issue |

`relation` 的四個回答是封閉列舉，不得依性質相似類推第五個：

| 回答 | 條件 |
|------|------|
| `same` | 目錄在 git work tree 裡，remote `origin` 指向 R（不分大小寫，有沒有 `.git` 都算） |
| `fork` | `origin` 指向另一個 GitHub repo，而 GitHub 回報它的 parent 是 R |
| `cross-a` | 目錄不在 git work tree 裡 |
| `cross-b` | 其餘全部：沒有 `origin`、URL 不是 GitHub repo 的寫法、指向別的 repo 而且不是 R 的 fork、或 GitHub 讀不到那個 repo |

`access` 用 REST 讀 `repos/R` 的 `permissions`：有 `admin`、`maintain` 或 `push` 才是 `write`。讀不到（網路、權限、repo 不存在）一律當 `third-party`。只看有沒有寫入權，不看 repo 是公開還是私有，也不看 owner 是誰。

權限要在寫入的同一個 Bash 區塊裡問。shell 的變數不跨工具呼叫（#414），前一個區塊算出的 `$SCRUB_LEVEL` 到下一個區塊可能是空的；`$SCRUB_LEVEL` 管的是隱私審查的嚴格程度，不拿來決定這裡的事。script 跑不起來時當成 `third-party`（或 `skip`）。

## 不做的事（封閉列舉，只有這幾項，不得依性質相似類推）

| # | 條件 | 不做 | 改成 | 落地 |
|---|------|------|------|------|
| 1 | `relation` 是 `cross-a` 或 `cross-b` | 把 target 寫進目前目錄的 `.claude/.idd/local.json`，或動 `.git/info/exclude` | target 只用在這一次，印一行「此次 target 不會被記住」 | `idd-issue` Step 0.5.E、0.5.F（`target-place.py remember`） |
| 2 | `access` 是 `third-party` | 把 `### Clarity Surface` 寫進 issue 正文 | 只顯示在終端機，不存檔 | `idd-clarify` Step 6 |
| 3 | `access` 是 `third-party` | `/idd-clarify` 失敗時在正文加 deferred placeholder | 報告寫明 Clarity 沒有跑成 | `idd-issue` Step 4.6 |
| 4 | `access` 是 `third-party` | 建立或指派 milestone | 印一行原因 | `idd-issue` Step 3.5 (c)、Step 4.5 |
| 5 | `access` 是 `third-party` | 把 `## Current Status` 寫進 issue 正文 | 寫進本機紀錄 `current-status.md` | `idd-update` Step 5 |
| 6 | `access` 是 `third-party` | 貼或更新 dashboard comment | 不貼，也不另存 | [`dashboard-comment.md`](dashboard-comment.md)，`idd-diagnose`、`idd-implement`、`idd-verify`、`idd-close` |
| 7 | `access` 是 `third-party` | 把 `### Linked-Context Siblings Filed` 寫進 issue 正文 | 寫進本機紀錄 `linked-context-siblings.md` | `idd-issue` Step 4.7 |
| 8 | `access` 是 `third-party` | 在那個 repo 開 sibling issue | 列在 Step 5 的報告當建議（見〈sister sweep〉） | `idd-issue` Step 4.7 |
| 9 | `access` 是 `third-party` | 在那個 repo 開 sister／follow-up issue | 列在該 skill 的輸出當建議（見〈sister sweep〉） | `idd-diagnose` Step 3.6、`idd-plan` Step 2.5、`idd-implement` Step 5.7、`idd-verify` Step 5b |
| 10 | `access` 是 `third-party` | 把 `### Sister Concerns Filed`、`### Tangential Observations`、`### Sister Bugs Filed` 加進自己貼的 comment，或貼 follow-up 對照表留言 | 寫進本機紀錄 | 同上 |
| 11 | `access` 是 `third-party` | 把 `## Clarification (added during diagnose)` 寫進 issue 正文 | 寫進本機紀錄 `clarification.md`，答案用在這次 diagnose | `idd-diagnose` Step 3.4 |
| 12 | `access` 是 `third-party` | 把 `<!-- idd:diagnosed-body … -->`（診斷做完的記號，#350）加進自己貼的 Diagnosis | 不寫，也不另存；下一次 `/idd-all` 重新診斷 | `idd-diagnose` Step 5 |

第 1 項有一個例外，也只有這一個：目前的目錄是別人 repo 的 clone，使用者在 E-TP 選了「自己的 tracking repo」。那一格照 #192 寫回設定並寫 `.git/info/exclude`（`remember --tracking`），因為那份設定就是 #192 的目的，而且留在 clone 裡、不會被推送。目錄不在 git work tree 裡時，這個例外不適用。

使用者在指令裡用文字點名 target（「開到 `owner/repo`」）視同 `--target owner/repo`：不寫回設定，不進 fork 偵測。

## 照常做的事

- 建立 issue 本身，以及給維護者看的內容：Diagnosis、Implementation Complete、verify 報告、PR。這些是使用者要對方讀的東西，仍然經 `gh-egress.sh` 與隱私審查送出。這四種以外、IDD 自己記帳用的區塊（上表第 2、5、6、7、10、11、12 項）是內部註記，即使附在 Diagnosis 這類留言裡也不寫。Diagnosis 裡的 `### Vagueness Pre-check` 是診斷內容的一部分，照常。
- baseline tag：照 `idd-issue` Step 3.6 的 `baseline-tag.py place`（#645）。tag 打在 issue 所在的 repo；目前的目錄不是那個 repo 的 clone 時，不在這個目錄打 tag、不 push，改經 API 建立，沒有權限就印警告略過。
- `idd-diagnose` 的 Clarity 閘門不為此改：正文沒有 `### Clarity Surface` 的 issue 照舊通過；有未回答的列時照舊拒絕，而且不問（#422），因為答案沒有地方寫。

## 本機紀錄

位置：使用者家目錄底下的 `.claude/.idd/<owner>/<repo>/<N>/`（owner 與 repo 一律小寫）。它在所有 repo 之外：目前的目錄可能不是 repo，也可能是不相干的 repo，放在那裡就是上表第 1 項要避免的事。

| 檔名 | 寫入者 | 內容 |
|------|--------|------|
| `current-status.md` | `idd-update` Step 5 | 本來要寫進正文的 `## Current Status` 區塊，每次整份取代 |
| `linked-context-siblings.md` | `idd-issue` Step 4.7 | 本來要寫進正文的 `### Linked-Context Siblings Filed` 區塊：每個候選一行，寫明沒有開 issue，或使用者確認後開出的編號 |
| `sister-concerns.md` | `idd-diagnose` Step 3.6 | 本來要加進 Diagnosis comment 的 `### Sister Concerns Filed` 區塊 |
| `clarification.md` | `idd-diagnose` Step 3.4 | 本來要寫進正文的 `## Clarification` 問答 |
| `tangential-observations.md` | `idd-plan` Step 2.5 | 本來要寫進 plan comment 的 `### Tangential Observations` 區塊 |
| `sister-bugs.md` | `idd-implement` Step 5.7 | 本來要加進 Implementation Complete 的 `### Sister Bugs Filed` 區塊 |
| `follow-up-findings.md` | `idd-verify` Step 5b | 沒有開 issue 的 `Follow-up` finding，每次整份取代 |

寫入只經 `target-place.py record` 與 `sweep`（同一段程式），檔名是封閉清單，其他名稱會被拒絕。路徑上有 symbolic link 時不寫。這份紀錄目前沒有 skill 會讀：`idd-list` 與 `idd-update` 的 phase 仍然從 issue 的 comment 推導。

Clarity Surface 不存本機紀錄：沒有寫入權的 issue 不會由使用者來 diagnose，存了也沒有人讀。

## sister sweep（五個步驟，#429、#859）

適用的只有這五步，不得類推：`idd-issue` Step 4.7、`idd-diagnose` Step 3.6、`idd-plan` Step 2.5、`idd-implement` Step 5.7、`idd-verify` Step 5b。後四步用同一個指令問，`target-place.py sweep`：最後一行是 `sweep: write`（照平常做）、`sweep: third-party` 或 `sweep: unattended`；後兩種時它已經把標準輸入的稽核區塊存進本機紀錄。沒有印出那一行（script 跑不起來，或檔案不在）當成 `sweep: third-party`。稽核區塊先用 Write 工具寫成檔案，再以 `< '<AUDIT_FILE>'` 接進去，不寫在指令裡的 here-document：內容可能引用 issue 或留言的原文，其中一行剛好等於結束符時，後面的文字會被 shell 當成指令執行。下面以 Step 4.7 為例，其餘四步的「正文」換成各自的 comment、「Step 5 的報告」換成該 skill 的輸出。

對沒有寫入權的 repo，Step 4.7 預設不寫任何東西。IC_R011 的「預設直接開」在這裡不適用（[`ic-r011-checkpoint.md`](ic-r011-checkpoint.md) §1.3 第五列）。

1. 稽核區塊不寫進剛建立的 issue 正文，存進本機紀錄 `linked-context-siblings.md`。沒有候選時不寫紀錄。
2. 候選不開 issue。Step 5 的報告把每個候選列成一行建議：標題，以及它是從哪裡看出來的。
3. 要把其中幾張開到上游，必須是使用者在這一次執行裡，看過列出的候選之後明確說要開哪幾張。先前的授權、設定檔、`AI_LOW_BAR_ISSUE_FILING` 都不算。確認過的那幾張照一般的建立流程送出（`gh-egress.sh create`，隱私審查用 `enforce`），本機紀錄補上編號；正文仍然不寫稽核區塊。
4. 無人值守（`is_unattended`）時不問、不開，候選只留在本機紀錄與報告。

這三種以外的去處（例如改開到使用者自己的 tracking repo）目前沒有做：使用者要的話，對那個 repo 另外跑一次 `/idd-issue --target`。

## 為什麼

2026-10-02 用 `/idd-issue` 對一個只有讀取權的上游 repo 開 issue，當時的目錄是一個不是 git repo 的本機資料夾。照當時的 skill 文字執行會出三件事：target 被寫進那個資料夾的設定，之後在那裡開的 issue 全部導向別人的 repo；Clarity Surface 與 Current Status 被貼進別人的公開 issue；baseline tag 打進目前目錄的 repo。那一次靠模型手動偏離才沒出錯。寫成 script 的判定之後，對不對可以用測試驗證（`scripts/tests/target-place`、`scripts/tests/third-party-target`）。
