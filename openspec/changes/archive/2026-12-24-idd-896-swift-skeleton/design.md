## Context

plugin 的程式約 36,500 行，都是 Python 與 bash（#864 的 Diagnosis）。`main` 就是 marketplace，所以進 `main` 的東西會直接給下一次更新的使用者。同一台電腦常有幾個 session 同時跑不同版本的 plugin。這支執行檔之後會合併 PR、刪分支、送出留言，用錯版本的後果比停下來大。

2026-12-23 量到與查到的：

| 項目 | 結果 |
| --- | --- |
| 啟動時間（中位數） | Swift 執行檔 6 ms；Python 36 到 73 ms |
| 不用完整 Foundation 的 Linux 靜態執行檔 | 含 PCRE2 6.6 MB；用到完整 Foundation 時 56 MB |
| Linux x86_64 執行檔 | 在 Alpine 容器裡實跑成功 |
| Swift 內建的正規式 | 不支援 lookbehind（現有程式有 13 個檔案在用）；`.`、`\w`、不分大小寫的結果與 Python 不同，而且不報錯 |
| PCRE2 10.50 | 試過的每一項都與 Python 相同，macOS 與 Linux 都編得進去 |
| 雲端 session 的下載（實測，Ubuntu 24.04.5 x86_64，預設的 Limited 網路） | 沒有掛到 session 的兩個 public repo，Release 檔案用 `curl` 下載都是 HTTP 200，大小與公布的相同；`raw.githubusercontent.com` 也是 200；`gh release download` 回 403（GraphQL 被擋） |
| 雲端 session 的環境（同一次實測） | 沒有 `swift`；有 `sha256sum`；`~/.cache` 寫得進去 |

維護者 2026-12-23 定案的五項：執行檔有自己的版本號；放快取資料夾，每版一個子資料夾；核對不符就停下，不沿用舊版；先試雲端下載；骨架先單獨發一版。

## Goals / Non-Goals

**Goals:**

- 使用者不必裝 Swift 就拿得到執行檔，macOS 與 Linux 都行
- 拿到的一定是 plugin 指定的那一版
- 之後每搬一支，有現成的方法證明新舊行為相同

**Non-Goals:**

- 不搬任何 helper，不改任何 skill 或 hook
- 不支援 Windows；等全部搬完再另開一張
- 不清理舊版本的快取；每版不到 15 MB，之後真的造成困擾再處理
- 不做 hook 的替代行為。啟動程式只保證「沒有執行檔」有自己的結束碼；`archive-read-guard` 看到它時要怎麼做，跟著那支 hook 一起搬（現在做，沒有人會呼叫）
- 不用 `~/bin`：只有一份，不同版本的 session 會互相覆蓋
- 不防刻意竄改快取的人。威脅模型是出錯，不是攻擊

## Decisions

### 執行檔的版本與紀錄檔

`plugins/issue-driven-dev/swift/release.txt` 是唯一的紀錄，bash 不用任何工具就讀得了：

```
version 0.1.0
source <Swift 原始碼的 SHA-256>
macos-universal <SHA-256>
linux-x86_64 <SHA-256>
linux-arm64 <SHA-256>
```

第一次發布之前只有 `version` 與 `source` 兩行，這時 `scripts/idd` 一律在本機編譯，發版檢查以 1 結束。`release.txt` 之後只由發布程式改寫：要發新版時改的是 `Sources/idd/Version.swift` 的版本號。`main` 就是 marketplace，先改 `release.txt` 的版本會讓使用者去找還不存在的檔案。

`source` 是 package 內所有受 git 追蹤的檔案（`release.txt` 本身除外）的摘要。發 plugin 新版之前比對它，就知道 Swift 程式改過卻沒有發新的執行檔。

替代方案：沿用 plugin 的版本號。否決：IDD 常常只改文字就發版，每次都要重新簽章、公證、讓使用者重新下載。

### 啟動程式怎麼找執行檔

順序固定：

