## 1. 紀錄

- [x] 1.1 Example「when the record of the missing seat is written」：`verify-round.py probe --dir` 留下答案，`check` 照規格寫、不寫或拿掉紀錄；驗證：`verify-round` suite 對應的檢查在舊程式上失敗
- [x] 1.2 Example「which report lacks only that seat」：`verify-gate.py` 回 `only_quota_gap`；驗證：`verify-gate` suite 對應的檢查在舊程式上失敗

## 2. 決定

- [x] 2.1 [after: 1.1, 1.2] Example「a decision that goes without the cross-model seat」：核准的那一行、`approval-line --without-cross-model yes`、`accepted_gate` 只擱置這一個缺口，結果與 squash 訊息寫明；驗證：`close-stage` suite 對應的檢查在舊程式上失敗
- [x] 2.2 Example「whose Decision approves the merge」：`accept_request` 照 `lib/commentauthor.py` 的規則看最新一則 Decision 的作者，GitHub App 不算；驗證：`close-stage` suite 對應的檢查在舊程式上失敗

## 3. 文件

- [x] 3.1 [after: 2.1] `idd-verify`、`idd-comment`、`idd-all` 的 SKILL.md 與兩份 reference 說法一致，`idd-all` 5c.2 請 `/idd-close` 寫明；兩份規格不再互相矛盾；`CHANGELOG.md` 列出 change
