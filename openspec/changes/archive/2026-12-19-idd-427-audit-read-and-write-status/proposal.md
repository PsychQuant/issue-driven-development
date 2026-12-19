**GitHub-side tracker**: #427

## Why

PR #829 的審查：`idd-diagnose` 的 Vagueness audit 區塊最後一個指令是 `rm -f`，wrapper 拒絕時整個區塊仍以 0 結束；`idd-all-chain` 把空的正文當成讀取失敗，只有標題的 issue 因此沒有稽核紀錄，而且印出的那一行不是 Phase 4 要列的字樣。

## What Changes

- `idd-diagnose`：保留 wrapper 的結束碼，清掉暫存檔後以它結束並印一行。
- `idd-all-chain`：看 `gh issue view` 的結束碼，不看正文是不是空的；讀不到時印 Phase 4 會列的那一行。

## Non-Goals

- `idd-close` 兩處與 `idd-all-chain` 的寫入失敗時各自印一行後繼續，是既定行為，不改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: 「The plan, clarify, residue and chain-audit writes go through the wrapper」的文字與 Example。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
