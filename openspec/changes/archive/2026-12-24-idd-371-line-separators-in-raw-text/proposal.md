**GitHub-side tracker**: #371

## Problem

gate 印出別人寫的原文時，只刪 C0 控制字元與 DEL。原文裡的 U+2028、U+2029 或 U+0085 對 `sed` 不是換行，對 Python 的 `splitlines()` 與部分顯示程式是。這種讀者會看到第 0 欄的 `gate #77:` 行、提早結束的 `>>>raw`，以及區塊外的文字。`idd-list` Step 5 又把原文直接接在建議下一步後面，看不出原文從哪裡到哪裡。

## Root Cause

- 「只有第 0 欄的 `gate #N:` 行是判定」只在以 LF 換行時成立，`_idd_scrub` 沒有處理 C0 以外的三個換行字元。
- Step 5 沒有規定原文要加引號。

## Proposed Solution

- `_idd_scrub` 把這三個字元換成看得見的 `␤`，比對的是完整的 UTF-8 位元組序列。
- `idd-list` Step 5 的列裡，原文一律放在雙引號裡，值裡的 `"` 與 `\` 前面加 `\`。

## Non-Goals

- 不處理雙向控制字元、零寬字元與其他 8-bit C1 控制字元。
- 不改 `### Blocking` 與 `### Complexity` 的讀法，也不改 `--parked` 的輸出。

## Success Criteria

- 帶這三個字元的原文經過 `idd-list` 的 gate block 之後，在 `splitlines()` 下第 0 欄只有清單裡的 issue 的判定行。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/actionability.sh, plugins/issue-driven-dev/skills/idd-list/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/idd-list-groups/test.sh, plugins/issue-driven-dev/CHANGELOG.md