1. `IDD_BIN` 有設：必須是絕對路徑的可執行檔，直接用它（給測試與開發用）；不是就停下。
2. 這個平台在 `release.txt` 裡有 SHA-256，而快取裡有 `<快取>/idd/bin/<版本>/<平台>/idd`：用它。`<快取>` 是 `XDG_CACHE_HOME`，沒有就是 `~/.cache`。
3. 有 SHA-256 而快取裡沒有：下載到同一個資料夾的暫存檔，核對，設成可執行，再改名到位。
4. 這個平台沒有執行檔：用快取裡的 `<快取>/idd/bin/<版本>/<平台>-<source>/idd`；沒有就在本機編譯，跑一次 `idd version`，與紀錄的版本相同才改名到位。
5. 都不行：stdout 不印東西，stderr 說明原因與怎麼安裝，以 69 結束。目前沒有任何 helper 用 69。啟動程式自己的失敗（紀錄檔讀不懂、沒有快取資料夾、`IDD_BIN` 不對、檔案有執行權限而系統啟動不了）也一律是 69，執行檔裡的程式不得使用它。

下載失敗或核對不符時不走第 4 步，也不找別的版本：核對不符代表拿到的不是該有的東西，改用另一條路會把問題藏起來。唯一的例外是連不上網路而本機有 Swift，這時走第 4 步，並在 stderr 說明。本機編譯的檔與下載的檔分開放，路徑帶著 `source`：放在一起的話，正式發布之後仍會一直執行先前自己編的那一份。訊息先說接上網路（沒有 `curl` 時先說裝 `curl`），再說 Swift 與 `IDD_BIN`。「連不上」是封閉列舉：沒有 `curl`，或 `curl` 以 5、6、7、28 結束而且沒有收到 HTTP 狀態；其他一律算下載失敗。

快取裡的檔案只在放進去時核對一次。每次啟動都算 SHA-256 會比程式本身還久，而改名是原子動作，不會留下寫到一半的檔案。

### 下載來源

只有 GitHub Release 一個來源，用 `curl` 下載公開網址，不用 `gh`。

依據是 2026-12-23 在雲端 session 的實測（見 Context 的表）：沒有掛到 session 的 public repo，`curl` 拿得到 Release 檔案，`gh release download` 則被擋。雲端沒有 Swift，所以在那裡下載是唯一的辦法。

替代方案：把 Linux 執行檔另外提交到這個 repo 的 `idd-binaries` 分支，從 `raw.githubusercontent.com` 下載。否決：第一個來源在雲端就能用，第二個只會多一份要一起發布、一起核對的東西。

### 本機編譯

需要 Swift 6.1 以上。macOS 沒裝開發工具時 `/usr/bin/swift` 是會跳出安裝視窗的替身（#750），所以先確認 `xcode-select -p` 成功才執行它。編譯在 package 的資料夾裡執行，使用者專案的 `.swift-version` 不會影響它。編譯之前先算 package 原始碼的摘要，與紀錄的 `source` 不同就不編譯，以 69 結束。`main` 就是使用者安裝的內容，而執行檔要從 `main` 編譯，所以版本號或原始碼進了 `main` 而新執行檔還沒發布的那段時間，使用者會有比紀錄新的原始碼；從它編出來的不是 plugin 指定的那一版。這時下載照常能用，要靠本機編譯的人等下一次更新 plugin。摘要不靠 git（安裝好的 plugin 沒有 git），與發布程式的 `source` 是同一個函式；只在要編譯時才算。骨架沒有任何要下載的相依套件，離線也編得出來。

編譯或下載途中收到訊號時，先停掉自己啟動的程式再刪暫存檔。SwiftPM 結束時不會停掉它啟動的編譯器，所以用 `ps` 找出整棵樹一起停。之後加套件時，只能用確切的版本或 revision。

### 不用完整的 Foundation

Linux 版只准用 `FoundationEssentials`。用到完整 Foundation 時執行檔從 6.6 MB 變成 56 MB。以執行檔大小上限（20 MB）把關，不靠人記得。

