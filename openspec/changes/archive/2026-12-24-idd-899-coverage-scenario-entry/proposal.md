**GitHub-side tracker**: #899

## Problem

每個 Example 都有 `spectra-scenario:` 標記時，`spectra coverage` 仍把每個 Scenario 本身列成一筆 `missing`，`spec-change.py links` 則回 `ok`。契約沒有說明，每個 change 收尾都要自己查一次才知道沒有漏測試。

## Root Cause

- `links` 只要求 Example 有標記；`spectra coverage` 另外把 Scenario 本身算成一筆，那一筆的 `example` 是 `null`。
- `references/spec-wrapper.md` 只說明了舊標記 `spec-example:` 讀不到的情況（#795）。

## Proposed Solution

- 契約第 3 步寫明怎麼用 `example` 欄位分辨兩種 `missing`，並以連結檢查為準；第 5 步跑 `spectra-verify` 的地方指到那一段。

## Non-Goals

- 不要求在 Scenario 那一層多寫一行標記。
- 不改 `spec-change.py`。

## Success Criteria

- 契約寫明 `example` 是 `null` 的一筆是預期的，有名字的一筆要看連結檢查。

## Impact

- Affected specs: `spec-on-every-issue`
- Affected code:
  - Modified: plugins/issue-driven-dev/references/spec-wrapper.md, plugins/issue-driven-dev/scripts/tests/spec-wrapper-contract/test.sh, plugins/issue-driven-dev/CHANGELOG.md
