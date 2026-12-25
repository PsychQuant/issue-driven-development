## 1. 程式

- [x] 1.1 Example「what holds a pull request back」的四列：放在別處、放在別處而現在不在、紀錄讀不到、別張的或已清掉的；驗證：`rest-queue` suite 的 block `the-pull-requests-left-for-a-person`，clone 由 `idd-clone.py` 自己建立與清掉
- [x] 1.2 `workdirs.py` 起動的 git 不帶 `GIT_CONFIG`（#667）；驗證：`rest-queue` suite 的 block `every-process-the-suite-started`
- [x] 1.3 原因裡的指令：忘掉紀錄的那一條與 `idd-clone.py` 印的相同，照著執行之後下一個 run 會接手；驗證：`rest-queue` suite 的 block `the-clone-that-is-gone-for-good`

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2, 1.3] `idd-all` 的 SKILL.md、requirement「Open pull requests are handled before the issues」與 `CHANGELOG.md` 一致；驗證：改到的 suite 0 失敗
