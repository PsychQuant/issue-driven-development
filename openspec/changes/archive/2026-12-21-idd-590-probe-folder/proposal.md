**GitHub-side tracker**: #590

## Why

時光機的一致性掃描在兩個 IDD 執行留下的路徑上失敗（上百層的巢狀目錄、超長的檔名），其中一個在 `~/.cache/idd-verify/` 底下：像是 reviewer 驗證「路徑過深／檔名過長」時造的探針，結束後留著。維護者 2026-12-17 決定：在 verify 給審查者的指示裡規定，臨時建的測試資料或探針只能放在這一輪的暫存資料夾，並配合 #378 在 verify 結束時刪掉。

決定寫的是「系統暫存目錄底下」，但 #743 之後一輪的目錄在 `~/.cache/idd/verify/`，正是時光機會掃的地方。所以探針另有一個位置：`new` 在系統暫存目錄建一個資料夾，一輪的目錄裡放一個指向它的 link `probe`，`remove` 一併刪掉。

## What Changes

- `verify-round.py new`：多建 `probe` 這個 link，指到系統暫存目錄裡一個只屬於這一輪的資料夾（名稱以這一輪的名稱開頭，裡面的標記檔寫著這一輪的名稱，一輪的目錄記下它的 device、inode 與路徑）。暫存目錄建不了資料夾時，`probe` 是一輪目錄裡的資料夾，隨 `remove` 刪掉。
- `verify-round.py remove`：先刪 link 指到的資料夾（只刪 `new` 為這一輪建的那一個：路徑、device、inode 與記下的相同，在系統暫存目錄，名稱、擁有者、標記檔都符合；已經不在算成功），再刪一輪的目錄。link 指到別處時（相對路徑、複本、搬走的資料夾）只當 link 刪掉、不刪那個資料夾、印出它的路徑、以 2 結束，一輪的目錄照樣刪。`new` 清掉 14 天沒動的一輪時，它的探針資料夾一起清。
- `skills/idd-verify/SKILL.md`：manual fan-out 的五個 lens prompt 各多一行 `Probe dir: $VERIFY_DIR/probe`；workflow 引擎的四個 lens focus 與 Devil's Advocate 的 focus 各接上同一句（引擎把 context block 包成不可信資料，放在那裡不是指示）；codex 那一席沒有檔案與命令工具，不需要。

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `idd-verify`: requirement「A round's files live in a directory of their own until the round ends」加上探針資料夾。

## Impact

- Affected specs: `idd-verify`
- Affected code:
  - Modified: `plugins/issue-driven-dev/scripts/verify-round.py`
  - Modified: `plugins/issue-driven-dev/skills/idd-verify/SKILL.md`
  - Modified: `plugins/issue-driven-dev/references/verify-round.md`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-round/test.sh`
  - Modified: `plugins/issue-driven-dev/scripts/tests/verify-scratch-paths/test.sh`
  - Modified: `plugins/issue-driven-dev/CHANGELOG.md`
