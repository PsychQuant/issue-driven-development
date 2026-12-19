**GitHub-side tracker**: #767

## Why

#753 封存前的規格核對列出四處測試與文字上的缺口。查證之後：

1. Example 與測試的兩處出入，在 #753 合併的版本裡已經一致（`identifiers continue after the highest one` 兩筆都是 `filed`；舊留言的測試有不帶前綴的 `Skipped:` 與帶前綴的 `- Filed:`）。
2. Step 5b「這一輪沒有 Follow-up 時，有對照表或可匯入舊留言的 issue 仍要重寫，兩者都沒有的不貼留言」沒有文字檢查。
3. external-writes 收集器旁的註解已經寫成落在對照表留言。
4. PR mode 與 cluster 會貼一則 master 與數則 pointer，每一則的網址都帶 `#issuecomment-`。Step 5b 只寫「Step 4 貼出這一輪報告時印出的網址」，沒有說用哪一則。同一輪重跑時若換了一則，同一份報告會被記成兩輪。

## What Changes

- Step 5b 寫明：有 master 與 pointer 時，`--report-id` 用 master 那一則的數字，每一張被驗證的 issue 的對照表都用同一個，不用 pointer 的。
- 第 2 項與第 4 項各加文字檢查與一個 Example。

## Non-Goals

- 第 1、3 項不必改，Implementation Complete 裡附證據。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `verify-followup-ledger`: 「A round is identified by its verify report」補一句；兩條 requirement 各加一個 Example。

## Impact

- Affected specs: `verify-followup-ledger`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`（Step 5b 的一句）
  - Modified: `plugins/issue-driven-dev/scripts/tests/followup-ledger/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
