**GitHub-side tracker**: #422

## Problem

整合分支的檢查找到三處規格與程式不一致，其中一處會讓 run 做錯事：

- `/idd-all` 靠最後一行 `Diagnose stopped:` 知道診斷停下了。Step 0.5 因為有沒回答的 Clarity 列而拒絕時沒有印這一行，tracker 與缺 superpowers 時也沒有。issue 上有舊的 Diagnosis 時，run 會照舊的那一則往下做。
- `issuerefs.py` 的使用者是封閉清單，少了 `scripts/open-corrections.py`（#377）。
- rest mode 的旗標清單少了程式已經接受的 `--accept-no-cross-model`（#629）。

## Root Cause

- `Diagnose stopped:` 是 #397 為查不到作者那一處加的，後來的停下方式沒有跟著用同一行。
- 兩份清單在新增使用者與旗標時沒有一起改。

## Proposed Solution

- 每一個沒有寫 Diagnosis 就停下的區塊，標準輸出的最後一行都是 `Diagnose stopped: <原因> — #N …`；沒有區塊印的地方由 skill 自己寫。
- 兩份清單補上缺的那一項；使用者清單多一個測試，與程式逐一比對。

## Non-Goals

- 不改閘門的判定、結束碼與提問的方式。
- 不改 `/idd-all` 讀那一行的方式。

## Success Criteria

- 照原文執行 Step 0.4、Step 0.5 與 superpowers 的檢查，停下時最後一行都以 `Diagnose stopped:` 開頭並寫出 issue 號。
- 往下走、要提問、或值沒有填好時不印這一行。

## Impact

- Affected specs: `idd-diagnose-clarity-gate`, `idd-existing-work-lookup`, `idd-all-rest`
- Affected code:
  - Modified: plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh, plugins/issue-driven-dev/scripts/tests/clarity-gate/test.sh, plugins/issue-driven-dev/scripts/tests/tracker-check/test.sh, plugins/issue-driven-dev/scripts/tests/superpowers-staging/test.sh, plugins/issue-driven-dev/scripts/tests/issue-refs/test.sh, plugins/issue-driven-dev/scripts/tests/rest-queue/tables_check.py, plugins/issue-driven-dev/CHANGELOG.md
