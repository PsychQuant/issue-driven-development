**GitHub-side tracker**: #918

## Problem

PR 合併之後，issue 還要有人再跑一次 `/idd-close`、回答幾個問題才會關。在沒有人在場的雲端 session 裡，它一開始就拒絕，不管工作是不是已經做完。

## Root Cause

- 雲端的兩支程式只看「有沒有人在場」，不看這張 issue 能不能關。
- 結案前該看的事散在十幾個步驟裡，有些只警告、有些要問人，沒有一個地方能說「全部都成立」。

## Proposed Solution

- 12 項條件寫成一支只讀的程式 `scripts/close-conditions.py`，逐項回答；讀不到就是不成立。
- 全部成立：貼出 closing summary 並關閉，不再問人。原本要問人的事只列出來。
- 有一項不成立：不貼、不關，說出是哪一項，問一次就結束。使用者說繼續，就照原本的流程走；第 3、6、8 項在貼出之前仍由程式擋下。
- 雲端的程式改用這支檢查，貼出之前連同 summary 的文字再看一次。`security` hold 照舊擋下。

## Non-Goals

- `/idd-all` 在雲端自己合併與結案：#994。第 2 項認得的合併寫成一張清單，之後可以加。
- `ORCHESTRATED BY /idd-all` 的預設與 `--retroactive` 不改。
- 不判斷按下合併的是人，還是用同一個帳號的 session；GitHub 沒有這個資訊。

## Success Criteria

- 12 項都成立的 issue，沒有人在場也會關。
- 每一項各有一個只差那一項的 fixture，都不貼、不關，並說出是哪一項。

## Impact

- Affected specs: `idd-close-conditions` (new), `cloud-session-runtime`, `idd-pr-hitl-modes`, `idd-ic-r011-checkpoint`, `idd-close-retroactive`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/close-conditions.py
  - Modified: plugins/issue-driven-dev/scripts/cloud-close-prep.sh, plugins/issue-driven-dev/scripts/close-final-state.py, plugins/issue-driven-dev/scripts/lib/cloud-gh.sh, plugins/issue-driven-dev/scripts/lib/cloud-gh-rest.sh, plugins/issue-driven-dev/skills/idd-close/SKILL.md, docs/skill-dimensions.md, docs/commands.md
