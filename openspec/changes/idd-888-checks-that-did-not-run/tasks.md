## 1. 沒有啟動的 check

- [x] 1.1 Example「checks that never started」：`ghread.never_started` 只認封閉的證據，`close-stage.py` 分開列出失敗與沒有啟動的 check，本機閘門只在沒過的全部沒有啟動時代替，合併前再讀一次；驗證：`tests/close-stage` 的 `idle-*` 與 `doubt-*`，改動前失敗
- [x] 1.2 Example「the gate asked for local mode」：`idd-ci-gate.sh` 的 `run` 與 `status` 接受 `--mode local`；驗證：`tests/idd-ci-gate`，改動前失敗

## 2. 收尾

- [x] 2.1 [after: 1.1, 1.2] `idd-all/SKILL.md`、`close-stage-rerun.md`、`config-protocol.md`、`MANIFESTO.md` 與 `CHANGELOG.md` 寫同一套規則；驗證：改到的 suite 0 失敗
