#!/usr/bin/env python3
"""test-claims.py — which ticked checklist items say that test work was done (idd-close Step 1.6, Pattern 1, #874).

    test-claims.py --items FILE    FILE: one ticked item per line. Prints the items that claim test work, as they are.

Exit codes: 0 done (nothing printed: no item claims it) · 2 usage, or the file is not readable UTF-8.

An item claims test work in two cases.

1. A test word is left after the text in backticks is taken out: a command or a path there names tests, it does not say
that they were written. The words are a closed list: test, tests, regression, e2e, coverage, 測試. Such an item is not a
claim only when every clause of it has one of these forms, matched whole and built from closed lists of words, so a word
this file does not know makes the item a claim: it costs a warning and never hides a missing test.
  a. the existing tests, run or passing or unchanged, and nothing else: `跑過既有測試`, `existing tests pass unchanged`,
     `既有的終止測試照這個讀法通過`
  b. no test was changed: `沒有改測試`, `測試不必改`, `No test files touched`, `Tests unchanged`
  c. after one of these, only that they pass or did not have to change, how many passed, or hashes of commits:
     `全部通過`, `no changes needed`, `52 passed`, `→ commit abc1234`
So `既有測試不必改，新增一個 regression test`, `既有測試通過，多了三個案例` and `改寫 README，既有測試通過` are claims; what was
only run is written in the `**Tests**:` line of the Implementation Complete.

2. The whole text of one pair of backticks is the path of a test file or of a test directory, or a glob in one, and a word
for changing (CHANGE below, a closed list) that is not negated stands in the same clause, or in the clause next to it when
the path is a clause of its own: `新增 `tests/` 底下三個案例`, `` `tests/x/test.sh`：補三個案例 ``. An item that names such a
path and says that it failed before the change (RED below) is a claim too: only a new or changed test does that. An item
that names a test path and says neither is no claim: Step 1.6 counts it as unchecked.
"""
import re
import sys

WORD = re.compile(r"(?<![A-Za-z0-9_])(?:tests?|regression|e2e|coverage)(?![A-Za-z0-9_])|測試", re.I)
CODE = re.compile(r"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)")
LEAD = re.compile(r"^\s*(?:[-*+]\s+)?(?:\[[xX]\]\s*)?(?:\d+(?:\.\d+)*\.?\s+)?")
CLAUSE = re.compile(r"[，,、。；;：:（）()→]|\.(?=\s|$)|\s[—–-]+\s|——")

# Chinese: matched with all white space removed, so `既有 tests 通過` reads like `既有tests通過`.
ZH_TEST = r"(?:測試(?:檔案?|案例|套件)?|tests?)"
ZH_KIND = r"(?:單元|整合|回歸|迴歸|端對端|終止|unit|integration|regression|e2e)?"
ZH_RUN = r"(?:確認)?(?:已經?)?(?:重新|重)?(?:跑|執行)?[過了]?"
ZH_PASS = r"(?:都|全部|全數|全|仍然?|照樣|照舊|也|皆|均)*(?:通過|過)?了?"
ZH_VERB = r"(?:修改|更改|改動|變更|更新|調整|改|動)[過到]?"
ZH_NOT = r"(?:不必|不用|不需要?|無需|沒有?|未)"
ZH_SAME = rf"(?:都|也|皆|均|因此|所以|而且|並且|且|並)*(?:{ZH_NOT}再?{ZH_VERB}|(?:維持|保持)?不變)"
ZH_OLD = r"(?:所有|全部)?的?(?:既有|現有|原有)的?"
ZH_AS = r"(?:照(?:這個|此|新的?|原來的?|原本的?)?(?:讀法|寫法|規則|定義))?"
ZH_WHOLE = re.compile(rf"{ZH_RUN}{ZH_OLD}{ZH_KIND}{ZH_TEST}{ZH_AS}{ZH_PASS}(?:{ZH_SAME})?|"
                      rf"{ZH_NOT}(?:新增|{ZH_VERB})(?:任何)?(?:{ZH_OLD})?{ZH_TEST}|{ZH_TEST}{ZH_SAME}", re.I)
HASHES = r"(?:commits?)?(?:[0-9a-f]{7,40}(?:(?:and|與|和|&|\+)[0-9a-f]{7,40})*)?"
ZH_TAIL = re.compile(rf"{ZH_PASS}(?:{ZH_SAME})?|共?\d+[項個]?(?:測試)?(?:都|全部|全數)?通過|0[項個]?失敗|{HASHES}", re.I)

