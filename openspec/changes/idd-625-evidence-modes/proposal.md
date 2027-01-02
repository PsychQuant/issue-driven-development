**GitHub-side tracker**: #625

## Why

IDD 對 issue 與 Diagnosis 的要求是「說得通」：陳述可以沒有來源，reviewer 也不會去打開來源。研究工作與要發表的文字需要更嚴的規則：每一句事實陳述後面都有一個讀者打得開的來源。兩種需要都合理，所以要能選，而且預設不能變。

## What Changes

- 新增設定 `evidence_mode`，值是 `credible`（預設）或 `sourced`。照順序看旗標 `--evidence`、標籤 `evidence:sourced`、設定檔，第一個有寫的算數。別的值一律拒絕，並說出兩個合法的值。
- `sourced` 時，`idd-issue` 與 `idd-diagnose` 在指定的段落替每一句事實陳述附上來源；沒有來源的寫進 issue 正文的表格 `### Unsourced claims`。來源只有五種，寫法固定。
- `idd-verify` 多一份只給一席 reviewer 的規則：打開每一個來源，對不上就是 Blocking。
- `idd-close` 在表格還有一列沒有結清時拒絕結案。`/idd-all` 先合併才結案，所以 `close-stage.py` 在合併之前做同一項檢查。
- `/idd-all` 把旗標傳給它呼叫的每一個 skill。
- 判斷寫在新的 `scripts/evidence.py` 與 `scripts/lib/evidencemode.py`，說明只寫在新的 `references/evidence-modes.md`。

## Non-Goals

- 沒有選這個模式的 issue，行為與程式的輸出都不變。
- 不檢查 issue 帶來的改動本身、PR 內文與 Closing Summary。
- 不由程式判斷「這段文字支不支持那句話」：那是 reviewer 的判斷。
- 不上傳文件或網頁的副本，不論 `attachments_mode` 是什麼。
- `/idd-all-chain` 與 `/idd-issue last` 不收這個旗標；標籤與設定照樣算數。

## Capabilities

### New Capabilities

- `evidence-modes`: 模式從哪裡來、哪五種來源算數、沒有來源的陳述放在哪裡、哪一步檢查什麼

### Modified Capabilities

- `idd-verify`: 要求來源的 issue 多一份規則，只進 `requirements` 那一席的 prompt
- `idd-pr-hitl-modes`: 合併前的檢查多一項；Diagnosis 的摘要不算 `### Unsourced claims` 的表格
- `idd-issue-labels`: `evidence:sourced` 是唯一一個由 IDD 建立的標籤
- `idd-all-rest`: `--evidence` 是認得的旗標

## Impact

- Affected specs: `evidence-modes`（新增）、`idd-verify`、`idd-pr-hitl-modes`、`idd-issue-labels`、`idd-all-rest`
- Affected code:
  - New:
    - plugins/issue-driven-dev/references/evidence-modes.md
    - plugins/issue-driven-dev/scripts/evidence.py
    - plugins/issue-driven-dev/scripts/lib/evidencemode.py
    - plugins/issue-driven-dev/scripts/tests/evidence/test.sh
    - plugins/issue-driven-dev/scripts/tests/evidence/by_chance.py
  - Modified:
    - plugins/issue-driven-dev/scripts/close-stage.py
    - plugins/issue-driven-dev/scripts/diagnosis-resume.py
    - plugins/issue-driven-dev/scripts/rest-queue.py
    - plugins/issue-driven-dev/scripts/verify-round.py
    - plugins/issue-driven-dev/scripts/lib/reviewrules.py
    - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
    - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
    - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
    - plugins/issue-driven-dev/skills/idd-close/SKILL.md
    - plugins/issue-driven-dev/skills/idd-all/SKILL.md
    - plugins/issue-driven-dev/skills/idd-config/SKILL.md
    - plugins/issue-driven-dev/references/config-protocol.md
    - plugins/issue-driven-dev/references/usecase-routing.md
    - plugins/issue-driven-dev/references/verify-profiles.md
    - plugins/issue-driven-dev/references/verify-round.md
    - plugins/issue-driven-dev/README.md
    - plugins/issue-driven-dev/CHANGELOG.md
    - docs/commands.md
  - Removed: (none)
