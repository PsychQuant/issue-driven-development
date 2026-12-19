**GitHub-side tracker**: #483

## Why

PR #829 的審查：掃描認 `gh api` 的 `body=` 欄位時，要求 `--field`、`--raw-field` 後面是空白，`--raw-field='body=…'` 這種等號寫法會漏掉。

## What Changes

- `body=` 欄位認 gh 接受的每一種寫法：旗標後接空白或等號，`-f`、`-F` 也可以直接相連。

## Non-Goals

- 不改算與不算的封閉列舉。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: 「No code block sends an issue body or a comment around the wrapper」的文字與 Example。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/egress-callsites.py`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
