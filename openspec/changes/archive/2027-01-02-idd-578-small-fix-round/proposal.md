**GitHub-side tracker**: #578

## Problem

`idd-verify` 的每一輪都派同樣的六席，每一席都讀整個改動，不論上一輪之後改了多少。50 行的修正也要再花一輪的用量，估計大約一百萬 token。#981 的第 4 點問的是同一件事：修正輪能不能少派幾席。

2026-11-01 以來的 171 份報告裡，有 50 輪接在一輪派滿席位的審查之後，而且 commit 還拿得到。其中 27 輪改了超過 150 行，11 輪的起點已經移動，5 輪超過整個改動的三分之一，2 輪有 security 的列。剩下最多 5 輪符合下面的條件。

## Root Cause

- 席位是寫死的：`verify-round.py` 的 `ROLES`、SKILL.md 的三份清單，都不看這一輪之前發生過什麼。
- 報告沒有寫它是哪一種輪、當時的需求是什麼，所以下一輪不知道哪一段已經有人完整讀過。

## Proposed Solution

- `verify-round.py shape` 在第一份 prompt 之前決定這一輪的形狀。十個條件全部成立才是小修正輪，看不出來就是完整的一輪，並印出原因。
- 小修正輪有三席：新的 `fix-check` 專看修正，Devil's Advocate 與跨模型那一席照舊讀整個改動。沒派跨模型時由 `requirements` 代替。
- 大小從最近一次**完整**的一輪算起，所以連續的小修正會累加。
- `check` 把形狀與需求的摘要寫進報告，下一輪讀回來。
- 關掉的方法有兩個：`--full-round`，以及設定檔的 `"verify_fix_rounds": "full"`。

## Non-Goals

- 不改什麼可以合併：R = T、審過整個範圍、跨模型那一席完成，仍是 `close-stage.py` 的條件。
- 不做「只剩文字的修正由一席審」（#981 第 4 點的原文）：只改文字的修正也照同樣的條件。
- 不改引擎 `team`、`codex` 與 `code` 以外的 profile。
- 不拆開 `/idd-verify` 的其他步驟，不改模型與 effort。

## Success Criteria

- 600 行的改動審過完整的一輪，再修 50 行，下一輪是三席；改 151 行就是完整的一輪。
- 小修正輪的報告寫 `3 / 3` 時，gate 讀成 clean，而且每一席都完成。
- 舊的五份 prompt 與跨模型的 prompt 逐 byte 不變。
- 在兩輪已經知道答案的舊審查上，三席找得到當時擋住合併的每一項（已量過，見 design.md）。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/verify-small-fix/test.sh
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/scripts/lib/reviewrules.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/references/fix-rounds.md, plugins/issue-driven-dev/references/config-protocol.md, plugins/issue-driven-dev/references/verify-profiles.md, plugins/issue-driven-dev/references/usecase-routing.md, plugins/issue-driven-dev/references/idd-verify-findings-schema.json, plugins/issue-driven-dev/scripts/tests/verify-round/prompts.sh, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/verify-gate/test.sh, plugins/issue-driven-dev/scripts/tests/verify-findings-presence/test.sh, plugins/issue-driven-dev/CHANGELOG.md, docs/commands.md
