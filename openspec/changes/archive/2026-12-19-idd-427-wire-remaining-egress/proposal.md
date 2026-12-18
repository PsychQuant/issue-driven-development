**GitHub-side tracker**: #427

## Why

`rules/privacy-scrubbing.md` 要求每一次 `gh issue create/comment/edit` 都經 `scripts/gh-egress.sh … --scrub-attested`。#226 只換了六個 skill 的呼叫處，rollout 測試也只檢查那六個，所以另外四處直接呼叫 `gh` 的寫入沒有讓任何測試變紅：`idd-plan` 貼 Implementation Plan、`idd-clarify` 寫回正文、`idd-close` 的 residue follow-up、`idd-all-chain` 的 proceed-anyway audit。這四條路徑送出的內容不經 attestation、家目錄路徑與 mention 的機械網；兩個整份覆寫正文的寫入也沒有空 body 防護。`idd-clarify` 還把結果接到 `| tail -1`，寫入失敗會被當成成功。

## What Changes

- 四處改經 `gh-egress.sh`（`comment`、`edit`、`create`、`edit`），帶 `--scrub-attested "$SCRUB_LEVEL"`。
- 被拒或失敗時：`idd-plan` 停下、不進 Plan Mode；`idd-clarify` 停下、正文不變；`idd-close` 的那一項記成 Not filed；`idd-all-chain` 印一行、chain 照常進行、Phase 4 報告列出。
- `idd-all-chain` 讀不到正文時不寫（只剩 audit block 的正文夠長，空 body 防護擋不住）。
- 四個 skill 的 Step 0 加 `privacy_scrub_gate` task。
- rollout 測試涵蓋這四個 skill，四行原文各有一條 refute。

## Non-Goals

- 不改 `gh-egress.sh`。
- 其他 skill 的 Step 0 不在這次補 `privacy_scrub_gate`。
- 模型撰寫的正文仍用 `--body "$VAR"` 傳，與已接上的呼叫處相同；改成 `--body-file` 屬於 #414。

## Capabilities

### New Capabilities

- `gh-egress-call-sites`: 哪些寫入要經 `gh-egress.sh`，以及被拒時各流程怎麼辦。

### Modified Capabilities

(none)

## Impact

- Affected specs: `gh-egress-call-sites`（新）
- Affected code:
  - Modified: `plugins/issue-driven-dev/skills/idd-plan/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-clarify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-close/SKILL.md`
  - Modified: `plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh`
