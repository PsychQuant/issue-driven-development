**GitHub-side tracker**: #833

## Why

`idd-diagnose` Step 3.4 讀回剛貼出的 Diagnosis 留言、接上 audit、再整則寫回。讀取失敗時沒有檢查結束碼，寫回去的只剩 audit，整份 Diagnosis 被蓋掉。核對其他「讀回、接上、整則寫回」的區塊，`idd-issue` 有三處同類：`--parent` handler、Step 4.6 的 placeholder（`CURRENT_BODY` 從來沒有讀）、`--blocked-by` handler 的 `ORIGINAL_BODY` 遺失時。

## What Changes

- `idd-diagnose` 的 audit 區塊看 `gh api` 的結束碼；讀不到就不寫，印一行原因，結束碼 1。
- `idd-issue` 的 `--parent` handler 讀不到 parent 正文時不寫，結束碼 1；Step 4.6 先讀正文，讀不到時不寫、印一行、照常往下；`--blocked-by` handler 在 `ORIGINAL_BODY` 是空的時候不寫，結束碼 1。
- `rules/append-vs-modify.md` §3 寫明共同規則，`references/ic-r011-checkpoint.md` 的 audit PATCH 指過去。

## Non-Goals

- `idd-close` 的 `patch_closing_comment_append`、`idd-all-chain` 的 audit、`idd-update` Step 5、`idd-clarify` Step 3、`attach-upload.py`、`followup-ledger.py`：核對過，已經有這個檢查。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: 新增一條 requirement。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/append-vs-modify.md`
  - Modified: `plugins/issue-driven-dev/references/ic-r011-checkpoint.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/blocked-by-handler/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
