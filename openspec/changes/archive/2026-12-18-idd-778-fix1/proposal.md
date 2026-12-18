**GitHub-side tracker**: #778

## Why

PR #792 的兩份 review（Codex 與 Claude）都指出：#778 把 idd-online 的規則寫成 `/idd-all` 的說明文字，但送出的地方沒有執行它們。留言經 `gh-egress.sh` 出去，它在雲端不看先看清單也不跑隱私掃描；commit 有好幾條路出去（Phase 5 的 `git push`、`keep-commits.sh` 在 origin 不回答時照樣 push），推的是會動的 branch；`.github/` 與 noreply 的判斷、submodule 的偵測、grep 失敗都會漏過。重現：Phase 5 把一條帶 token 的 orphan branch 推上去；雲端的 gh-egress 照樣貼出 token、email、家目錄路徑；安全漏洞之後 Verify 報告照樣貼出。

## What Changes

- `gh-egress.sh` 在雲端自己對送出的那份標題與本文跑 `idd_cloud_privacy_scan`，有一行就拒絕（exit 16）；讀 session 的 hold：`security` 一律拒絕，`show-first` 在 unattended 拒絕、attended 要 `--shown <body 的 sha256>` 對得上才送（exit 17）。
- 新的 `scripts/publish-gate.sh` 是 commit 離開的唯一一道：hold、withheld 紀錄、origin（不收本機路徑）、由 GitHub 與 origin 一起確認的預設 branch（讀不到就停）、從 merge-base 起的每個 commit、PR 的文字；推凍結的 commit（`SHA:refs/heads/B`），只有 exit 0 才是 push。`keep-commits.sh` 與 Phase 5 都只經它。Phase 5 在雲端先跑 `pr-check` 再 push。`--person-approved` 指名人看過的 commit；token 與私鑰任何同意都不放行。
- `scripts/lib/cloud-session.sh`：grep 的 exit 2 算疑慮；submodule 從 raw diff 的 mode 160000 判斷；noreply 只收這個 session 自己的與 `noreply@github.com`；origin 不收本機路徑（測試用 `IDD_TEST_ORIGIN_ROOT`）；hold 的讀寫。
- 安全漏洞寫 `security` hold（`keep-commits.sh --security yes`、`idd-verify` 貼報告之前），之後這個 session 什麼都不公開。
- `/idd-all`：流程沒列出的對外動作，attended 用 AskUserQuestion 問，unattended 不做、寫進 `Stopped:`；`Undo:` 列出每一個對外動作，人同意後做的也列；`## Current Status` 由 `current_status_splice.py` 換（後面還有標題時不改），加測試。

## Non-Goals

- 雲端 unattended 的 Plan tier 不停下等核准：照 `/idd-all` 現有的分派（unattended → idd-implement，報告標 `[Plan tier deliberation skipped under unattended mode]`），維護者 2026-12-18 更正。
- `gh-egress.sh` 只認 hold 與掃描；先看清單第 1、4、7 項由模型在成立時寫 hold。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `cloud-session-runtime`: gh-egress 在雲端掃描並讀 hold；publish gate 是 commit 離開的唯一一道；session 的 hold；Current Status 的換法。

## Impact

- Affected specs: `cloud-session-runtime`
- Affected code:
  - New: `plugins/issue-driven-dev/scripts/publish-gate.sh`
  - Modified: `plugins/issue-driven-dev/scripts/gh-egress.sh`、`scripts/keep-commits.sh`、`scripts/lib/cloud-session.sh`
  - Modified: `plugins/issue-driven-dev/skills/idd-all/SKILL.md`、`skills/idd-verify/SKILL.md`、`references/claude-code-remote-tools.md`、`CHANGELOG.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh`、`cloud-session/fake-gh.py`、`scripts/tests/gh-egress/test.sh`
