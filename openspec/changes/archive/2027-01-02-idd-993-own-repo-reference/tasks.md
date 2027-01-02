## 1. 測試

- [x] 1.1 Example「the range of a branch that uses both forms」、「which commits reference issue 20 of acme/my.repo」與「what issue-ref.py takes as a repository」：`commit-issue-ref` suite；驗證：改動之前失敗
- [x] 1.2 `idd-close` Step 1.6 與 Step 1 的區塊找到 `owner/repo#N` 的 commit，repo 沒有填時停下；Step 4.5 建不出樣式時不寫 outcome：`close-semantic-final-state`、`self-contained-gates` 與 `close-routing-outcome` suite；驗證：改動之前失敗
- [x] 1.3 Example「a squash merge that names the issue with its repository in front」：`ic-stale` suite；驗證：改動之前失敗
- [x] 1.4 Example「the issue's repository written in front of the number」：`marketplace-members` suite；驗證：改動之前失敗

## 2. 實作

- [x] 2.1 [after: 1.1] requirement「A commit lookup for an issue SHALL use the bounded pattern」：`lib/issuerefs.py` 的 `git_ere` 與 `issue-ref.py --repo`，`--range` 與 `--then` 也適用；驗證：`commit-issue-ref` suite
- [x] 2.2 [after: 1.2] 同一條 requirement 的呼叫端：八份 `SKILL.md`、`idd-close` Step 4.5 與 `no-repo-change.py`；驗證：`commit-issue-ref`、`close-semantic-final-state`、`close-routing-outcome`、`no-repo-change` 與 `cross-block-vars` suite
- [x] 2.3 [after: 1.3] requirement「idd-close points out a checklist that was written before a later fix round」：`ic-stale.py` 與 `lib/issueprs.py` 的 `lookup`；驗證：`ic-stale` suite
- [x] 2.4 [after: 1.4] requirement「In a marketplace host only the plugins the issue touched are candidates」：`marketplace-members.py`；驗證：`marketplace-members` suite

## 3. 文件

- [x] 3.1 `references/pr-issue-matching.md`、`distribution-detection.md`、`batch-and-cluster.md`、`usecase-routing.md` 與 `CHANGELOG.md` 寫明以上的改變
