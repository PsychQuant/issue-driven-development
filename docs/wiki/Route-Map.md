# IDD Route Map

> `/idd-all` 有哪些 route、各自什麼時候用、做完停在哪裡。
> 來源是 repo 的 `docs/wiki/Route-Map.md`，wiki 逐字複製；要改就改那個檔。從問題找 path 請看 [Path Map](https://github.com/PsychQuant/issue-driven-development/wiki/Path-Map)。
> 最後核對：2027-01-01，main `9c48fac`；chain 的部分在 2027-01-02 隨 #457 更新。

**怎麼讀**：「現在」是已經可以用的行為。標 ⏳ 的是維護者已經決定、**還沒實作**的行為，現在執行不會這樣做。

一條 route 是「在哪裡跑、一次跑多少、怎麼交付、有沒有人在場」的一種組合，每一條都有自己的意義。特別討論過的 route 寫在下面各節，其他照預設值。

## Route 總表

終點指 verify 乾淨、其他檢查也都過時停在哪裡。加 `--review` 一律停在 verified。

| Route | 什麼情況用它 | 怎麼啟動 | 現在的終點 | 已決定的終點 |
|---|---|---|---|---|
| 本機單張，PR | 交代一張 issue，不必守著，做完直接收掉 | `/idd-all #N`（途中沒有開出別的 issue，或加 `--no-chain`） | merge 並 close | 相同 |
| 本機單張，direct-commit | 你在旁邊邊看邊回答，不需要 PR | `/idd-all #N --no-pr` | 在預設 branch 上就 push 並 close | 相同 |
| 本機多張 | 已經挑好幾張，要依序清掉 | `/idd-all #a #b` | 每張照本機單張 | 相同 |
| 本機 rest | 不挑，把能跑的 open issue 都跑完 | `/idd-all` 或 `/idd-all rest` | 每張照本機單張 | 相同 |
| 本機 chain | 途中牽出的相關 issue，或一張 epic 的 children，放在同一個 PR 一起解決 | `/idd-all #N` 走 PR 時預設就是；不要時加 `--no-chain` 或設定 `"chain": false` | 合開一個 PR，每一張都通過就 merge 並逐張 close；有一張沒過就整個停在 verified | 相同 |
| 雲端，有人在場 | 用手機或網頁看著它跑，隨時可以回答 | 在雲端跑 `/idd-all #N`，可以多張 | 開 PR，停在 verified | ⏳ merge 並 close |
| 雲端，無人值守 | 交給雲端做，之後再回來看結果 | 同上，沒有人在場時 | 開 PR，停在 verified | ⏳ merge 並 close |
| 雲端 rest | 不開電腦，也能把能跑的 issue 都跑完 | 在雲端跑 `/idd-all` | 一開始就拒絕 | ⏳ 每張照雲端單張 |

雲端不支援 chain 裡的子 issue：它們的 commit 不會 push，會隨 container 消失。

## 總原則

出錯機率低（verify 乾淨、結案檢查全過）而且能復原，就直接做完，再回報做了什麼、怎麼復原。收不回的動作才停下來問人。

## 預設值

| 遇到什麼 | 現在 | 已決定 |
|---|---|---|
| 怎麼交付 | 開 PR。加 `--no-pr`、`pr_policy: never`，或是沒有 push 權限的別人 repo，走 direct-commit | 相同 |
| 有問題要問 | 開始時就決定問不問。本機走 PR 不問，direct-commit 會問；雲端看有沒有人在場。問了會一直等 | ⏳ 照問，2 分鐘沒有人回應就照無人值守繼續，寫進報告（[#918](https://github.com/PsychQuant/issue-driven-development/issues/918)） |
| verify 乾淨，其他檢查也過 | 本機單張、多張、chain、rest 會 merge 並 close | ⏳ 雲端也一樣 |
| verify 沒過，或還有沒回答的釐清問題 | 停在 verified，說明原因 | 相同 |
| 只有執行的模型自己審過 | 驗證算不完整，停在 verified | 相同 |
| GitHub 請了 CODEOWNERS 來 review | repo 有 `CODEOWNERS` 就先問人，不看改了哪些檔；無人值守時不開 PR | ⏳ 改到有 owner 的檔才問；請了 review 就等對方看完，不自己合併（[#982](https://github.com/PsychQuant/issue-driven-development/issues/982)） |
| 這條 route 不支援 | 有兩處會改走別條：本機單張沒裝 ralph-loop 時改走 direct-commit，停在 verified；雲端加 `--no-pr` 時改走 PR | ⏳ 雲端加 `--no-pr` 直接拒絕；ralph-loop 不再是必要條件（#918） |

## 特別討論過的 route

### 本機 chain

`/idd-all #N` 走 PR 時的預設（[#457](https://github.com/PsychQuant/issue-driven-development/issues/457)）。每一張都通過，才自動合併那一個 PR，再逐張結案；有一張沒過就停在 verified。一次最多 10 張、衍生最多 3 層。rest、雲端、direct-commit 不 chain：途中開的 issue 留著，各自再跑。上次沒有合併的，再跑一次 `/idd-all #N` 會接手 branch 上的那幾張；branch 被改寫過就停下來問人。

### 雲端

有人在場與無人值守的終點相同，只差在遇到問題時：

| 遇到什麼 | 有人在場 | 無人值守 |
|---|---|---|
| 有問題要問 | 問你 | 寫進報告 |
| 貼文檢查有疑慮 | 給你看全文，你同意才貼 | 不貼，寫進報告 |
| 想開後續 issue | 給你看內容，你同意才開 | 不開，列在報告裡 |

⏳ 已經決定、還沒實作（[#994](https://github.com/PsychQuant/issue-driven-development/issues/994)）：

- **誰來驗證**：除非有例外，以這個 session 自己的模型為準，怎麼叫 reviewer 看那個模型的能力。只少跨模型那一席可以合併，合併訊息與結案留言會寫明是誰驗的。
- **自己審自己照舊不算**：執行的模型叫不動獨立的 reviewer、只有自審時，仍然停在 verified。
- **沒有 CI 的 repo**：停在 verified，因為沒有測試證據。

### rest

會跳過外人參與過的、等人回答的、parked、blocked、meeting 與已經 verified 的 issue。每一張在自己的獨立 clone 裡跑，不動啟動它的資料夾。

⏳ 雲端也支援 rest（[#995](https://github.com/PsychQuant/issue-driven-development/issues/995)），排在雲端自動合併之後。

## 和 Path Map 的對應

| Route | Path Map 的名稱 |
|---|---|
| 本機單張 | `P-auto-from-diagnosed`、`P-auto-full-swallow` |
| 本機多張 | `P-batch-drain` |
| 本機 chain | `P-chain-from-root`、`P-chain-epic` |
| rest、雲端 | 還沒有 |

`P-loop-autopilot` 與 `P-cron-autopilot` 是用 `/loop` 或排程啟動本機單張。
