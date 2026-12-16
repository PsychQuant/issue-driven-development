**GitHub-side tracker**: #776

## Problem

`docs/idd-online/SKILL.md`（`/idd-all` 的雲端版）的 verify 比原版弱：修正迴圈最多 2 輪、只修 Blocking，In-scope fix 的列留著不修；reviewer 沒交出結果時沒有補救；原版 Codex 的那一席整個空著；reviewer 拿不到 external-writes 與規格區塊。另外它寫著雲端沒有 Spectra，行為會變的 issue 只能停下或把規格欠著。

## Root Cause

雲端版當初固定對應 `--review`，那個模式的修正迴圈本來就只修 Blocking、以兩輪為限；Codex 與 Spectra 在雲端裝不了，文字就寫成「沒有」。原版後來有了 `exhaustive-all` 這個 stop mode（`scripts/lib/stopmode.py`），Spectra 也有了 npm 上的命令列版 `@kaochenlong/spxa`，雲端版沒有跟上。

## Proposed Solution

- 修正迴圈照原版的 `exhaustive-all`：每一輪貼報告、過 `verify-gate.py`，把結果記在本機的 run-state 檔，由 `stopmode.decide` 回答 fix 或 stop。fix 時 Blocking 與 In-scope fix 的列都修（LOW 也修），整輪重跑；不限輪數。仍然不合併。
- stop 之後，只有沒留下 Blocking、覆蓋率完整、gate 讀得出來時才 push、開 PR；否則留著 branch。
- 第六席改成盲驗 Agent：只拿 issue、diff 與兩個區塊，用和主 session 不同的模型；不能指定模型時不派並寫明。
- reviewer 沒交出結果時重派一次，再不行才代審並寫 `### Process Gaps`。
- 行為會變而 `spectra` 不在時，問使用者一次能不能裝 `@kaochenlong/spxa`；他同意就在這裡照 spec-wrapper 寫規格，規格的 commit 跟著 PR 推上去。

## Non-Goals

- 不改 plugin 的 skill 與 script（`close-stage.py` 的 `gate` 改走 REST 是 #416）。
- 不自動開 follow-up issue，不合併，不關 issue。
- Spectra tier 的 issue 仍然停在 diagnosed。

## Success Criteria

- suite idd-online-doc 通過：它把 skill 檔裡的判定指令取出來，對真的 `verify-gate.py` 讀過的報告執行，答案與規格的表一致。
- `bash plugins/issue-driven-dev/scripts/run-all-tests.sh` 的結果與 main 相同（除了這個 suite 多出的檢查）。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-online`: 修正迴圈的範圍與停止條件、每一輪的六席與補救、在雲端寫規格；貼出的順序改成 Implementation Complete 在第 1 輪之前、報告每一輪都貼。

## Impact

- Affected specs: idd-online
- Affected code:
  - Modified: docs/idd-online/SKILL.md
  - Modified: plugins/issue-driven-dev/scripts/tests/idd-online-doc/test.sh
  - Modified: plugins/issue-driven-dev/CHANGELOG.md
  - Modified: docs/commands.md
