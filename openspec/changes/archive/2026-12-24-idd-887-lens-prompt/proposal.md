**GitHub-side tracker**: #887

## Problem

`idd-verify` 走 manual fan-out 時，五個 Claude 席位的 prompt 是 `SKILL.md` 裡的五份範本，由協調的 session 每一輪逐份手填。漏掉一個區塊或填錯一個值，沒有程式會發現。

## Root Cause

- `verify-round.py` 只替跨模型那一席產生 prompt。
- 同一段說明（讀哪些檔、檔不見時怎麼寫、怎麼交報告）在五份範本各寫一次，規則檔的全文又要手貼五次。

## Proposed Solution

- `verify-round.py lens-prompt --role <席位>` 從這一輪的目錄組出 `prompt_<席位>.md`。派席的訊息只給這個路徑。
- 需求、之前各輪、diff 外的寫入、規格對照由與 `codex-prompt` 共用的同一段程式放進去。
- 少了任何一個輸入，或輸入彼此對不上時，停下，不留下 prompt。
- 受審的兩個 commit 由 `history` 記在 `history.json`。
- 獨立審查之後補上：diff 與那兩個 commit 逐檔比對；PR 的起點取自它自己的 base branch，`--branch` 的 head 取自那條 branch；舊 diff 的報告移到旁邊；受審的改動帶進來的附件另外列；Devil's Advocate 等齊所有 lens。

## Non-Goals

- 不改引擎（Tier 1）的 focus，也不改 `codex-prompt` 的輸出。
- 不改 reviewer 拿到哪些需求：plan 的留言仍不在 `context.md` 裡。
- `save` 與報告的檢查仍只有五個席位名稱；自訂 profile 的 lens 多於四個時共用最後一席。

## Success Criteria

- 五份 prompt 裡別人寫的文字都在資料標記之間，而且與跨模型那一席拿到的逐 byte 相同。
- `SKILL.md` 不再有任何一席的 prompt 文字。
- 每一個輸入各拿掉一次，`lens-prompt` 都以 2 結束，說明少了哪一項。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/verify-profiles.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/verify-scratch-paths/test.sh, plugins/issue-driven-dev/scripts/tests/verify-external-writes/test.sh, plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh, plugins/issue-driven-dev/scripts/tests/verify-diff-freshness/test.sh, plugins/issue-driven-dev/scripts/tests/checkout-keeps-ignored/test.sh, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md
  - New: plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh
