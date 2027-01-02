**GitHub-side tracker**: #984

## Problem

`/idd-all rest` 替每一張 issue 做一個自己的 clone，並取出裡面的 submodule。網路在這中間斷了一次，整個 run 就停下來，之後再下一次同樣的指令就成功了。有大型 submodule 的 repo，每一張還要花十分鐘以上，因為 submodule 每次都從網路重新抓。

## Root Cause

- `rest-queue.py next` 的 `git clone` 與 `git submodule update` 只要一次不是 0，`next` 就以 3 結束，`idd-all` 照〈整個 run 停下〉結束整個 run。
- 主 repo 的 clone 會借用起始 repo 已有的物件，submodule 沒有。
- `idd-all` 沒有寫要在背景執行 `next`，而 Bash 工具的前景指令最多只能跑十分鐘。

這個 change 的第一版（PR 986）只認得兩種錯誤文字，只重試 submodule 那一步，只多試一次，中間也不等。`curl 56`、HTTP 502、`early EOF` 或 `git clone` 自己失敗時，run 照樣停下。

## Proposed Solution

- `git clone` 與取出 submodule 都最多試三次，中間等 10 秒與 60 秒，不看 git 印了什麼。被訊號結束的不再試。
- 再試時在同一個暫存資料夾裡接著做：已經取出的 submodule 不再抓；前一次只 clone 好、還沒取出檔案的，會補上檔案。
- 起始 repo 已經有的 submodule，從那裡複製物件，只抓缺的。借不成的在同一次嘗試裡照舊從網路抓。
- 「哪些 submodule 可以借」只寫在 `scripts/lib/submodules.py`，CI 閘門也改用它。
- `idd-all` 在背景執行 `next`，等它結束才跑這個 run 的其他指令。

## Non-Goals

- 三次都失敗時不換下一張 issue：每一張的資料夾都從同一個 `origin` 建，下一張會停在同一個地方。
- 不判斷這張 issue 用不用得到 submodule，一律取出：`next` 在診斷之前執行，這時還不知道。
- 巢狀的 submodule 仍然從網路抓，與 CI 閘門相同。
- `idd-clone.py` 與 `idd-worktree.sh` 也會下載 submodule，這次不改。
- CI 閘門怎麼借、怎麼退回，行為不變。

## Success Criteria

- clone 或 submodule 失敗一次之後成功時，`next` 交出那一張 issue。
- 三次都失敗時，`next` 以 3 結束，寫出試過幾次與 git 的錯誤文字，不留下半成品在資料夾的位置。
- 起始 repo 有的 submodule 不再從網路收到任何物件，做好的資料夾之後也不依賴起始 repo。

## Impact

- Affected specs: `idd-all-rest`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/submodules.py
  - Modified: plugins/issue-driven-dev/scripts/rest-queue.py, plugins/issue-driven-dev/scripts/idd-ci-gate.sh, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/rest-queue/test.sh, plugins/issue-driven-dev/CHANGELOG.md
