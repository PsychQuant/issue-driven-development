## 1. 準備、隱私等級、名單

- [x] 1.1 Example「a cloud session is made ready for a comment or an edit」「the privacy level of a cloud session」「a comment is posted from a new container」「a mention is checked against the assignees」：`comment-cloud` suite 執行兩個 skill 自己的區塊，擋掉 GraphQL；驗證：舊版失敗
- [x] 1.2 [after: 1.1] requirement「idd-comment and idd-edit run in a cloud session as typed」：`cloud-post.sh`、`cloud-post-prep.sh`、`cloud-close-prep.sh`、`idd-edit-helper.py`、`idd-comment`、`tagging-collaborators.md`、`privacy-scrubbing.md`；驗證：1.1 通過，`close-cloud` 沒有新的失敗

## 2. 給人看過的文字、還原、沒有人在場

- [x] 2.1 Example「a comment the person saw is the comment that is sent」「an edit is applied after the person saw the whole preview」「restore and the recovery by hand ask the hold」「what has to be asked is not written when nobody attends」：`comment-cloud` suite；驗證：舊版失敗
- [x] 2.2 [after: 2.1] requirement「A comment or an edit of a cloud session leaves as the person saw it」與「Restore SHALL return a target to its archived version without displaying the content」：`cloud-session.sh`、`idd-edit-helper.py`、`idd-comment`、`idd-edit`；驗證：2.1 通過，本機的 `edit-run`、`correct-flow`、`correction-archive` 沒有改變

## 3. 四種 mode、errata、reopen、附件

- [x] 3.1 Example「every mode of idd-edit runs to its end over REST」「an errata of the person's own comment is a correction」「a reopen in a cloud session updates the Current Status」：`comment-cloud` suite；驗證：舊版失敗
- [x] 3.2 [after: 3.1] `idd-close` 的表格拿掉 Reopen 那一列；驗證：3.1 通過
- [x] 3.3 Example「an attachment in a cloud session」：`comment-cloud` suite；驗證：舊版失敗
- [x] 3.4 [after: 3.3] requirement「attach-upload.py decides before it publishes」：`attach-upload.py`、`process-attachments.md`；驗證：3.3 通過，`attach-upload` 沒有改變

## 4. 收尾

- [x] 4.1 [after: 1.2, 2.2, 3.2, 3.4] `references/claude-code-remote-tools.md`、兩份 README、`CHANGELOG.md`；驗證：`cloud-session` 的文字比對把兩個 skill 算進去並通過

## 5. 獨立審查之後

- [x] 5.1 Scenario「Restore in a cloud session nobody attends」、Example「the list for the body in a session that shows its texts first」，以及 1.1、2.1、3.1 的新列：`comment-cloud` suite；驗證：改之前失敗
- [x] 5.2 [after: 5.1] 沒有人在場不還原、`idd-comment` 不要求第一個 `python3`、reopen 之前先準備留言、`cloud-session.sh` 不在就停、被擋下的附件清單留在檔案並可帶 `--shown`、`correct-apply` 可帶 `--shown`；驗證：5.1 通過，讀到這些檔案的 suite 沒有新的失敗
