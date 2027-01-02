**GitHub-side tracker**: #781

## Problem

全部 `SKILL.md` 從 2026-11-02 的 905 KB 長到現在的 1.4 MB，每次執行 skill 都要先讀完整份。2026-12-18 決定：新規則的機械部分寫進 script，說明寫進 `references/`，一張 issue 讓一份 `SKILL.md` 增加超過 1 KB 時要說明。沒有程式檢查這一條，之後又長了 209 KB。

`idd-close` 是第二大的，192 KB。其中 27 KB 是 Step 6.5 的 bash（判斷 repo 怎麼發布、改寫結案留言），同一批函式在 `references/distribution-detection.md` 又寫了一份；另有一大段是 `--retroactive` 各條規定的由來。

## Root Cause

- Step 6.5 的程式寫在 markdown 裡，測試要先把它剪出來才能執行，兩份複本靠測試比對。
- 規定與規定的理由寫在一起，理由只增不減。
- 沒有任何檢查會在檔案變大時失敗。

## Proposed Solution

- 新增 `scripts/distribution-sync.py`：`detect` 印出發布型態、候選、結案留言要寫的文字與要給人選的選項；`record` 把結果附加到結案留言，經過 `gh-egress.sh`。
- `idd-close` Step 6.5 只留順序、遠端 CI 的檢查、問人的三個選項與失敗時怎麼辦；reference 不再放第二份程式。
- `--retroactive` 的判準定義、理由與歷史移到 `references/close-retroactive.md`。每一步做什麼的表、要跑的指令、三件必做的事與誠實規則留在 `SKILL.md`。
- 新增 `skill-size` 檢查：瘦身過的 `SKILL.md` 有大小上限，調高上限的那一列要重寫理由。這一批只有 `idd-close`。

## Non-Goals

- 其他 skill 不在這一批；`idd-all` 等開著的 PR 合併之後再做。issue 保持開著。
- 不改 Step 6.5 問什麼、判斷什麼、寫什麼，也不改 `--retroactive` 的任何規定。
- 不改 `allowed-tools`（#341 的決定）。

## Success Criteria

- 同一批 repository，舊的 bash 與新的 script 得到相同的型態、候選，並送出相同的留言。
- `idd-close/SKILL.md` 變小，而且超過上限時有一個 suite 會失敗。
- 從 `SKILL.md` 拿掉的每一段說明，在 reference 裡找得到。

## Impact

- Affected specs: `distribution-detection`, `skill-size`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/distribution-sync.py, plugins/issue-driven-dev/references/close-retroactive.md, plugins/issue-driven-dev/scripts/tests/distribution-sync/test.sh, plugins/issue-driven-dev/scripts/tests/distribution-sync/before-781/detection.sh, plugins/issue-driven-dev/scripts/tests/distribution-sync/before-781/after-the-question.sh, plugins/issue-driven-dev/scripts/tests/skill-size/test.sh, plugins/issue-driven-dev/scripts/tests/skill-size/check.py, plugins/issue-driven-dev/scripts/tests/skill-size/limits.tsv
  - Modified: plugins/issue-driven-dev/skills/idd-close/SKILL.md, plugins/issue-driven-dev/references/distribution-detection.md, plugins/issue-driven-dev/scripts/marketplace-members.py, plugins/issue-driven-dev/scripts/tests/distribution-detection/test.sh, plugins/issue-driven-dev/scripts/tests/marketplace-members/test.sh, plugins/issue-driven-dev/scripts/tests/close-cloud/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/CHANGELOG.md
