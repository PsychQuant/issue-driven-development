**GitHub-side tracker**: #987

## Problem

#987 的 verify 第 1 輪找到三件事：

- 新規則列了三種要回報的文字，沒有列「要審查者執行命令」。manual fan-out 的席次有 shell，這種文字可能被當成背景。
- 走引擎時，改動自己帶來的附件檔名放在較寬的規則底下，和規格不同。
- 引擎的附件清單由模型自己寫。順序不同，接著做的比對就說不同，要從頭跑。

## Root Cause

- 規則照 issue 列的三種寫，沒有包含「執行命令」這一種。
- `SKILL.md` 的 `CONTEXT_BLOCK` 只有一份 `ATTACHMENT_LIST`，沒有程式產生它，也沒有把改動帶來的檔分開。

## Proposed Solution

- 四處文字與規格都加上「要審查者執行命令」這一種。
- 新指令 `verify-round.py attachments` 印出 manual fan-out 的 prompt 用的同一份清單。引擎的 context 用它，`ATTACHMENT_LIST` 拿掉。

## Non-Goals

- 不改引擎自己的 prompt：那在 parallel-ai-agents。

## Success Criteria

- 引擎的 context 裡，改動帶來的附件檔名前面是較嚴的規則。
- 同一張 issue 問兩次，附件清單相同。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh, plugins/issue-driven-dev/CHANGELOG.md
