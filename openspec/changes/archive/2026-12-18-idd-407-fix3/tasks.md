## 1. 測試

- [x] 1.1 `scripts/tests/correction-archive/test.sh`：第四種配置下用真的 git 量六種旗標；hook 對單獨的 `git clean -fx`、`-fX`、`-f -x`、`-fx -q`、`--force -x --quiet`、`-nx`、`-x` 都要擋；拒絕訊息不再提放行的寫法；驗證：改 hook 前 15 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `hooks/archive-read-guard.py` 拿掉放行的寫法，docstring 與拒絕訊息同步；驗證：`bash plugins/issue-driven-dev/scripts/tests/correction-archive/test.sh` 與 `/bin/bash` 各 774 項、0 失敗
- [x] 2.2 [after: 2.1] `skills/idd-edit/SKILL.md`〈Backup 管理〉與 CHANGELOG；驗證：內容檢查
