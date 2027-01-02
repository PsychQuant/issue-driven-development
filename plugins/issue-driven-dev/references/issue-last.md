# `/idd-issue last` — 把剛才談的同一個主題整理成一張討論用 issue（#775）

一次盤點常常發現好幾件事卡在同一個前提上。`last` 把它們放進**一張** `type=meeting` 的 issue：要決定的是什麼、依據是什麼、哪裡還有分歧、決定之後影響哪些工作。各項工作仍在自己原來的 issue 追蹤。

用法是封閉列舉，只有這兩種，不得依性質相似類推第三種：

| 指令 | 取材 |
|---|---|
| `/idd-issue last` | 目前對話裡剛才談的那個主題，包含還沒立案的疑問 |
| `/idd-issue last #N #M …` | 目標 repo 裡指名的那幾張 issue |

`last` 可以帶的旗標也是封閉列舉：`--target`、`--mention`、`--cwd`、`--evidence`。`--open`（盤點全部 open issue）與 `--draft`（本機預覽）沒有做；其他旗標（`--bundle-mode`、`--parent`、`--blocked-by`、`--multi-finding`、`--from-discussion` 等）不能與 `last` 併用。這些都由 `issue-last.py args` 拒絕，並說明原因。

`last` 是 `idd-issue` 的引數，不是新的 skill。第一個位置引數恰好是 `last`、其餘位置引數都是 issue 號時才是這個模式；`/idd-issue last login is slow` 仍是一段描述，照一般流程開 issue。

哪些對話屬於同一個主題、已有的討論 issue 是不是同一個主題，是模型的判斷。引數怎麼讀、marker 的形狀、查重、草稿的檢查，都在 `scripts/issue-last.py`，這份文件不重寫它的規則。

## 流程

### 1. 讀引數

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" args -- <ARGS>
```

`<ARGS>` 是 `/idd-issue` 收到的引數，一個引數一個字。輸出是一行 JSON：`mode`、`sources`、`reason`。

| `mode` | 結束碼 | 接下來 |
|---|---|---|
| `other` | 0 | 不是這個模式：照 `idd-issue` 的一般流程，這份文件到此為止 |
| `refuse` | 1 | 把 `reason` 告訴使用者，停下，不建任何東西 |
| `last` | 0 | 照下面的步驟；`sources` 是指名的 issue 號（沒有指名時是空的） |

### 2. 決定目標 repo 與隱私等級

照 `idd-issue` 的 Step 0.5（target 解析）與 Step 0.6（隱私檢查的等級），與一般流程相同。`#N` 指的是目標 repo 的 issue。

接著照 `idd-issue` 的 Step 2.7 決定證據模式（#625），在寫任何東西之前。是 `sourced` 時，這張 issue 也貼上 `evidence:sourced`（[`evidence-modes.md`](evidence-modes.md)〈標籤〉），之後的診斷與結案才知道它要求來源。正文的段落不變：要帶來源的是 `## Expected` 與 `## Actual`，討論用的 issue 沒有這兩段。

### 3. 取材

**指名 issue（`sources` 不是空的）**：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" sources --repo "$GITHUB_REPO" <N> <M> …
```

`read` 是讀得到的來源（標題、狀態、連結、是不是 PR），`unreadable` 是讀不到的。讀得到的每一張，讀它的正文與留言。讀不到的不是略過：它們要寫進 `## Coverage`，第 6 步的檢查會擋下沒寫的草稿。以 1 結束表示一張都讀不到，這時說明原因，不建 issue。

**沒有指名（`sources` 是空的）**：取材範圍是目前看得到的對話。

- 主題是使用者下指令之前**最後在談的那件事**。
- 以主題為準，不以時間為準：先談 A、轉到 B、再回到 A，前後兩段 A 都收，中間的 B 不收。
- 對話裡提到、已經立案的 issue，附上連結；需要它的內容當依據時先讀它。
- 對話被壓縮過、前面的段落只剩摘要時，摘要可以用，但要在 `## Coverage` 寫明那一段只有摘要。

**沒有可整理的問題時不建 issue**，把原因告訴使用者。以下是封閉列舉，只有這三種：(1) 指名的 issue 一張都讀不到；(2) 取材範圍裡沒有還沒決定的事（都已經決定，或只是閒聊）；(3) 看得到的對話裡沒有可以辨認的主題。

### 4. 寫草稿

標題點出要決定的問題，寫成一個問句或一個待決的選擇，不寫成「關於 X 的討論」。

正文的段落是封閉列舉，順序固定，由第 6 步檢查：

