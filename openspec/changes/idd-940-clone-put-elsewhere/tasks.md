## 1. 程式

- [x] 1.1 Example「what holds a pull request back」的四列：放在別處、放在別處而現在不在、紀錄讀不到、別張的或已清掉的；驗證：`rest-queue` suite 的 block `the-pull-requests-left-for-a-person`，clone 由 `idd-clone.py` 自己建立與清掉
- [x] 1.2 `workdirs.py` 起動的 git 不帶 `GIT_CONFIG`（#667）；驗證：`rest-queue` suite 的 block `every-process-the-suite-started`

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2] `idd-all` 的 SKILL.md、requirement「Open pull requests are handled before the issues」與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
