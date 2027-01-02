## Context

`rest-queue.py next` 在它打開著的暫存資料夾裡先跑 `git clone`，再跑 `git submodule update --init --recursive`，都成功才把資料夾移到定位。它拿著這個 run 的鎖，做完才放開。

查到與試過的（git 2.43 與 2.51）：

| 項目 | 結果 |
| --- | --- |
| git 自己的重試 | 每個 submodule 的 clone 失敗時，git 會立刻再試一次，所以看到的錯誤已經是第二次失敗 |
| `git clone` 失敗之後 | git 會清空它的資料夾，所以可以在同一個資料夾裡再試 |
| 借用 shallow 的 repo | git 拒絕，每次都失敗 |
| 借用缺檔案的 partial clone | git 在複製物件時失敗，每次都失敗 |
| 同一層有幾個 submodule | git 先把它們全部 clone 好，才開始取出第一個。中間失敗時，已經 clone 好的那些沒有檔案；之後再跑 `git submodule update`，git 只比對 commit，認為它們已經是最新的，資料夾就一直是空的，而指令以 0 結束 |

## Goals / Non-Goals

**Goals:**

- 網路斷一次不會結束整個 run
- 這台電腦上已經有的 submodule 物件不再下載
- 做好的資料夾一定完整，也不依賴起始 repo

**Non-Goals:**

- 不判斷哪一種失敗是暫時的
- 不換下一張 issue
- 不改 CI 閘門的行為

## Decisions

### 任何失敗都再試，不看 git 印了什麼

第一版比對兩種錯誤文字。網路中斷的說法太多，還會隨 git、curl、ssh 的版本與語言改變，漏掉一種就等於沒有修好。代價是永久的錯誤（repo 不存在、沒有權限）會晚 70 秒，加上多試兩次的時間，才停下。

被訊號結束的 git 不再試，因為那是有人或系統要它停。clone 失敗又在資料夾裡留下東西時也不再試，因為第二次只會說資料夾不是空的，蓋掉真正的原因。

### 試三次，等 10 秒與 60 秒

git 自己已經立刻重試過一次，所以馬上再試沒有多少用處。次數與秒數寫在 `rest-queue.py` 的 `NET_WAITS`，要改只改那一行。測試裡不等。

### 三次都失敗就停下整個 run

issue 正文提過「記為停下、接著下一張」。每一張的資料夾都從同一個 `origin`、同一個預設 branch 做出來，下一張會停在同一個地方，還白白用掉一張。停下的這一張留在進行中，之後再下同一個指令就從它開始。

### 借用物件，再複製進來

用 `git submodule update --reference <起始 repo 的那一個> --dissociate`。做好的資料夾要能自己存在，所以一定要複製（`--dissociate`）；CI 閘門的資料夾用完就刪，可以一直借著，所以兩邊的指令不同，共用的只有「哪些可以借」。

- 借用只是省時間，結果由後面那個一般的指令決定。借不成時不能當成網路中斷：shallow 與 partial clone 每次都會失敗，那樣每一張 issue 都會白等 70 秒。
- 一個借不成，這次嘗試就不再借其他的。網路真的斷了的時候，才不會每個 submodule 都等一次逾時。shallow 的不會走到這一步，會先略過。
- git 在複製之前就被結束時，那一個 submodule 還靠著起始 repo。這種的刪掉，由一般的指令重新抓。
- 只有這台電腦有、沒有推出去的 submodule commit，不會因為借用而取出來。這一點與不借用時相同，也有測試。

### 沒有檔案的 submodule 要補上

再試之前，找出「clone 好了而沒有 index」的 submodule，刪掉它的 `.git` 檔，只留 `.git/modules` 裡的 repo。git 就把它當成剛 clone 好的，取出檔案，不再下載。`git submodule update --force` 只補得了一般的 submodule：`.gitmodules` 寫 `update = merge` 時它說已經合併好，資料夾還是空的。

### 共用的程式放在 `scripts/lib/submodules.py`

從 `idd-ci-gate.sh` 搬出來，兩邊各自傳入自己跑 git 的方式。閘門照 `configsource.py` 的方式載入它，讀不到時以錯誤 4 結束，不執行檢查：另外留一份在閘門裡，就又有兩份要維護。

### `next` 在背景執行

Bash 工具的前景指令最多十分鐘，大的 repo 加上重試會超過，而被中止的 `next` 要從頭再建。在背景執行時，這個 run 的其他指令要等它結束：它們等鎖只等 30 秒。

## Risks

- `next` 等待時仍拿著鎖。clone 本來就要好幾分鐘，情況與現在相同。
- 閘門的安裝不完整、少了 `lib/submodules.py` 時，閘門以 4 結束。以前它不需要這個檔案。
