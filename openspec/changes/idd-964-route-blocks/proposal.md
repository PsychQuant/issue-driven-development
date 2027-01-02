**GitHub-side tracker**: #964

## Problem

三個呼叫 `idd-route` 的區塊照原文執行都不能用：

- `/idd-route:backfill` 傳了 v0.3.0 沒有的 `--gh-token`，每次都以 64 結束，什麼都沒有回填。
- `idd-diagnose` Step 3.7 讀沒有人設的 `$COMPLEXITY`，執行檔因此以 64 結束；訊息與結束碼都收在變數裡、沒有印，看起來像沒有推薦。
- `/idd-route:stats` 與 `/idd-route:backfill` 讀沒有人設的 `$REPO_PATH`，`stats` 因此讀不存在的檔案並以 0 結束，誤報沒有資料。

回填的說明也與 v0.3.0 不符：執行檔不讀 Diagnosis，Complexity、round trips 與 outcome 都是固定值。

## Root Cause

- 區塊沒有帶自己的值。每次 Bash 呼叫都是新的 shell，別的區塊設的變數讀不到。
- 沒有測試照原文執行這三個區塊；`route-candidates` 的 suite 從環境變數給了 Complexity，所以測不到。

## Proposed Solution

- 三個區塊把要填的值寫在開頭並檢查；沒填或形狀不對就不呼叫執行檔，印一行指出是哪個值。
- 回填只傳 v0.3.0 宣告的選項；先試算，使用者看過筆數、同意之後才寫入。
- Step 3.7 直接印出推薦的 JSON 與結束碼。
- 說明改成 v0.3.0 實際的行為，包括留言超過 64 KB 時它不會結束。
- 新的 suite 在空的環境照原文執行這些區塊，替身只接受 v0.3.0 宣告的選項；`plugin.json` 換了版本就失敗，提醒重新核對。

## Non-Goals

- 不改 `PsychQuant/idd-route-swift`，也不改 `plugin.json` 釘住的版本。停住的缺陷要在那個 repo 修。
- 不在 `block-values.py` 新增種類：`idd-route` 沒有帶這支程式。
- 不處理關閉 routing 的設定沒有任何程式讀的問題。

## Success Criteria

- 三個區塊照原文執行（只填開頭的值）就能用，結果看得到。

## Impact

- Affected specs: `idd-route-calls`（新）、`actionability-gate`
- Affected code:
  - New: plugins/issue-driven-dev/scripts/tests/idd-route-blocks/test.sh
  - Modified: plugins/idd-route/skills/idd-route-backfill/SKILL.md, plugins/idd-route/skills/idd-route-stats/SKILL.md, plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md, plugins/issue-driven-dev/references/agent-routing.md, docs/commands.md, plugins/issue-driven-dev/scripts/tests/route-candidates/test.sh, plugins/issue-driven-dev/scripts/tests/actionability-gate/test.sh, plugins/issue-driven-dev/scripts/tests/cross-block-vars/limits.tsv, plugins/issue-driven-dev/CHANGELOG.md, plugins/idd-route/CHANGELOG.md
