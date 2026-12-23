## Why

#864 要把 plugin 的 Python 與 bash 改寫成 Swift。搬第一支之前，要先有放 Swift 程式的地方、讓使用者拿到執行檔的方式，以及證明新舊兩版行為相同的工具。這三件事若和第一支程式一起做，出錯時分不清是交付的問題還是改寫的問題。

## What Changes

- 新增一個 Swift package，做成一個執行檔 `idd`。先只有 `idd version`；之後每支 helper 是一個子指令。
- 新增啟動程式 `scripts/idd`（bash）：依平台找出 plugin 指定版本的執行檔，沒有就下載並核對 SHA-256，沒有對應的執行檔就在本機編譯；都不行就停下，說明怎麼安裝，不退回 Python。
- 新增發布程式：編譯 macOS universal、Linux x86_64、Linux arm64 三個執行檔，簽章、公證、實跑、上傳，再產生 plugin 裡記錄版本與 SHA-256 的檔案。執行檔的版本號與 plugin 的版本號分開。
- 新增共用的文字層：切行、字串相等、正規式的結果與 Python 相同。正規式用 PCRE2（原始碼放進 package），不用 Swift 內建的。
- 新增新舊對照工具：同一批輸入跑兩個指令，比對 stdout、stderr、結束碼與留下的檔案。
- CI 在 Linux 與 macOS 編譯 package 並跑它的測試。
- 這個 change 不搬任何 helper，沒有任何 skill 或 hook 呼叫新的執行檔。

## Capabilities

### New Capabilities

- `swift-executable`: `idd` 執行檔的內容、版本、取得、核對、本機編譯與發布
- `port-parity`: Swift 版的文字處理與 Python 相同，以及一支 helper 搬完時要通過的新舊對照

### Modified Capabilities

(none)

## Impact

- Affected specs: `swift-executable`、`port-parity`（新增）
- Affected code:
  - New:
    - plugins/issue-driven-dev/swift/Package.swift
    - plugins/issue-driven-dev/swift/release.txt
    - plugins/issue-driven-dev/swift/Sources/idd/main.swift
    - plugins/issue-driven-dev/swift/Sources/idd/Version.swift
    - plugins/issue-driven-dev/swift/Sources/IDDText/Text.swift
    - plugins/issue-driven-dev/swift/Sources/IDDText/Pattern.swift
    - plugins/issue-driven-dev/swift/Sources/IDDText/PatternTranslator.swift
    - plugins/issue-driven-dev/swift/Sources/CPCRE2/include/pcre2.h
    - plugins/issue-driven-dev/swift/Tests/IDDTextTests/PythonTextTests.swift
    - plugins/issue-driven-dev/swift/Tests/fixtures/make_python_text.py
    - plugins/issue-driven-dev/swift/Tests/fixtures/python-text.json
    - plugins/issue-driven-dev/scripts/idd
    - plugins/issue-driven-dev/scripts/lib/idd-binary.sh
    - plugins/issue-driven-dev/scripts/release-idd-binary.sh
    - plugins/issue-driven-dev/scripts/port-parity.sh
    - plugins/issue-driven-dev/scripts/tests/idd-launcher/test.sh
    - plugins/issue-driven-dev/scripts/tests/idd-binary-release/test.sh
    - plugins/issue-driven-dev/scripts/tests/idd-binary-release/package-rules.py
    - plugins/issue-driven-dev/scripts/tests/port-parity/test.sh
  - Modified:
    - .github/workflows/tests.yml
    - .gitignore
    - plugins/issue-driven-dev/CHANGELOG.md
    - plugins/issue-driven-dev/CLAUDE.md
    - plugins/issue-driven-dev/README.md
    - plugins/issue-driven-dev/references/claude-code-remote-tools.md
  - Removed: (none)
