**GitHub-side tracker**: #984

## Problem

#984 的 verify 第 1 輪找到：

- submodule 有一個檔案寫不出來時，`next` 仍然以 0 結束，交出缺檔案的資料夾。改動之前是以 3 結束並說明原因。
- repo 本身有 Git LFS 檔，而 `git clone` 時其中一個下載斷線時，`next` 只試一次就停下整個 run。
- 少了 `scripts/lib/submodules.py` 時，CI 閘門每一種呼叫都以 4 結束，規格沒有寫到。
- 幾個較小的落差：commit 裡有 `.gitmodules` 沒有寫到的 submodule 時，補檔案的步驟沒有作用；取出 submodule 的指令沒有指定 clone 的 git 目錄；git 底下的程式被訊號結束時仍然再試；密碼裡有 `/` 的 URL 印得出密碼；規格有兩處與程式不一致。

## Root Cause

- git 寫不出某個檔案時會報錯，但已經移動了 `HEAD`。下一次 `git submodule update` 只比對 commit，當成已經是最新的，以 0 結束。上一個 change 在再試之前只找完全沒有檔案的 submodule，看不到只缺幾個檔案的；而且用 `git submodule foreach` 找，它遇到 `.gitmodules` 沒有寫到的 submodule 就停住。
- `git clone` 取得了 repository、只有檔案沒有全部取出時，會把 repository 留在資料夾裡。`next` 看到資料夾不是空的就不再試。

## Proposed Solution

- 每一次再試，以及借用失敗之後，都用 `git submodule deinit --force --all` 清空 submodule 的工作目錄，再由 git 全部重新取出。repository 留著，所以不重新下載。這樣最後那個指令以 0 結束時，每個檔案都是它這一次取出的，不需要另外檢查缺了什麼。取代原本找空 submodule 的函式。
- `git clone` 留下了 repository 時，下一次改用 `git checkout --force` 取出檔案，與其他失敗一樣最多三次。
- 對 clone 跑的 submodule 指令都指定 git 目錄與工作目錄。
- 大於 128 的結束碼當成被訊號結束，不再試。
- 印出 git 的文字之前，拿掉 `://` 到同一個字最後一個小老鼠符號之間的全部內容。
- 閘門的程式不改，在規格寫明少了這個檔案時以 4 結束。
- 規格寫明：略過 shallow 的複本是 `next` 自己加的條件；做不成 clone 時的結束碼是在試過三次之後。

## Non-Goals

- 不判斷檔案寫不出來的原因是不是暫時的：照樣試三次，再以 3 結束。
- ssh 自己印出的帳號名稱不拿掉。它不在 URL 裡，也不是密碼。
- 停住而沒有斷的連線仍然沒有時限。改動之前就是這樣。

## Success Criteria

- submodule 有一個寫不出來的檔案時，不論起始 repo 有沒有這個 submodule，`next` 都以 3 結束，不交出資料夾。
- repo 本身的檔案要由 filter 下載，而第一次下載失敗時，`next` 交出完整的資料夾，repository 只 clone 一次。

## Impact

- Affected specs: `idd-all-rest`, `local-ci-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/scripts/tests/config-source/test.sh, plugins/issue-driven-dev/CHANGELOG.md
