**GitHub-side tracker**: #842

## Why

一張 issue 的 clone 會沿用，上一次停下的 run 把它留在 `idd/<N>-…` 上。branch setup 只接受預設 branch，所以再跑一次同一張 issue 就停在這裡，而既有工作的檢查明明已經指出要接著那條 branch 做。主資料夾也一樣。

## What Changes

- 目前的 branch 就是這張 issue 的 branch、而且工作樹乾淨時，branch setup 自己回到預設 branch 再往下，不停。

## Non-Goals

- 在別的 branch 上時照舊停下：那是使用者或別張 issue 的位置。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-pr-hitl-modes`: 見 delta。

## Impact

- Affected specs: `idd-pr-hitl-modes`
- Affected code:
- Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
