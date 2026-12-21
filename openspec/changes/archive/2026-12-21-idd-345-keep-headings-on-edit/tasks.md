測試在 `plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh` 與 `plugins/issue-driven-dev/scripts/tests/idd-update-read/test.sh`。

## 1. 測試

- [x] 1.1 `gh-egress` suite 加上 Example 的每一列與旗標的規則；驗證：修改前 17 項失敗
- [x] 1.2 新 suite `idd-update-read`：Step 1 與 Step 5 的區塊在 bash `xpg_echo` 與 zsh 下照原文執行，加上 echo-to-jq 的 drift lock；驗證：修改前 Step 1 沒有可執行的區塊

## 2. 實作

- [x] 2.1 [after: 1.1] 新增 `scripts/lib/heading_keep.py`；`scripts/lib/gh_egress_rest.py` 的 `edit` 在寫入前讀正文並比對；`scripts/gh-egress.sh` 收 `--allow-heading-loss`、放行 18、header 補 18；驗證：`gh-egress` suite 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.2 [after: 1.2] `skills/idd-update/SKILL.md` Step 1 改成 read-issue 區塊；驗證：`idd-update-read` 在 bash 5 與 `/bin/bash` 3.2 通過
- [x] 2.3 [after: 2.1] 其他經 `gh-egress.sh edit` 送正文的 suite 照跑；驗證：0 失敗
- [x] 2.4 [after: 2.2] `CHANGELOG.md` 的 [Unreleased] 補上；驗證：內容檢查
