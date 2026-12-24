**GitHub-side tracker**: #336

## Problem

actionability gate 讀 `### Blocking` 來判斷 issue 有沒有外部阻擋，而寫這一節的 `/idd-update` 沒有契約：「沒有阻擋」在舊正文裡有 35 種以上的寫法。讀取端為了猜它們，兩輪各長出新的漏洞。

## Root Cause

- 樣板 `- {blocker 1, or "(none)"}` 沒有說說明寫在哪裡，也沒有東西檢查。
- 讀取端只能照開頭的字猜。

## Proposed Solution

- 依 2026-12-17 的決定選寫入端契約：沒有阻擋時只寫一行 `- (none)`，說明移到下一行，不用清單記號。
- `/idd-update` 送出正文之前用 gate 的 helper 檢查，不符就不送。
- 讀取端一行不改；`references/actionability-gate.md` 記下決定與被否決的做法。

## Non-Goals

- 不改讀取端的規則、語系與已列出的結構差異。所以正文裡的 `- (none — …)` 這類值仍然讀成沒有阻擋；決定裡「凡不是單純 `- (none)` 的內容一律當阻擋項」只在寫入端執行。放到讀取端會擋下凍結語料裡 48 列「沒有阻擋」中的 31 列，而現在的 open issue 沒有一張是這種寫法。
- 不去改現有的正文：下一次 `/idd-update` 寫入時換成新寫法。

## Success Criteria

- 其他寫法的「沒有阻擋」送不出去，`- (none)` 加下一行說明送得出去，兩者讀起來都是沒有阻擋。
- 凍結語料 55 列的判定不變。

## Impact

- Affected specs: `actionability-gate`
- Affected code:
  - Modified: plugins/issue-driven-dev/scripts/lib/actionability.sh, plugins/issue-driven-dev/skills/idd-update/SKILL.md, plugins/issue-driven-dev/references/actionability-gate.md, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/idd-update-splice/test.sh, plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh, plugins/issue-driven-dev/CHANGELOG.md
