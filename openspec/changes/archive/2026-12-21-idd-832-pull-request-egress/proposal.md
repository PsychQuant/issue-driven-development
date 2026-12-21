**GitHub-side tracker**: #832

## Why

`scripts/gh-egress.sh` 只有 issue 與 comment 的動作。skill 裡建立或改寫 pull request 的寫入直接呼叫 `gh`（`idd-implement`、`idd-all-chain` 的 `gh pr create`，`idd-all` Phase 5 的 `gh api repos/…/pulls` POST 與 PATCH，`references/pr-flow.md` 的範例）。雲端 session 有 `scripts/publish-gate.sh` 檢查 PR 的標題與正文；本機 session 沒有對應的機械檢查，只靠模型自審。`scripts/egress-callsites.py` 因為 wrapper 沒有對應的動作，把對 pull request 的寫入列為不算。

## What Changes

- `gh-egress.sh` 加兩個動作：`pr-create`（開 PR）與 `pr-edit`（改標題、正文）。它們送出的文字過 issue 寫入的每一道檢查：attestation、家目錄路徑、`~/.claude.json` 內容、mention、空正文、email，雲端 session 另有 privacy line 與 hold。結束碼沿用：10 以上是 wrapper 拒絕，10 以下是 gh 失敗。
- `--base`、`--head` 不算進 `--shown` 的 digest：digest 是標題加正文，與 `publish-gate.sh` 算的相同，使用者核准一次，兩邊都認。
- skill 與 reference 裡建立或改寫 PR 的呼叫全部改走 wrapper（`idd-implement` Step 5.5、`idd-all-chain` Phase 3、`references/pr-flow.md`、`idd-all` Phase 5）。`idd-all` Phase 5 在同一個 block 裡解析隱私等級，PR 沒開成時寫明是 wrapper 拒絕還是 gh 失敗。
- rest run 的 PR 由 `close-stage.py push` 自己開；呼叫它之前先對標題與正文跑 `gh-egress.sh check`，被拒就只推 branch、不開也不改 PR。
- `egress-callsites.py` 的清單加三項：`gh pr create`、帶標題或正文旗標的 `gh pr edit`、對 `/pulls` 帶 `body=`、`title=` 或 `--input` 的 `gh api`。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`, `plugins/issue-driven-dev/scripts/lib/gh_egress_rest.py`, `plugins/issue-driven-dev/scripts/egress-callsites.py`, `plugins/issue-driven-dev/skills/idd-all/SKILL.md`, `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`, `plugins/issue-driven-dev/skills/idd-implement/SKILL.md`, `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`, `plugins/issue-driven-dev/references/pr-flow.md`, `plugins/issue-driven-dev/references/chain-flow.md`, `plugins/issue-driven-dev/references/claude-code-remote-tools.md`, `plugins/issue-driven-dev/rules/privacy-scrubbing.md`, `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh`, `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`, `plugins/issue-driven-dev/CHANGELOG.md`
