## 1. 清點

- [x] 1.1 Example「the same list from a whole local clone and from a new cloud clone」「work on a branch whose name does not say the issue」「a clone of another repository」「each source that cannot be read stops the list」：`reorganize-cloud` suite 執行 Step 2 自己的區塊，擋掉 GraphQL；驗證：舊版失敗
- [x] 1.2 [after: 1.1] requirement「idd-reorganize lists what was built on an issue, or says what it could not read」：`reorganize-downstream.py list`、`idd-reorganize` Step 2；驗證：1.1 通過
- [x] 1.3 [after: 1.2] requirement「A search by repository name uses the repository's current name」：清單拿掉 `idd-reorganize`；驗證：`repo-current-name`、`commit-issue-ref` 通過
- [x] 1.4 [after: 1.2] requirement「One helper SHALL answer whether work already exists for an issue」：直接使用 `issuerefs.py` 的程式清單加上 `reorganize-downstream.py`；驗證：`issue-refs` 通過

## 2. 貼出

- [x] 2.1 Example「the comment names what was not read」「the comment of a session that shows its texts first」：`reorganize-cloud` suite；驗證：舊版失敗
- [x] 2.2 [after: 2.1] `reorganize-downstream.py check`、`cloud-post-prep.sh`、`idd-reorganize` Step 0.3 與 Step 4；驗證：2.1 通過，`comment-cloud` 沒有新的失敗

## 3. 收尾

- [x] 3.1 [after: 1.2, 2.2] requirement「Nothing on the path of a cloud run needs GraphQL」：`references/claude-code-remote-tools.md`、`README.md`、`CHANGELOG.md`；驗證：`cloud-session` 的文字比對把 `idd-reorganize` 算進去並通過
