**GitHub-side tracker**: #376

## Problem

`check-existing-work.sh` 看不到一個做了 issue N 的事、卻沒有寫 `#N` 的 PR。規格寫了證據不含內容相似，但沒有寫這是永久不做，也沒有寫理由，所以同一個問題會再被提出來。

## Root Cause

- #366 把這件事留給人判斷，只記成 residue，沒有寫進規格。

## Proposed Solution

- 照 2026-12-17 的決定，在 requirement「Evidence kinds SHALL be a closed list and SHALL NOT include content similarity」加一句明文的非目標與理由。

## Non-Goals

- 不改程式：它已經是這樣。

## Success Criteria

- 規格寫明不依內容相似、也不依改到同一個檔案判斷，以及為什麼。

## Impact

- Affected specs: `idd-existing-work-lookup`
- Affected code: (none)
