**GitHub-side tracker**: #887, #893

## Problem

整合分支的 verify 找到幾處，一輪審查因此派不出 reviewer，或把沒有比對過的東西當成比對過：

- diff 裡有一行不是 UTF-8（例如 Big5 檔）時，`lens-prompt` 與 `codex-prompt` 都停下，整輪沒有 reviewer。
- 沒有 issue 的審查（參數表列著的用法）在收集 diff 外的寫入時停下。
- freshness 閘門的 `INPUT_SOURCE` 沒有任何地方設定；沒填時 PR mode 拿 `HEAD` 與自己比，一定通過。
- 還原 branch 的步驟在另一個 shell，`ORIGINAL_BRANCH` 沒有印出來。
- `verify-round.py` 也問 `lib/configsource.py`，規格卻寫只有三個讀者。

## Root Cause

- `diff.patch` 是 git 照檔案原樣寫的位元組，程式只收 UTF-8，而且把「讀不到」與「是空的」說成同一件事。
- 收集器把「沒有 issue」與「清單沒有傳到這個 shell」當成同一種空清單。
- 閘門的 `*)` 把沒填的來源當成本地審查。

## Proposed Solution

- 讀 `diff.patch` 時，讀不懂的位元組以 U+FFFD 代替；跨模型的 prompt 在標記外說明這件事。讀不到與空的各有自己的原因。報告對應哪一份 diff，照原始位元組判斷。
- 這一輪不是為某張 issue 建的、沒有 PR、清單傳到了而且是空的，三者都成立才寫 `(none recorded.)`；其餘照舊停下。
- 閘門自己帶 `INPUT_SOURCE` 與 `FROZEN_SHA`，只有 `local` 讀 `HEAD`，其他值停下。
- `ORIGINAL_BRANCH` 與兩個 commit 印在同一行，還原的區塊自己帶值。
- 規格寫明讀者是四個，以及各自怎麼處理拒絕。

## Non-Goals

- 沒有 issue 的 code 審查，規格對照仍然是「宣告讀不到」。
- 改寫 `idd-verify` 其他還在讀別的區塊變數的地方（#414）。

## Success Criteria

- 改到 Big5 檔的一輪，六席都有 prompt。
- 沒有 issue 的一輪，四個 lens 都有 prompt。
- 閘門照原樣執行、或來源填錯時，以非 0 結束，而且沒有比對。

## Impact

- Affected specs: `idd-verify`, `local-ci-gate`
- Affected code:
  - New: (none)
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/configsource.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/CHANGELOG.md, plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/scripts/tests/verify-diff-freshness/test.sh, plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh, plugins/issue-driven-dev/scripts/tests/config-source/test.sh
