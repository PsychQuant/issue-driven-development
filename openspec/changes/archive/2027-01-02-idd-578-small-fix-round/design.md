## Context

一輪 `idd-verify` 有四個 lens、Devil's Advocate 與跨模型那一席，每一席都讀整個改動。修正之後的那一輪也一樣，即使修正只有幾十行。`history` 已經從 GitHub 讀回之前各輪的報告，`check` 已經在報告裡寫程式產生的行，所以這裡用同一套做法，不另外存狀態。

做之前先量過：拿 #603 的第 2、3 輪，用新的三席重新審當時的 commit，看找不找得到已經知道的缺陷。

| 輪 | 已知缺陷 | 新的三席 |
| --- | --- | --- |
| 2 | 兩項 Blocking | 兩項都找到 |
| 3 | 兩項 Blocking、兩項 In-scope fix | 四項都找到；兩項 In-scope fix 的等級比當時低一級 |

第 3 輪的兩項 Blocking，當時只有這次沒派的 logic、security、regression 提出過。漏掉的是四項 LOW。樣本只有一張 issue 的兩輪，各跑一次，所以它只能說三席不是明顯不夠，不能證明永遠夠。

## Goals / Non-Goals

**Goals:**

- 小修正之後的一輪少用席位，而每一行仍然有人讀過
- 由程式決定，不由寫程式的同一個 session 判斷「這次只是小改」
- 看不出來時派完整的一輪

**Non-Goals:**

- 不改合併的條件
- 不為只改文字的修正另開一條路
- 不讓設定檔把門檻調鬆

## Decisions

### 從最近一次完整的一輪算起

如果從上一輪算起，連續十次各 100 行的修正就永遠不會再有完整的一輪。從最近一次完整的一輪算起，大小會累加，而且每一行不是由完整的一輪讀過，就是在 `fix.patch` 裡。

替代方案：只准連續一次小修正輪。否決：累加已經做到同一件事，而且不必多記一個次數。

### 150 行與三分之一

兩個數字是選的，不是算出來的。50 輪裡，超過 150 行的有 27 輪，另有 5 輪超過三分之一。放寬到 300 行與一半時，在看 security 的列之前最多會有 16 輪，其中更多要修的列不在修正碰到的地方。數字在 `verifyhistory.py` 開頭，之後可以改。

### 留下哪三席

- `fix-check`：對照之前要修的每一列、修正弄壞了什麼、同一類的缺陷別處還有沒有。用的是量測時的那一份文字。
- Devil's Advocate：照舊讀整個改動。
- 跨模型那一席，沒派時是 `requirements`：這兩席逐一對照每一項需求，留一席。

少掉的是 logic、security、regression。之前有 security 的列要修時，就不是小修正輪。

替代方案：只留一席，它通過就算通過（#981 的提議）。否決：那樣就沒有人讀整個改動，也改了合併的條件。

### 形狀寫在報告裡

`check` 在 `Round check:` 的下一行寫 `Review shape: …; requirements <摘要>`。下一輪從 GitHub 畫出來的報告讀回它，不在本機存檔，所以換一台電腦或雲端 session 也一樣。commit 放在 code span 裡，GitHub 才不會把它縮短。讀回來的只有形狀與摘要；commit 從 `Reviewed` 那一行讀。

`Reviewed` 仍然寫整個範圍，合併前的檢查讀的就是它。

替代方案：寫進 `Round check:` 那一行。否決：`verify-gate.py` 的樣式讀到那一行的結尾，多出來的字會讓它讀不懂。

### 需求用摘要比對

`context` 把標題與正文（不含 `## Current Status`）的 SHA-256 寫進 `requirements.sha256`。需求改過，就不能說之前那一輪審的是同一件事。decision 留言只看時間：比那一輪的報告晚就派完整的一輪。

### 設定檔只能要求更多

`verify_fix_rounds` 有任何值都算要求完整的一輪，被 git 追蹤的檔、讀不懂的檔也算。這與 `verify_forbidden` 不同：那一欄會把字寫進 reviewer 的規則，所以只認使用者自己的檔；這一欄只會多派席位，受審的 commit 用它得不到好處。

## Implementation Contract

- `shape --dir D --profile P --cross-model yes|no|quota [--full-round] [--cwd C]` 印一行：`full (<原因>)` 或 `small-fix (since <commit 前 12 碼>; seats: …; T = <n>)`，結束碼 0。寫 `scope.json`；小修正輪另外寫 `fix.patch` 與 `focus_fix-check.md`。
- `seats --dir D` 一行印一個這一輪的 Claude 席位。沒有 `scope.json` 時是原來的五席。
- `history` 與 `context` 重跑時刪掉 `scope.json` 與 `fix.patch`。
- `lens-prompt` 拒絕不在這一輪的席位（結束碼 64）。
- `check` 寫 `Review shape:` 那一行；小修正輪的 T 不對就不貼（結束碼 1）。沒有 `scope.json` 就沒有那一行。

驗證：`verify-small-fix`、`verify-round`、`verify-gate`、`verify-findings-presence` 四個 suite。

## Risks / Trade-offs

- [三席漏掉六席會找到的缺陷] → 條件收得緊；兩輪的實驗找到全部的 Blocking；任何人都可以用 `--full-round` 要求完整的一輪。
- [實際用到的機會不多] → 過去兩個月最多 5 輪。修正變小時才會多起來，所以 `fix-rounds.md` 說明不要為此拆開修正。
- [省下的量只是估計] → 以一席 20 萬到 34 萬 token 算，一輪省 40 萬到 80 萬，沒有實際量過。
- [更新之後的第一輪一定是完整的] → 舊報告沒有 `Review shape:` 那一行。這是刻意的。
- [`/idd-all` 在一輪之前合併預設 branch，起點就移動了] → 那一輪是完整的。這也是刻意的：合進來的程式沒有人審過它與這次改動的關係。

## Migration Plan

不需要。舊報告、正在進行的一輪、引擎 `team` 與 `codex` 都照原來的做法。

## Open Questions

(none)
