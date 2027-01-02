**GitHub-side tracker**: #417

## Problem

- 一輪 verify 跑到一半中斷時，引擎的席次已經做的事全部不見，只能整輪重跑。
- 引擎開始後才失敗時，沒有寫要做什麼。
- parallel-ai-agents 2.26.0 起預設就存檔。`/idd-verify` 沒有指定位置，所以每一輪都把整份 issue 正文永久留在 `~/.cache/pai-ensemble/`，不隨這一輪刪掉。

## Root Cause

- 呼叫引擎時沒有帶 `checkpointDir`。
- 附件清單與 Devil's Advocate 的那一段只在 shell 變數裡。新一輪的資料又帶隨機標記，所以就算有紀錄，也沒有辦法用一樣的輸入接著做。
- 沒有步驟去找上一次留下的一輪，也沒有辦法確定它的輸入和這一次相同。

## Proposed Solution

- 引擎是 2.26.0 以上時帶 `checkpointDir`，位置在這一輪的目錄。較舊的引擎照跑，印一行說明。
- 引擎的兩個輸入寫成這一輪的檔案。
- `verify-round.py partial`：在 terminal 列出部分結果；加 `--stopped` 時記下這個 run 已經結束。
- `verify-round.py resumable`：找同一張 issue、輸入全部相同、沒有在跑的一輪並接走它；沒有就說明原因。
- 引擎開始後沒有跑完時，只列出部分結果、切回原來的 branch，以 `Verify stopped: workflow engine …` 結束。

## Non-Goals

- 不自動重試，也不自動改走 manual fan-out：那要多付一整輪。
- 不改引擎：已經做完的席次重做，是引擎的規則。
- 不刪以前留在 `~/.cache/pai-ensemble/` 的紀錄，那裡可能有別的工具的結果。
- 不使用引擎寫的 `args.json`：席次寫得到它，而且早一點中斷時還沒有。

## Success Criteria

- 一輪結束後，引擎存下的東西隨這一輪刪掉。
- 輸入有一項不同就從頭跑，並說出是哪一項。
- 引擎沒有跑完時，沒有報告、沒有 tag，`/idd-all` 停下。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/lib/enginerecords.py, plugins/issue-driven-dev/scripts/tests/verify-round/checkpoint.sh
  - Modified: plugins/issue-driven-dev/scripts/verify-round.py, plugins/issue-driven-dev/skills/idd-verify/SKILL.md, plugins/issue-driven-dev/skills/idd-all/SKILL.md, plugins/issue-driven-dev/references/verify-round.md, plugins/issue-driven-dev/README.md, plugins/issue-driven-dev/scripts/tests/verify-round/test.sh, plugins/issue-driven-dev/scripts/tests/idd-all-phase4-count/test.sh, plugins/issue-driven-dev/CHANGELOG.md
