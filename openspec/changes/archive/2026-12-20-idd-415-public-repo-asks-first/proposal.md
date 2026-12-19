**GitHub-side tracker**: #415

## Why

`/idd-comment` 在公開 repo 上預設不上傳附件，`/idd-issue` 卻照樣上傳。公開上傳收不回來，同一份檔案不該因為用哪個指令記錄而有不同去處（維護者 2026-12-19 的決定）。

## What Changes

- `/idd-issue` Step 4 改帶 `--public-policy skip`：公開 repo（或讀不到是否公開）上先不上傳，清單寫進 issue 正文。
- 互動時問一次，回答要上傳才帶 `--public-policy upload`；使用者已經明說要上傳就照做、不再問；無人值守時不問、不上傳、不停下。使用者自己貼的截圖也照同一條。
- `scripts/attach-upload.py` 新增 `--check`：不寫任何東西，回答這一次呼叫會怎樣、有什麼要問人。
- Step 1 的鐵律、Step 4 的說明、`rules/process-attachments.md`、`docs/commands.md` 照改。

## Non-Goals

- 沒上傳的檔案另存到別處：併入 #420。
- `/idd-comment` 的行為不變，公開 repo 上仍然不問。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `issue-attachments`: 兩條 requirement。
- `idd-issue-multi-finding-source`: 附件那一條的例外從一個變兩個。

## Impact

- Affected specs: `issue-attachments`, `idd-issue-multi-finding-source`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/attach-upload.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/rules/process-attachments.md`
  - Modified: `docs/commands.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/attachment-retention/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
