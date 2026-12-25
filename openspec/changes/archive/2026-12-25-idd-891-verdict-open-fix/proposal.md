**GitHub-side tracker**: #891

## Problem

0 Blocking 而有一列高於 LOW 的 In-scope fix 時，沒有寫明判定是 PASS 還是 FAIL，兩種都貼得出去。寫 PASS 時，還有東西要修的一輪會得到 `idd-N-verified` tag。

## Root Cause

- `verify-round.py check` 只拒絕 gate 讀不出來的報告，而 gate 把 PASS 加上高於 LOW 的 In-scope fix 讀成 `not_clean`。
- Step 4.5 的程式區塊在判定不是 PASS 時只印一行，沒有停下，照樣打 tag。

## Proposed Solution

- 這種一輪的判定是 FAIL。`check` 拒絕寫成 PASS 的報告，並說出是哪幾列。
- `verify-gate.py` 不改：貼出去的舊報告照樣讀得出來。
- Step 4.5 在判定不是 PASS，或沒有拿到判定時停下，不打 tag。

## Non-Goals

- 0 Blocking 而只剩 LOW 的 In-scope fix 卻寫 FAIL 的報告，照舊可以貼。
- 不改 `/idd-all` 要不要再修一輪、合不合併的判斷：它看的是列，不是這個判定。

## Success Criteria

- PASS 加一列 MEDIUM 的 In-scope fix：`check` 以 1 結束並指出那一列；FAIL 加同一列以 0 結束。
- 判定是 FAIL 時，跑 Step 4.5 的區塊之後本機與遠端都沒有 tag。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/external-agent-delegation.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/auto-tag/test.sh, plugins/issue-driven-dev/CHANGELOG.md
