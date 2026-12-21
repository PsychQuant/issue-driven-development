**GitHub-side tracker**: #343

## Why

Clarity Surface 的 Type 與 Status 由模型照模板寫，寫入前沒有檢查。表外的值（粗體、中文後綴、自創的 type、`open`）寫進正文之後，之後的 `--status` 與 `/idd-diagnose` 的 gate 就讀不懂自己的產出。讀的那一端已在 #322、#710 修過，寫的這一端還沒有。

## What Changes

- `clarity-gate.py --check-block`：新的區塊每一列的 Type 與 Status 都要在固定清單裡，不合就列出來，`idd-clarify` 改好才寫入。
- 不替模型改寫值（不 normalize）：猜它的意思可能猜錯，列出來讓它照著改。
- `--status` 找列時去掉 CR；`idd-all` 最後報告的區塊切割停在下一個標題。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-clarify`

## Impact

- Affected specs: `idd-clarify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/clarity-gate.py`, `plugins/issue-driven-dev/skills/idd-clarify/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/scripts/tests/clarity-block-and-row/test.sh`
