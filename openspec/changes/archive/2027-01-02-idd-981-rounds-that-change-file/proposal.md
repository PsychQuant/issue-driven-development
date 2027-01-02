**GitHub-side tracker**: #981

## Problem

verify 的修正輪繞圈時，#782 的偵測與做法有三個缺口（#981 的第 1 到 3 點）：

- 有問題的檔案中間改名，或換成另一個檔重寫，同一類缺陷連續三輪出現也判不出來。
- 判定繞圈之後，第一步就是把那一類缺陷寫成性質，沒有人問規則本身該不該換，特例全部留下來。
- 修正輪替 reviewer 舉的特例各加一個規格情境，下一輪的 reviewer 再檢查那個情境的邊界。

## Root Cause

- `verifyhistory.py` 的 `convergence` 把路徑與類別合成一個值來比對，路徑不同就是另一個地方。
- `references/fix-rounds.md`、`next` 的原因與兩份 SKILL.md 都從「寫成一條性質」開始。
- 〈修正時〉的五點沒有說情境要有來源。

## Proposed Solution

- 同一類缺陷連續三輪，而且每一輪的位置都接得上前一輪的，就是繞圈。接得上只有三種：同一個檔案；位置在中間那次修正寫的行上；前一輪的檔案到後一輪已經不在。三種都從 git 讀。
- 類別的名稱寫壞掉的那一條規則，不寫主題；同一條規則又壞掉時才沿用。
- 繞圈時第一步先看規則本身，答案是換掉、保留、不是同一條規則三者之一，寫在那一輪 plan 的 `**Rule**:` 行。換掉規則時刪掉特例的程式、情境與測試；有人要求過的情境，問過人才刪。
- 修正輪新增情境之前，先說出是誰要的。

## Non-Goals

- #981 的第 4 點（只剩文字的一輪由一席審）不在這裡：它會改變什麼可以不經過人就合併，要由維護者決定。
- 不改 `next` 什麼時候停下、什麼時候合併。
- 不判斷兩個缺陷是不是同一條規則：程式只比對名稱。名稱太寬、位置又接得上時仍會判成繞圈，由修正的第一步分辨。
- 沒有程式讀 `**Rule**:` 那一行。

## Success Criteria

- #981 的例子（第 1、2 輪在 Python 檔，第 3 輪改寫成 Swift 檔）在第 3 輪回 `going round`，原因寫出兩個檔。
- 三個不相關的缺陷共用一個寬的名稱、各在修正沒有寫過的行上、檔案都還在時，仍是 `no loop seen`。
- `next` 的原因先問規則，再寫要求與檢查。

## Impact

- Affected specs: `idd-verify`, `idd-pr-hitl-modes`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/verifyhistory.py, plugins/issue-driven-dev/scripts/lib/stopmode.py, plugins/issue-driven-dev/references/fix-rounds.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/CHANGELOG.md
