**GitHub-side tracker**: #885

## Why

探測逾時、系統又不准送訊號時，`codex-call` 會留著跑到它自己的時限，而輸出和一般的逾時一樣。查問題的人看不出有行程留著，也沒有 pid。

## What Changes

- 等完之後呼叫還在跑時，探測的那一行加上 `the call (pid N) could not be ended`。`verify-round.py probe` 與 `close-stage.py init` 印的是同一行。
- 呼叫其實已經結束時，那一行與原來相同。

## Non-Goals

- 答案仍是 cannot tell，結束碼與等待的時間都不變。
- 不再送別的訊號，也不等到它結束。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/codexprobe.py, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/close-stage/scenarios.sh, plugins/issue-driven-dev/CHANGELOG.md
