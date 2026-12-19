**GitHub-side tracker**: #483

## Why

PR #694 把 IC_R011 的 follow-up 建立指令接上 `gh-egress.sh`，issue 的第二個範圍（其他文件裡直接呼叫 `gh` 的寫入）沒有做。逐檔人工盤點會漏也會漂移：#427 的四處就是清單式測試看不到清單以外的檔。另外，無人值守時遇到要先問人才能送出的貼文，結果沒有定義。維護者 2026-12-17 的決定：加一個掃描測試，抓到的逐一改走 wrapper；無人值守時那一則不送出，最終報告列一行，run 照常往下走。

## What Changes

- 新增 `scripts/egress-callsites.py`：讀所有 skill、reference、rule 的程式區塊，列出沒有經過 `gh-egress.sh` 的、帶正文的寫入。算的與不算的各是封閉列舉。rollout suite 要求它對出貨的檔案回 0。
- 掃描抓到、#427 以外的呼叫處改走 wrapper：`idd-verify` PR mode 的 master comment、`references/external-agent-delegation.md` 的 master 與 pointer comment、`idd-close` 的 closing comment 補寫、`idd-diagnose` 的 Vagueness audit 補寫、`idd-issue` 的手動 retrofit 範例。
- 無人值守時「要先問人」的貼文（封閉列舉兩種）不送出：`scripts/lib/unattended-state.sh` 加 `record_not_sent`、`list_not_sent`；`idd-all` 與 `idd-all-chain` 的最終報告印出。

## Non-Goals

- 對 pull request 本身的寫入（`gh pr create`、`gh pr edit`、`gh api …/pulls`）不在掃描範圍：wrapper 沒有對應的動作。
- 雲端 session 的結束碼 16、17 照 #778 的規則，這次不改。
- `gh-egress.sh` 本身不改。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `gh-egress-call-sites`: 新增掃描與無人值守兩條 requirement。

## Impact

- Affected specs: `gh-egress-call-sites`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/egress-callsites.py`
  - Modified: `plugins/issue-driven-dev/scripts/lib/unattended-state.sh`
  - Modified: `plugins/issue-driven-dev/references/unattended-contract.md`
  - Modified: `plugins/issue-driven-dev/references/external-agent-delegation.md`
  - Modified: `plugins/issue-driven-dev/rules/privacy-scrubbing.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-issue/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-scratch-paths/test.sh`
