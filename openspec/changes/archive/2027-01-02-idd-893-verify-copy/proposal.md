**GitHub-side tracker**: #893、#761、#940、#612、#880

## Problem

- reviewer 會自己跑測試。`verify_forbidden` 只寫明哪些不能跑，擋不住不照做或沒看懂的那一席；會碰到真實資料的測試仍然在它拿到的程式裡（#893）。
- rest run 停止之後，或已經記錄了那一張，`close-stage.py push` 拒絕，`settle-merge` 卻仍然把結案交出去（#761）。
- 前一個 change 的獨立審查另外指出：人在 PR 開出之後否決 plan 的 `## Plan Aborted` 被當成 pipeline 自己的留言，PR 仍會被接手（#940）；`ps` 讀不出行程年齡而印 0 時，舊格式的鎖會被當成 PID 重用（#612）；`cleanup` 沒有說主資料夾搬動之後怎麼辦（#880）。

## Root Cause

複本只有整個 repository 的 clone 可用，沒有地方讓使用者先把那些測試拿掉。`settle-merge` 只看 token，不看 run 是否還在做這一張。

## Proposed Solution

- 設定檔的 `verify_copy`：一個指令。`verify-round.py rules` 在這一輪的資料夾 clone 受審的 head，不跑 hook，執行那個指令，把結果在複本裡 commit 成 head 之上的一個 commit。規則與 prompt 把這份複本寫成 checkout。
- 做不成就停下，不派 reviewer，也不留下前一次的規則、複本或它的紀錄。head 裡有指到複本外面的 symbolic link 時也停下：指令會刪到或寫到外面。
- `lens-prompt` 核對複本的 head 與受審的 head 相同，而且複本還在。
- `settle-merge` 在 run 已停止、或這一張已經記錄時回 `unsettled`，原因寫明用 `/idd-close`。
- `## Plan Aborted` 與 `## Open change` 是人在 plan mode 的決定：PR 開出之前的不擋，之後的擋。
- 年齡讀成 0 時當成讀不到。

## Non-Goals

- 不限制 reviewer 的工具：不照規則離開複本、或取出舊 commit 的那一席，仍然做得到。
- 整個主資料夾被複製、而原本的那一份不在時，複製出來的那一份仍可接手用 `--dir` 建的 clone。

## Success Criteria

- 程式的每一件事各有一個測試；拿掉的檔在複本裡 `git checkout -- .`、或再 clone 一次，都不會回來。

## Impact

- Affected specs: `cloud-session-runtime`, `idd-verify`, `local-ci-gate`, `idd-all-rest`, `concurrent-session-tree-lock`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/scripts/lib/configsource.py, plugins/issue-driven-dev/scripts/lib/openpr.py, plugins/issue-driven-dev/scripts/close-stage.py, plugins/issue-driven-dev/scripts/idd-tree-lock.sh, plugins/issue-driven-dev/scripts/idd-clone.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/verify-round.md
