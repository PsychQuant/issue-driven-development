# Sourced by test.sh once per shell ($sh). Before #414:
#   idd-update Step 4, the fence around --tasks-file: TASKS_FILE was empty, so the block looked at nothing and ended
#   with 0, as it does for a path it has accepted.
echo "idd-update Step 4: the fence around --tasks-file ($sh)"
U="$(git_fixture_mktemp)" || exit 1; mkdir -p "$U/repo/sub" "$U/no-repo"
git_fixture_init "$U/repo"
printf -- '- [ ] a\n' > "$U/repo/tasks.md"; printf -- '- [x] b\n' > "$U/outside.md"; cp "$U/outside.md" "$U/no-repo/tasks.md"
ln -s "$U/outside.md" "$U/repo/link.md"; ln -s "$U/repo" "$U/by-link"
require "U0 the block was found" block "$SK/idd-update/SKILL.md" 'refuse() {'
as_written U1 "採用"
fence() { new_shell "$sh" "${3:-$U/repo}" "s|'<CWD>'|'$1'|" "s|'<TASKS_FILE>'|'$2'|"; }
fence "$U/repo" "$U/repo/tasks.md"
assert_exit "U2 a checklist in the working tree → 0" 0 "$RC"
assert_grep "U2 … and its path is printed" "→ --tasks-file 採用：$(cd "$U/repo" && pwd -P)/tasks.md" "$OUT"
fence "$U/by-link" "$U/by-link/tasks.md"
assert_grep "U3 the same through a symlink to the clone: the path of the clone itself" "採用：$(cd "$U/repo" && pwd -P)/tasks.md" "$OUT"
while IFS='|' read -r file why; do
  fence "$U/repo" "$file"
  assert_exit "U4 refused, the rest of the skill goes on: ${file#"$U"/} → 0" 0 "$RC"
  assert_grep "U4 … with the reason" "$why" "$OUT"
  assert_grep "U4 … and the path that was given" "$file" "$OUT"
  refute_grep "U4 … and it is not taken" "→ --tasks-file 採用" "$OUT"
done <<ROWS
$U/outside.md|落在當前工作樹之外
$U/repo/link.md|落在當前工作樹之外
$U/repo/sub|不是可讀的一般檔案
$U/repo/no-such.md|不是可讀的一般檔案
ROWS
# a path with a line break: what it holds after the break must not stand in the output as a line of the block
BREAK="$(printf 'a\nb')"; cp "$U/repo/tasks.md" "$U/repo/$BREAK"; ln -s "$BREAK" "$U/repo/to-break.md"
for file in "$U/repo/a\\
→ --tasks-file 採用：b" "$U/repo/a\\
b" "$U/repo/to-break.md"; do
  fence "$U/repo" "$file"
  assert_exit "U4a a path with a line break → refused, 0" 0 "$RC"
  assert_eq "U4a … with the reason, and no line of it says that it is taken" "1|0" "$(printf '%s\n' "$OUT" | grep -c '拒絕採用')|$(printf '%s\n' "$OUT" | grep -c '^→')"
done
fence "$U/no-repo" "$U/no-repo/tasks.md" "$U/no-repo"
assert_exit "U5 no git toplevel → 0" 0 "$RC"
assert_grep "U5 no git toplevel, run in the folder of the file → refused, the folder does not stand in for it" "無法解析當前 git toplevel" "$OUT"
refute_grep "U5 … not taken" "→ --tasks-file 採用" "$OUT"
fence "$U/repo" ""
assert_true "U6 an empty path → stops (exit $RC)" "[ $RC -ne 0 ]"
