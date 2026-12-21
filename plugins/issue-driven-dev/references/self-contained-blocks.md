# Bash blocks carry their own values（#414）

每次 Bash 工具呼叫都是新的 shell，只有工作目錄會留下。SKILL.md 的一個 bash 區塊讀不到另一個區塊設的變數：照字面執行時，`$NUMBER`、`$GITHUB_REPO`、`$TAG_DIR` 都是空的。空值不一定報錯：迴圈跑零次、`(( N > 10 ))` 把空值當 0、`"$DIR/x"` 變成 `/x`，閘門就這樣通過。

## 寫法

區塊要用的值寫在區塊開頭，用單引號包住的 placeholder，接著交給 `scripts/block-values.py` 檢查：

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
```

執行的人把 placeholder 換成這次的值，**保留單引號**（值在檢查之前不會被 shell 展開）。值裡的單引號寫成 `'\''`（結束引號、一個跳脫的單引號、再開引號），例如 `'/work/it'\''s'`：不這樣寫，值在 helper 檢查之前就提早結束引號，剩下的部分會被 shell 當成指令讀（PR #854）。沒填、空的、形狀不對，helper 以 1 結束，區塊在這裡停下。

placeholder 與種類是封閉列舉，只有這六種，不得自創：

| placeholder | 種類 | 值 |
|---|---|---|
| `'<N>'` | `issue` | 一個 issue 號：只有數字，不帶 `#` |
| `'<N …>'` | `issues` | 一個以上的 issue 號，空白分隔；helper 把它們一行一個印出來 |
| `'<OWNER/REPO>'` | `repo` | `owner/name` |
| `'<CWD>'` | `dir` | 存在的目錄的絕對路徑 |
| `'<FILE>'` | `file` | 存在、有內容的檔案的絕對路徑 |
| `'<SCRUB>'` | `scrub` | 這次寫入的隱私等級：`enforce`、`warn` 或 `light`（[`rules/privacy-scrubbing.md`](../rules/privacy-scrubbing.md)） |

清單用 `issues`：`LIST=$(… issues="$ISSUES") || exit 1`，再 `for N in $(printf '%s' "$LIST")`。空的清單會被拒絕，所以迴圈不會安靜地跑零次。

其他值的做法（只有這兩種）：

- 模型寫的內文（留言、報告）：先用 Write 寫成檔案，區塊用 `'<FILE>'` 帶路徑，不放在 shell 變數裡。
- 一次呼叫裡建的暫存目錄：只在那一次呼叫裡用。建目錄、使用、清理寫在同一個區塊。

## 檢查

`scripts/tests/cross-block-vars` 掃每個 SKILL.md 的 bash 區塊，找出「讀了本區塊沒有設的變數」，逐 skill 記在 `limits.tsv`，數量只准減少。改掉一處就把那個 skill 的數字調低；新的 skill 從 0 開始。環境變數的白名單在 `scan.py`；`GITHUB_REPO` 不在裡面，也不得加入。

`scripts/tests/self-contained-gates` 把已經改好的閘門從 SKILL.md 切出來，在新的 shell 執行：照字面要停下，填入後要執行。改一個閘門時在那裡加一段。
