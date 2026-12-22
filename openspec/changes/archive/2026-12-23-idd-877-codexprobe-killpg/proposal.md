**GitHub-side tracker**: #877

## Problem

跨模型那一席的探測在等待逾時之後，用 `killpg` 結束 `codex-call`。macOS 上這一步可能丟出 `PermissionError`，沒有人接：`close-stage.py init` 以 1 結束，整張 issue 的 run 停在 Step 0.7；`verify-round.py probe` 也一樣。

## Root Cause

`Popen.wait` 最後一次檢查子行程與丟出 `TimeoutExpired` 之間有一段空檔。子行程剛好在這時結束，行程群組裡就只剩未回收的殭屍行程，而 macOS 的 `killpg` 對這種群組回 `EPERM`。以沒有改動的 `probe()` 量到 150 次裡 2 次（時限縮成 1 秒，子行程的壽命落在時限附近）。

## Proposed Solution

`probe()` 把「送不出訊號」當成探測的一種正常結果：接住 `PermissionError` 與 `ProcessLookupError`，之後最多再等 5 秒，答案是 cannot tell。最多等 5 秒，是因為 `EPERM` 也可能表示行程還活著但不准送訊號；沒有上限會把錯誤換成卡死。

## Non-Goals

- 不改用子行程剛好趕上的結束碼：沒有及時結束就是 cannot tell。
- 不改 `git-fixture-isolation` 測試裡的同類呼叫，那是 #879。

## Success Criteria

- 行程結束不了時，`verify-round.py probe` 以 11 結束，`close-stage.py init` 以 0 結束並寫下 run-state。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/codexprobe.py, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/probe-end.py
