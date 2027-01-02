**GitHub-side tracker**: #414

## Problem

#414 第一批的 verify 第 1 輪找到：有兩個區塊填好值之後仍然走不通。`idd-verify` Step 0.5 擋下沒有指名 issue 的審查；`idd-issue` Step 3.B 沒有印出 `--blocked-by` 的區塊要讀的一個值。另外，提早停下的幾個條件規格沒有寫，掃描漏掉幾種 shell 區塊，設定檔裡的文字要人填進 shell 的單引號。

## Root Cause

- 測試替每個區塊各自準備值，沒有把前一個區塊印出的那一行直接交給下一個區塊。
- 規格只寫了「值沒有填」這一種停下。
- 掃描只認得 `bash` 這個字，也只在一行的開頭找工具呼叫。

## Proposed Solution

- `idd-verify` 的 tracker 區塊收下 `none`，不查、往下走；空值仍然停下。
- `idd-issue` Step 3.B 印出 handler 要讀的三個值；測試把那一行原樣交給 `--blocked-by` 的區塊。
- 一條通用的 requirement 寫出改好的區塊在哪三種情況停下，以及哪三件事不停。`idd-issue` Stage 4.5 `abort` 與 `idd-close` Step 3.6 拒絕有兩個 JSON 值的檔；紀錄檔已經在時照實說。
- `idd-issue` Step 3.5 的 label 欄位由區塊自己從設定檔讀。Stage 4.5 沒有人在場時的預設也自己帶值，並認得 `ask`。
- 掃描把 `sh`、`shell` 與帶屬性的標籤當成 `bash`，在一行的任何位置找工具呼叫；沒有標語言的 shell 區塊多算一個。

## Non-Goals

- `idd-implement` Step 5.5：另有自己的 PR，因為它要的不只是值。
- 其餘 skill 剩下的讀取，以及 `idd-all`、`idd-verify` 的長區塊：之後的批次。

## Success Criteria

- Example 的每一列在 bash 與 zsh 的新 shell 都成立，新增的列在修改之前失敗。

## Impact

- Affected specs: `skill-block-values`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/skillblocks.py, plugins/issue-driven-dev/references/self-contained-blocks.md, .claude/rules/self-contained-bash-blocks.md, plugins/issue-driven-dev/scripts/tests/cross-block-vars, plugins/issue-driven-dev/scripts/tests/self-contained-gates, plugins/issue-driven-dev/scripts/tests/block-values/test.sh, plugins/issue-driven-dev/scripts/tests/cloud-session, plugins/issue-driven-dev/scripts/tests/spectra-install/test.sh, plugins/issue-driven-dev/skills/idd-issue/SKILL.md, idd-verify/SKILL.md, idd-close/SKILL.md, idd-update/SKILL.md, idd-implement/SKILL.md, idd-all/SKILL.md, idd-clarify/SKILL.md