# English: matched with every run of white space as one space.
EN_OLD = r"(?:all )?(?:the |our )?existing (?:(?:unit|integration|regression|e2e|end-to-end) )?(?:tests?|test suites?)"
EN_PASS = r"(?: (?:all|still|both|also))*(?: pass(?:es|ed)?)?"
EN_VERB = r"(?:changed|modified|touched|edited|updated)"
EN_SAME = (r"(?:(?:and|are|were|is|was|left|stay|stayed|remain|remained) )*"
           rf"(?:unchanged|untouched|not {EN_VERB}|without (?:any )?changes?|(?:with |need(?:ed|s)? )?no changes?"
           r"(?: (?:(?:is|are|was|were) )?(?:needed|required|necessary|made))?)")
EN_WHOLE = re.compile(rf"(?:(?:re-?)?r[au]n )?{EN_OLD}{EN_PASS}(?: {EN_SAME})?|"
                      rf"no (?:tests?|test files?|test changes?)(?: (?:were |was )?(?:{EN_VERB}|added|needed))?|"
                      r"(?:did not|didn['’]t) (?:change|modify|touch|edit|update|add) (?:any |the )?(?:existing )?(?:tests?|test files?)|"
                      rf"(?:the )?(?:tests?|test files?) {EN_SAME}", re.I)
EN_TAIL = re.compile(rf"(?:all )?pass(?:es|ed)?|{EN_SAME}|(?:all )?\d+(?: tests?)? pass(?:ed)?|0 fail(?:ed|ures?)", re.I)

# Case 2: a path alone in its backticks (no white space in it), of a test file or below or at a test directory.
TEST_PATH = re.compile(r"(?:\S*/)?(?:tests?|__tests__|spec)/\S*|\S*/(?:tests?|__tests__)|(?:\S*/)?test_[^/\s]*|"
                       r"(?:\S*[/._-])?tests?\.[^/\s]+|\S*[a-z0-9]Tests?\.[^/\s]+|\S*[._]spec\.[^/\s]+")
ZH_CHANGE = r"(?:新檔|新\s*suite|新增|增加|補|加|寫|修改|更改|改|建|擴|刪|移除|更新|調整)"
CHANGE = re.compile(rf"{ZH_CHANGE}|\b(?:add|writ|chang|updat|extend|creat|edit|remov|delet)(?:e[ds]?|s|ed|ing|ten)?\b|\bwrote\b", re.I)
NO_CHANGE = re.compile(rf"(?:{ZH_NOT}|不)再?{ZH_CHANGE}|{ZH_CHANGE}前|\bnot (?:\w+ed|written)\b|\bno changes?\b", re.I)
RED = re.compile(r"(?:修改|實作|改)[^，,。；;]{0,12}前[^，,。；;]*失敗|不存在時失敗|換回[^，,。；;]*時失敗|在目前的[^，,。；;]*上失敗|\bfail(?:s|ed|ing)? before\b", re.I)
PATH = "\x01"   # stands for a test path that was in backticks


def clauses_of(text):
    return [c for c in (" ".join(c.split()) for c in CLAUSE.split(text)) if c]


def changes_a_test_path(text):
    """Case 2: a test path in backticks, and a word for changing that belongs to it, or that it failed before the change."""
    marked = CODE.sub(lambda m: PATH if TEST_PATH.fullmatch(m.group(2).strip()) else " ", text)
    if PATH in marked and RED.search(marked):
        return True
    clauses = [NO_CHANGE.sub(" ", c) for c in clauses_of(marked)]
    for i, clause in enumerate(clauses):
        if PATH not in clause:
            continue
        alone = not clause.replace(PATH, "").strip()
        near = clauses[max(i - 1, 0):i + 2] if alone else [clause]
        if any(CHANGE.search(c) for c in near):
            return True
    return False


def claims(item):
    """Does this item say that tests were written or changed?"""
    text = LEAD.sub("", item).replace(PATH, " ")
    if changes_a_test_path(text):
        return True
    text = CODE.sub(" ", text).replace("*", "")
    if not WORD.search(text):
        return False
    seen = False   # a clause about the existing tests, which a tail can follow
    for clause in clauses_of(text):
        zh = clause.replace(" ", "")
        if ZH_WHOLE.fullmatch(zh) or EN_WHOLE.fullmatch(clause):
            seen = True
        elif not (seen and (ZH_TAIL.fullmatch(zh) or EN_TAIL.fullmatch(clause))):
            return True
    return False


def main(argv):
    if len(argv) != 2 or argv[0] != "--items" or not argv[1]:
        print("usage: test-claims.py --items <file>", file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as fh:
            items = fh.read().split("\n")
    except (OSError, ValueError) as exc:
        print(f"test-claims: the items could not be read ({exc.__class__.__name__})", file=sys.stderr)
        return 2
    out = "".join(f"{item}\n" for item in items if claims(item))
    sys.stdout.buffer.write(out.encode("utf-8"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
