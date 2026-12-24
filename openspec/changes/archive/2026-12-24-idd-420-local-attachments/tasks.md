## 1. 測試

- [x] 1.1 Example「what register-local writes」「when register-local copies nothing」：`process-attachments` suite 的 g1 到 g17；驗證：放回改動前的 script，寫入與拒絕的檢查失敗（沒有這個指令）
- [x] 1.2 Example「download keeps local entries」「check reads the table」「verify compares the content」：同一個 suite 的 g18 到 g35；驗證：改動前本機條目被清掉、表格沒有人讀、改過的檔案回 0
- [x] 1.3 Example「when a file is kept on this machine」「what --check answers」：`attach-upload` suite 的 l1 到 l31；驗證：改動前的 script 不認得 `--no-upload` 與 `--cwd`，設定是 `local` 時照樣上傳
- [x] 1.4 Example「what each skill passes on about an upload」：`attachment-retention` suite 的 h1 到 h13

- [x] 1.5 獨立審查之後補的 Example：「git goes on ignoring a kept file」「a download writes over no file that is kept here」「two writers of one manifest」「where a kept file is not」（`process-attachments` 的 g36 到 g60）、「whose setting it is」「a mode that would not be read」（`attach-upload` 的 m1 到 m11）、「what idd-all passes to idd-issue」（`attachment-retention` 的 h14 到 h21）、「what cleanup does with kept attachments」（`idd-worktree`）；驗證：每一組在改之前都有檢查失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `scripts/lib/local_attachments.py`：表格的寫法只有一份，寫的與讀的都用它；`process-attachments.sh` 加 `register-local`
- [x] 2.2 [after: 1.2] `download` 保留本機條目並一次換掉 manifest，`check` 讀表格，`verify` 比對 SHA-256
- [x] 2.3 [after: 1.3] `attach-upload.py`：讀 `attachments_mode`、`--no-upload`、`--cwd`，新增留在本機的結果與「別的 repo 的工作目錄」一種不上傳的情況
- [x] 2.4 [after: 2.3] 三個 skill 的區塊自己帶工作目錄與 `yes`／`no`；rule、設定說明、`idd-config validate`、README、`docs/commands.md` 與其他 skill 的說明一致

- [x] 2.5 [after: 1.5] `info/exclude`、資料夾的鎖、`download` 不覆寫別的檔案、`mode-unknown` 與沒有人讀的設定、`idd-issue --cwd`、`idd-worktree.sh cleanup` 的 exit 8

## 3. 收尾

- [x] 3.1 [after: 2.4] 三份規格寫明新的行為，`CHANGELOG.md` 列出 change；驗證：改到的 suite 與讀這些檔案的 suite 都跑過
