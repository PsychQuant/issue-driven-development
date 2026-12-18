測試在 `plugins/issue-driven-dev/scripts/tests/manifest-append-callers/test.sh`，Example 的檢查上方有 `spec-example: idd-spawn-manifest / who may write the manifest`。

## 1. 測試

- [x] 1.1 新 suite `manifest-append-callers`；驗證：修改前 3 項失敗

## 2. 實作

- [x] 2.1 [after: 1.1] `skills/idd-close/SKILL.md` Step 3.6：拿掉 manifest 的呼叫，寫明為什麼不寫
- [x] 2.2 [after: 2.1] `references/spawn-manifest.md`：兩份列舉是封閉的、`idd-close` 不寫、不得吞掉結束碼 2

## 3. 收尾

- [x] 3.1 [after: 2.2] CHANGELOG `[Unreleased]` 加一條
- [x] 3.2 [after: 3.1] 在 bash 5 與 `/bin/bash` 3.2 跑 manifest-append-callers、residue-prepend-note、skill-positional-params、skill-arg-parsing；驗證：皆 0 失敗
