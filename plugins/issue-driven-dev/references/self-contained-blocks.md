# Bash blocks carry their own values（#414）

每次 Bash 工具呼叫都是新的 shell，只有工作目錄會留下。SKILL.md 的一個 bash 區塊讀不到另一個區塊設的變數：照字面執行時，`$NUMBER`、`$GITHUB_REPO`、`$TAG_DIR` 都是空的。空值不一定報錯：迴圈跑零次、`(( N > 10 ))` 把空值當 0、`"$DIR/x"` 變成 `/x`，閘門就這樣通過。

## 寫法

區塊要用的值寫在區塊開頭，用單引號包住的 placeholder，接著交給 `scripts/block-values.py` 檢查：

```bash
NUMBER='<N>'; GITHUB_REPO='<OWNER/REPO>'
python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/block-values.py" issue="$NUMBER" repo="$GITHUB_REPO" || exit 1
```

執行的人把 placeholder 換成這次的值，**保留單引號**（值在檢查之前不會被 shell 展開）。值裡的單引號寫成 `'\''`（結束引號、一個跳脫的單引號、再開引號），例如 `'/work/it'\''s'`：不這樣寫，值在 helper 檢查之前就提早結束引號，剩下的部分會被 shell 當成指令讀（PR #854）。沒填、空的、形狀不對，helper 以 1 結束，區塊在這裡停下。

helper 認得的種類是封閉列舉，只有這十二種，不得自創：

| placeholder | 種類 | 值 |
|---|---|---|
| `'<N>'` | `issue` | 一個 issue 號：只有數字，不帶 `#` |
| `'<N …>'` | `issues` | 一個以上的 issue 號，空白分隔；helper 把它們一行一個印出來 |
| `'<OWNER/REPO>'` | `repo` | `owner/name` |
| `'<CWD>'` | `dir` | 存在的目錄的絕對路徑 |
| `'<FILE>'` | `file` | 存在、有內容的檔案的絕對路徑 |
| `'<SCRUB>'` | `scrub` | 這次寫入的隱私等級：`enforce`、`warn` 或 `light`（[`rules/privacy-scrubbing.md`](../rules/privacy-scrubbing.md)） |
| `'<PR>'` | `pr` | 一個 pull request 號：只有數字，不帶 `#` |
| `'<SHA>'` | `sha` | 一個 commit：40 個小寫的十六進位數字 |
| `'<BRANCH>'` | `branch` | git 接受的 branch 名稱；`none` 表示沒有 branch |
| `'<PR or direct-commit>'` | `axis` | 工作放在哪裡：`PR` 或 `direct-commit` |
| `'<attended or unattended>'` | `mode` | 有沒有人在場：`attended` 或 `unattended` |
| `'<yes or no>'` | `yesno` | `yes` 或 `no` |

路徑裡有控制字元（例如換行）時也拒絕：印出來會多一行，看起來像區塊自己寫的。

同一種可以給兩次以上（`dir="$CWD" dir="$VERIFY_DIR"`），被拒絕的那個會說是第幾個（`dir (2nd) is empty`）。只有 `issues` 不行：兩份清單印在一起分不開。

清單用 `issues`：`LIST=$(… issues="$ISSUES") || exit 1`，再 `for N in $(printf '%s' "$LIST")`。空的清單會被拒絕，所以迴圈不會安靜地跑零次。

可以不給的值寫 `none`，區塊自己把它換成空的。空值一律停下，所以「沒有」和「忘了填」分得開。

下一個區塊要用的結果，這個區塊要**印出來**（`echo "SCRUB_LEVEL=$SCRUB_LEVEL"`）。只設變數的區塊等於沒有做。值是一段文字時（路徑、標題、label 的名稱）用 `printf '%s\n'` 印，不用 `echo`：zsh 的 `echo` 會展開值裡的 `\n`。

上表以外的值，placeholder 的名稱說明要填什麼（`'<SOURCE_TYPE>'`、`'<TASKS_FILE>'`、`'<RUN_ID or none>'`），由區塊自己檢查：空的、或還是 placeholder，就說明原因並停下。只有這幾種：

- 模型寫的內文（留言、報告）：先用 Write 寫成檔案，區塊用 `'<FILE>'` 帶路徑，不放在 shell 變數裡。
- 只有這個區塊認得的幾個詞（檔案類型、一個決定）：區塊自己用 `case` 比對，其他的值落到 `*)`，說明原因並停下。
- 有固定樣子、helper 沒有的值（前面的區塊印出的 `RUN_ID`、`50,51` 這樣的清單）：區塊自己比對樣子。
- 檔案不在也要往下走的路徑（貼上的圖片、`--tasks-file`）：不用 `file`，區塊自己看檔案在不在。
- 設定檔裡的文字（label 的名稱與說明）：不填進區塊，區塊自己用 `jq` 讀設定檔。
- 一次呼叫裡建的暫存目錄：只在那一次呼叫裡用。建目錄、使用、清理寫在同一個區塊。

從 JSON 檔取值的區塊，先確認檔案讀得到、裡面只有一個 JSON 值（`jq -s` 之後看 `length`）、要用的欄位都在，而且都填了（不是空白，也不是整個 `<…>`）。要建立的檔案已經在那裡就停下，不覆寫。

## 檢查

`scripts/tests/cross-block-vars` 掃每個 SKILL.md 標成 `bash` 的區塊（`sh` 與 `shell` 一樣，寫在引用裡的也算），找出「讀了本區塊沒有設的變數」，逐 skill 記在 `limits.tsv`，數量只准減少。改掉一處就把那個 skill 的數字調低；新的 skill 從 0 開始，沒有例外的 skill。一起算的還有：只有別的區塊才定義的 function、function 外面的 `$@` 與 `$1`，以及沒有標語言、內容是 shell 的區塊：它的讀取之外再多算一個，要標上語言。掃描看得到更多寫法時重新量，數字可以因此變大，原因寫在那一行的註解。環境變數的白名單在 `scripts/lib/skillblocks.py`；`GITHUB_REPO` 不在裡面，也不得加入。

有工具呼叫（`Skill(`、`AskUserQuestion(`，在一行的哪個位置都算）的區塊 Bash 跑不動：標成 `text`，不標 `bash`。標成 `bash` 的會多算一個。

`scripts/tests/self-contained-gates` 把已經改好的閘門從 SKILL.md 切出來，在新的 shell 執行：照字面要停下，填入後要執行。改一個閘門時在那裡加一段。
