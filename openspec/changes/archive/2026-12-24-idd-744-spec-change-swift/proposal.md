## Why

#864 要把 plugin 的 Python 與 bash 改寫成 Swift，第一支是 `scripts/spec-change.py`（#744）。它的呼叫點多、行為細，一次又改寫又切換的話，出錯時分不清是哪一邊。所以分兩步：這一步做出行為相同的 Swift 版並證明它相同，呼叫的地方不動；第二步才切換並刪除 Python 版。

## What Changes

- `idd` 多一個子指令 `idd spec-change`，有 `spec-change.py` 的全部 14 個子指令。stdout、stderr、結束碼、留下的檔案都相同。已知的差異全部列在規格裡。
- package 多兩個 target：`IDDSystem`（執行外部指令、檔案、路徑、JSON、留言作者規則，給後面的 helper 共用）與 `IDDSpecChange`。
- 直接執行 `spec-change.py` 的 suite 可以用環境變數 `IDD_TEST_BIN` 指定跑 Swift 版，assertion 相同；沒有設就跑 Python 版。`run-all-tests.sh` 有這個變數時只跑這些 suite。CI 多一個工作對 Swift 版跑它們。
- 新增一組涵蓋每個子指令的對照案例，用 `scripts/port-parity.sh` 比對兩版。
- skill、reference、hook 與其他 script 仍執行 Python 版，Python 版保留。沒有任何既有行為改變。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `swift-executable`: 新增 `idd spec-change` 與 package 裡共用部分的要求
- `port-parity`: 新增「同一批 suite 對兩版都跑」與「每個用到的正規式都在比對表裡」的要求

## Impact

- Affected specs: `swift-executable`、`port-parity`
- Affected code:
  - New:
    - plugins/issue-driven-dev/swift/Sources/IDDSystem/Subprocess.swift
    - plugins/issue-driven-dev/swift/Sources/IDDSystem/JSONReader.swift
    - plugins/issue-driven-dev/swift/Sources/IDDSystem/Files.swift
    - plugins/issue-driven-dev/swift/Sources/IDDSystem/CommentAuthor.swift
    - plugins/issue-driven-dev/swift/Sources/IDDText/Str.swift
    - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/SpecChange.swift
    - plugins/issue-driven-dev/swift/Sources/IDDSpecChange/Patterns.swift
    - plugins/issue-driven-dev/swift/Tests/IDDSystemTests/CommandTests.swift
    - plugins/issue-driven-dev/swift/Tests/IDDSpecChangeTests/GitTests.swift
    - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_library.py
    - plugins/issue-driven-dev/scripts/lib/version-under-test.sh
    - plugins/issue-driven-dev/scripts/tests/version-under-test/test.sh
    - plugins/issue-driven-dev/scripts/tests/spec-change-parity/test.sh
    - plugins/issue-driven-dev/scripts/tests/spec-change-parity/make-cases.py
  - Modified:
    - .github/workflows/tests.yml
    - plugins/issue-driven-dev/CHANGELOG.md
    - plugins/issue-driven-dev/README.md
    - plugins/issue-driven-dev/scripts/run-all-tests.sh
    - plugins/issue-driven-dev/swift/Package.swift
    - plugins/issue-driven-dev/swift/Sources/idd/main.swift
    - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
    - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
  - Removed: (none)
