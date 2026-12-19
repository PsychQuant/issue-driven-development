**GitHub-side tracker**: #355

## Why

PR #829 的審查：`git@<host>` 後面只要有冒號就當成 scp 形式的 remote，`Contact git@<公司網域>: escalation` 這種句子裡的信箱會通過。

## What Changes

- 冒號後要緊接路徑的第一個字元，才算 remote。

## Non-Goals

- 不改其他不算的地址；雲端 session 的行為不變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-identifier-net`: 「The wrapper checks titles and bodies for email addresses and Message-ID headers」的文字與 Example。

## Impact

- Affected specs: `gh-egress-identifier-net`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/lib/egress_body.py`
  - Modified: `plugins/issue-driven-dev/rules/privacy-scrubbing.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
