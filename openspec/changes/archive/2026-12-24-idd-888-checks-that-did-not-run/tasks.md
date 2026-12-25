## 1. 沒有啟動的 check

- [x] 1.1 Example「checks that never started」：`ghread.never_started` 只認封閉的證據，`close-stage.py` 分開列出失敗與沒有啟動的 check，本機閘門只在沒過的全部沒有啟動時代替，合併前再讀一次；驗證：`tests/close-stage` 的 `idle-*` 與 `doubt-*`，改動前失敗
- [x] 1.2 Example「the gate asked for local mode」：`idd-ci-gate.sh` 的 `run` 與 `status` 接受 `--mode local`；驗證：`tests/idd-ci-gate`，改動前失敗
- [x] 1.3 Example「what the newest run of a check hides」：有 job 沒有啟動時，`ghread.earlier_failures` 讀這個 commit 的每一次 check run，先前失敗過、這次 run 記過失敗或讀不完整就算失敗；被略過的 check 寫出名稱；驗證：`tests/close-stage` 的 `hidden-*`、`history-*`、`seen-*`、`idle-skipped`，改動前失敗
- [x] 1.4 Example「GitHub refuses a merge that rests on the local CI gate」：拒絕合併時 reason 帶重跑的指令，下一次沿用閘門留下的 pass；驗證：`tests/close-stage` 的 `idle-refused`、`idle-stored-other`，改動前失敗
- [x] 1.5 Example「what a pass of the same name clears」：`ghread.not_cleared` 只在通過的是同一個 job 重跑的那一次時，才讓它蓋過同名的失敗；合併前原本沒有啟動的 job 已經重跑就停；驗證：`tests/close-stage` 的 `twin-*`、`idle-changed-*`，改動前失敗

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2] `idd-all/SKILL.md`、`close-stage-rerun.md`、`config-protocol.md`、`MANIFESTO.md` 與 `CHANGELOG.md` 寫同一套規則；驗證：改到的 suite 0 失敗
