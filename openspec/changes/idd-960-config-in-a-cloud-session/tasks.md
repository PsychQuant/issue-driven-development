## 1. 測試與實作

- [x] 1.1 測試：代理位址的 origin（requirement: One script answers which IDD configuration is in effect）
- [x] 1.2 [after: 1.1] 代理位址的規則放在 `gh_rest.py`，`find-idd-config.sh` 與 `origin-repo.py` 都用它（requirement: The target repository of process-attachments.sh is read from the repository it runs in）
- [x] 1.3 測試：四種 repo、讀不到時停下、寫檔之前的說明、寫出的檔案、`show`／`which`、`validate`（requirement: idd-config in a cloud session answers as locally or says that it cannot）
- [x] 1.4 [after: 1.2, 1.3] `skills/idd-config/SKILL.md`、對照文件、`config-protocol.md`、README（requirement: Nothing on the path of a cloud run needs GraphQL）
