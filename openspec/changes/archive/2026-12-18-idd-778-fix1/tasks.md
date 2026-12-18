測試寫在 `plugins/issue-driven-dev/scripts/tests/cloud-session/test.sh` 與 `scripts/tests/gh-egress/test.sh`（`assert-helpers.sh`、`git-fixture-helpers.sh`；GitHub 是假的）。每個 Example 的檢查上方有一行 `spec-example: cloud-session-runtime / <Example 標題>`。測試先寫、先看到失敗。

## 1. gh-egress

- [x] 1.1 為 Example "what gh-egress sends in a cloud session" 寫測試；驗證：gh-egress suite 在 wrapper 還沒改時這 14 項失敗
- [x] 1.2 [after: 1.1] `scripts/gh-egress.sh`：雲端對送出的文字跑掃描（16），讀 hold（17），新旗標 `--shown`；驗證：1.1 通過，其餘檢查照舊

## 2. cloud-session.sh 與 publish gate

- [x] 2.1 為 Example "a scan that cannot run is a doubt"、"what the commit check reads"（submodule、noreply）、"where a push may go"（本機路徑）、"the hold of a cloud session"、"what the publish gate lets out"、"a doubt in the commits withholds the push"、"a security finding holds every post of the session" 寫測試；驗證：在 helper 與 gate 還沒改時失敗
- [x] 2.2 [after: 2.1] `scripts/lib/cloud-session.sh` 的修正與 hold；新 `scripts/publish-gate.sh`；`scripts/keep-commits.sh` 改用它，`--person-approved` 指名 commit，`--security yes` 寫 hold；驗證：2.1 通過
- [x] 2.3 [after: 2.2] `skills/idd-all/SKILL.md` Phase 5：雲端先 `pr-check`、再經 publish gate push 凍結的 commit；驗證：whole run（bash、zsh）與 Phase 5 的檢查通過

## 3. 說明與文件

- [x] 3.1 [after: 2.3] `skills/idd-all/SKILL.md`〈雲端 session：先看清單〉、`cloud-start` 的 hold、Phase 4 安全漏洞、`Undo:`、沒列出的對外動作；`skills/idd-verify/SKILL.md` 的 security hold；`references/claude-code-remote-tools.md`；Example "the Current Status of a cloud run is replaced only where its end is known" 的測試；驗證：cloud-session suite 的文字檢查通過
- [x] 3.2 [after: 3.1] `CHANGELOG.md` 的 `## [Unreleased]`；在 bash 5 與 `/bin/bash` 3.2 下跑 cloud-session 與 gh-egress，bash 5 下跑 check-existing-work、spec-change、spec-wrapper-contract、skill-arg-parsing；驗證：沒有新的失敗
