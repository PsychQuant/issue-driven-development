**GitHub-side tracker**: #616

## Why

每輪修正新加的停下條件，下一輪都因為「規格沒寫到」被判 HIGH，修正輪不收斂。

## What Changes

- 只讓程式更早停下、不改變正常輸出的改動，規格沒寫到時是 MEDIUM，建議的修法是一條總括的要求。
- 其他規格沒寫到的行為改動仍是 HIGH；宣告 no behaviour change 的也是。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: 見 spec delta。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/reviewrules.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/rounds.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