### 文字層用 PCRE2

`IDDText` 提供三件事：以 `\n` 切行、以 Unicode scalar 比字串、與 Python `re` 相同的正規式。其他 target 不得自己用 Swift 的 `Regex`、`Substring` 切行或 `String` 的 `==` 比外來文字。前兩項由測試掃描；`==` 要知道型別才認得出來，掃描做不到，靠審查。

`\w`、`\d`、`\s` 改寫成明確的字元類別再交給 PCRE2，因為兩邊的定義差在組合符號與幾個控制字元。具名群組的 `(?P<n>…)` PCRE2 本來就認得。兩邊意思不同的還有 `\Z`、`\b`、`\v`、`\x`、`\u`、八進位、`[[:alpha:]]`、字元類別裡的 `[`，以及不分大小寫時的 `i`、`İ`、`ı`。所以交給 PCRE2 之前先逐一讀過整個正規式：認得的寫法改成同義的 PCRE2 寫法，其他一律報錯（例如 `(?x)`、`(?a)`、條件式、`\p`）。下列五種組合也報錯，不試著改寫成相同的意思：

- lookbehind 的內容長度不固定（`(?<=a|ab)`），Python 也不接受；或裡面有反向參照
- 可能比對到空字串的項目重複一次以上（`(a??){0,2}`、`(?:()|b\1)+`）：空的一輪之後兩邊的走法不同
- 次數後面加 `+`，而前面不是單一字元或字元類別（`(?:a+){2}+`）：PCRE2 會回到前幾輪裡面，Python 不會；Python 也會留下失敗那一輪的群組
- 重複零次（`(a){0}`）：PCRE2 會漏掉旁邊的結果
- 不分大小寫時的反向參照（`(?i)(s)\1`）

它們是用隨機產生的正規式與 Python 3.12 比對時找到的，現有的程式都沒有用到。同一次比對也找到 PCRE2 10.50 的一個錯誤：它自動加上的 possessive 會漏掉結果（`\r*(?>((d))*)\W`），所以關掉那個最佳化（`PCRE2_NO_AUTO_POSSESS`）。第一輪 120 萬個隨機的正規式沒有再出現差異，但那一批太少產生空的群組與 possessive 的次數，審查時又找到上面前三種的多數寫法。改成專門產生這幾類之後，200 萬個裡兩邊都接受的（約 116 萬個）結果全部相同；重複零次與「possessive 留下失敗那一輪的群組」是這一次找到的。隨機比對只能找出差異，不能證明沒有。

已知的一個差異：Python 3.12 用 Unicode 15.0，PCRE2 10.50 用較新的表，所以 15.0 之後才加入的字元（例如 U+2EBF0）在 `\w`、`\d`、`\b` 的答案不同。

目前 plugin 的 Python 只用到 `I`、`M`、`S` 三個旗標。PCRE2 超過回溯上限時回報錯誤，不當成「沒有符合」：把關用的檢查若安靜地回沒有，等於放行。

測試資料由 `make_python_text.py` 產生：它把一張（正規式、文字）表交給 Python 的 `re`，把結果存成 JSON；Swift 測試讀同一份 JSON 比對。CI 用 Python 3.12 重新產生一次，與 repo 裡的不同就失敗。表裡不放 3.12 與之後版本答案不同的列（例如空字串上的 `\B`）。

替代方案：Swift 內建正規式，否決，原因見上表；`NSRegularExpression`，否決，它需要完整 Foundation；自己寫引擎，否決，要維護的程式比 PCRE2 的接合層多得多。

PCRE2 的原始碼（BSD 授權，約 2 MB，不含 JIT 與測試）放進 repo，授權檔一起放，不改內容，並記下版本與來源的 SHA-256。

### 新舊對照

