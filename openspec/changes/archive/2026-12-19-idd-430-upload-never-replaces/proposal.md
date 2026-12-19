**GitHub-side tracker**: #430

## Why

PR #829 的審查在 `scripts/attach-upload.py` 找到三處：列出 release 既有檔案失敗時當成沒有檔案，又帶 `--clobber` 上傳，可能蓋掉別人的附件；沒有 `--desc` 時用檔案原本的名稱當公開的名稱；重送 issue 正文時帶不了使用者已確認的 email 地址，`enforce` 的 issue 會被拒而留不下附件紀錄。

## What Changes

- 列表讀不到就停（exit 1，印出 gh 的原因），不再上傳任何檔案。
- 上傳不帶 `--clobber`；名稱在列表之後被占用時重讀列表、換名字，最多五次。
- 沒有 `--desc` 時用 `attachment_<index>`，不用檔案原本的名稱。
- 新旗標 `--email-attested`，原樣轉給 `gh-egress.sh`；`idd-issue` Step 4 有值時帶上。

## Non-Goals

- 連結固定寫 `github.com`、`GH_HOST` 指向別台時不對：另開 issue。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 「attach-upload.py decides before it publishes」的文字與 Example。

## Impact

- Affected specs: `issue-attachments`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