```markdown
## Problem

<要決定的是什麼，為什麼這幾件事要一起決定>

## Type

meeting

## Coverage

- <涵蓋了哪幾段對話，或哪幾張 issue>
- <缺了什麼：讀不到的 issue、只剩摘要的段落、刻意不收的主題>

## Topics

### <議題一>

- **Verified** <查證過的事實，附來源連結>
- **AI suggestion** <AI 的建議>
- **Decided** <使用者已經做的決定，附他的原話>
- **Open** <還沒決定的事>

## Open decisions

1. <要決定的第一件事；決定之後影響哪些 issue>

<!-- idd:last v=1 sources=61,77 -->
```

- `## Topics` 底下每個議題一個 `###` 標題。議題裡寫共同前提、證據、分歧與相依關係；每一句話前面標上四個標籤之一：`**Verified**`、`**AI suggestion**`、`**Decided**`、`**Open**`。標籤是封閉列舉，只有這四個。沒有查證過的事不標 `**Verified**`；使用者沒有說過的決定不標 `**Decided**`。
- 已經立案的問題附原始連結；別的 repo 的用完整網址或 `owner/repo#N`，不寫成裸的 `#N`。
- `## Open decisions` 至少一項。一項都列不出來，就是第 3 步的「沒有還沒決定的事」。
- 最後一行是 marker，自成一行，由 script 印出：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" marker --sources <N> <M> …   # 沒有指名 issue 時不帶 --sources
```

沒有指名時 marker 是 `<!-- idd:last v=1 sources=conversation -->`。

mention 與隱私照 `idd-issue` 的 Step 2.6 與 Step 0.6；草稿裡引用第三方的原話時照 `rules/privacy-scrubbing.md`。

### 5. 查有沒有同一個主題的討論 issue

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" find --repo "$GITHUB_REPO" --sources <N> <M> …   # 沒有指名 issue 時不帶 --sources
```

它用 REST 列出 repo 的 issue，讀正文裡的 marker；不用 GitHub 的搜尋。只認有寫入權的帳號開的 issue。

| 情況 | 處置 |
|---|---|
| 以 3 結束（issue 列不出來） | 停下，不建：這時排除不了重複開單。把它印的那一行告訴使用者 |
| 指名 issue，`match` 有值 | 同一批來源已經有討論 issue：不開新的，走第 7 步的留言 |
| 指名 issue，`match` 是 `null` | 開新的。`closed` 列出來源相同、但已經關閉的討論 issue：不重開它，在新 issue 的 `## Coverage` 附上連結 |
| 沒有指名，`candidates` 裡有一張與這次是同一個待決問題 | 不開新的，走第 7 步的留言。判斷時讀那一張的 `## Problem` |
| 沒有指名，沒有同一個待決問題的 | 開新的 |

來源集合要**完全相同**才算同一批：`#61 #77` 與 `#61 #77 #103` 是兩張討論 issue。沒有指名時分不出是不是同一個主題，就開新的，並在 `## Coverage` 附上那張候選的連結。這一步不先問使用者，做完再回報。

### 6. 檢查草稿

送出之前，草稿寫進檔案，過這個檢查；不是以 0 結束就照它印的原因改，改到通過才送：

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/issue-last.py" check --kind issue --body-file "$BODY_FILE" --sources <N> <M> … --unreadable <讀不到的號>
```

留言用 `--kind comment`：只需要 `## Coverage` 與 `## Topics` 兩段，不需要 marker。

### 7. 建立，或補一則留言

- **開新的**：照 `idd-issue` Step 3.A 建立，type 是 `meeting`（label 照 Step 3 的 label 規則），經 `scripts/gh-egress.sh` 送出。
- **已經有討論 issue**：只寫這次**新增**的內容（先讀那張 issue 與它的留言，已經在上面的不重複），用 `/idd-comment #<那一張> --repo "$GITHUB_REPO" --type note` 補一則留言，`--repo` 是第 5 步查重用的同一個 repo：`--target` 不寫回設定，只給號碼時 `/idd-comment` 會從目前的目錄解析 repo，留言可能落到另一個 repo 的同號 issue。這是 `issue-write-back`（#424）的寫回規則：新資料用一則新留言，不改別人寫的正文。`/idd-comment` 自己經 `scripts/gh-egress.sh` 送出。

### 8. 回報

回報寫明：建立或留言的 issue 連結；涵蓋了哪幾段或哪幾張；缺了什麼；有沒有因為已經有討論 issue 而改成留言。

## `last` 不做的事

以下是封閉列舉，不得依性質相似類推：

1. 不進 multi-finding（等同帶了 `--no-multi-finding`）：多項發現留在同一張 issue 裡，不分流、不另開子議題。
2. 不跑 Step 3.B（bundle）、Step 4.5（milestone）與 Step 4.7（linked-context sister sweep）。
3. 不修改、不關閉、不留言到來源 issue。
4. 不問使用者要開新的還是補留言：已經有同一主題的討論 issue 時直接補一則留言，做完回報。

`idd-issue` 其餘的步驟照常：target 解析、隱私與 mention 檢查、label 檢查、建立之後的步驟。