`scripts/port-parity.sh --old <指令> --new <指令> --cases <資料夾>`。每個案例是一個資料夾：`args` 一行一個參數，選用的 `stdin`，選用的 `files/` 是開始時的工作目錄內容。兩個指令各在一份全新的副本裡執行，比對 stdout、stderr、結束碼，以及結束後的檔案（內容與權限）。沒有案例時以 2 結束，不當成通過；指令啟動不了（126、127）、案例缺 `args` 或有不認得的項目時也是。程式留下讀不了的檔案或資料夾（例如權限 0000 的歸檔）時，先記下權限，再在暫存副本裡改成可讀後比內容；仍讀不了就以 2 結束。兩個指令的工作目錄用同一個路徑，會印出路徑的程式才比得了。

### 發布順序

發布程式分成幾個子指令：`build` 做第 1 到第 3 步，`publish --approved <版本>` 做第 4 到第 6 步，上傳之後中斷時用 `record` 重做第 5、6 步。`check` 是發 plugin 新版前的檢查。簽章用的憑證與公證用的 profile 由環境變數給，程式裡沒有預設值。

1. 工作樹乾淨，而且就是 `origin/main` 的 commit；版本的 tag 還不存在。
2. 用 swift.org 的 Swift 6.4.1 編譯三個執行檔；macOS 簽章並公證。單一執行檔不能附上公證的票據（staple），macOS 第一次執行時會自己向 Apple 查。
3. 每一個都實跑 `idd version`，版本要對；Linux 兩個在容器裡跑。
4. 停下，由維護者確認後才建立 tag `idd-bin-v<版本>` 與 Release。
5. 從公開網址下載回來，核對 SHA-256。
6. 寫 `release.txt`，走一般的 PR 進 `main`。

已經發布的版本不覆蓋。tag 已存在就停下，換版本號。

## Implementation Contract

**行為**：`scripts/idd version` 在 macOS、Linux x86_64、Linux arm64 印出 `release.txt` 的版本並以 0 結束，第一次會下載，之後不連網。其他參數原樣交給執行檔，stdin、stdout、stderr 與結束碼不經過改寫。

**失敗**：沒有可用的執行檔時以 69 結束，stdout 是空的。訊息只有一段，寫出試過什麼、為什麼不行、下一步。核對不符時暫存檔刪掉，快取裡不留東西。

**驗收**：

- 啟動程式的每一條路都有測試，在 bash 5 與 bash 3.2 都過；測試不連網，用假的 `curl` 與 `swift`
- `python-text.json` 的每一列在 macOS 與 Linux 都相同
- 對照工具對一組刻意不同的指令，四種差異（stdout、stderr、結束碼、檔案）各抓得到一次
- 骨架那一版發布後，在一台沒有這個 repo 的 Linux 容器裡，`scripts/idd version` 能成功

**範圍內**：package、啟動程式、發布程式、文字層、對照工具、CI、說明文件。
**範圍外**：任何 helper、hook、skill 的改動；Windows；清理快取。

## Risks / Trade-offs

- [雲端環境的網路設定比預設更嚴，下載不到 Release] → 那裡沒有 Swift，啟動程式以 69 結束並說明；使用者放寬網路設定，或用 `IDD_BIN` 指定執行檔
- [PCRE2 與 Python 在沒列到的寫法上不同] → 之後每搬一支，把它用到的每個正規式加進 `make_python_text.py` 的表
- [macOS 的 CI 常排不到機器] → Linux 是必過的那一份；macOS 的工作取消時重跑，或在維護者的電腦上跑同一組測試
- [Swift 程式改了卻忘了發執行檔] → 發 plugin 新版前比對 `source`，不同就停
- [使用者第一次用時沒有網路] → 訊息寫明原因，先說接上網路；有 Swift 時自動改在本機編譯
- [原始碼已進 `main`，新執行檔還沒發布] → 下載照用紀錄的那一版；不從較新的原始碼編譯。CI 用自己寫的紀錄測啟動程式，這段時間不會因此失敗

## Migration Plan

骨架進 `main` 後先發執行檔 0.1.0，再發一版 plugin。這一版沒有任何功能使用它。撤回方式是 revert；快取裡的檔案沒有人呼叫，留著無害。

## Open Questions

無。
