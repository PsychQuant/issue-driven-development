## 1. 測試

- [x] 1.1 Example「what the start-up probe names」：`scenarios.sh` 以要求 `--model` 的替身與自己有 model 的替身各跑 `init`；驗證：改動之前前者認不出額度用完
- [x] 1.2 Example「which layer gives a value」與「when there is no model」：`rounds.sh` 查 `codex-profile` 的三個值、拒絕的情況、探測印的那一行；驗證：改動之前沒有這個指令，全部失敗
- [x] 1.3 Example「what the Engine line says of the seat」與獨立審查後新增的各列：`rounds.sh`；驗證：改動之前 93 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1, 1.2] requirement「Codex channel is fully dependency-resolved」：`codexprofile.py` 與 `verify-round.py codex-profile`，`idd-verify` 改用它；驗證：`model-generation-sync` 與 `check-plugin-presence` 0 失敗
- [x] 2.2 [after: 2.1] requirement「The cross-model seat is probed before a round is spent」與「The start-up probe names the model of the cross-model seat」：兩處探測指名 model，解析不到時寫明原因；驗證：`verify-round` 與 `close-stage` 0 失敗
- [x] 2.3 [after: 1.3, 2.2] requirement「Codex channel is fully dependency-resolved」：每個值的來源、`max_time` 上限、不讀的寫法；驗證：`verify-round` 0 失敗

## 3. 收尾

- [x] 3.1 [after: 2.2] `references/verify-round.md`、`idd-all`、`idd-all-chain` 與 `CHANGELOG.md` 的說明一致；驗證：掃描 skill 的 suite 0 失敗
