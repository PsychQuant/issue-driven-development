#!/usr/bin/env python3
"""test-claims.py — which ticked checklist items say that test work was done (idd-close Step 1.6, Pattern 1, #874).

    test-claims.py --items FILE    FILE: one ticked item per line. Prints the items that claim test work, as they are.

Exit codes: 0 done (nothing printed: no item claims it) · 2 usage, or the file is not readable UTF-8.

An item claims test work when a test word is left after the text in backticks is taken out: a command or a path there
names tests, it does not say that they were written. The words are a closed list: test, tests, regression, e2e,
coverage, 測試.

An item with a test word is not a claim only when every clause of it has one of these forms (a closed list; anything else
makes it a claim, so a wording this file does not know costs a warning and never hides a missing test):
  1. the existing tests, run or passing or unchanged, and nothing else: `跑過既有測試`, `existing tests pass unchanged`
  2. the existing tests and any text without a word for changing, when the next clause says only that nothing had to be
     changed: `既有的終止測試照這個讀法通過，不必改`
  3. no test was changed: `沒有改測試`, `測試不必改`, `no test files changed`
  4. after one of these, only that they pass or did not have to change, or the hash of a commit: `全部通過`, `commit abc1234`
So `既有測試不必改，新增一個 regression test`, `既有測試通過，多了三個案例` and `改寫 README，既有測試通過` are claims; what was
only run is written in the `**Tests**:` line of the Implementation Complete.
"""
import re
import sys

WORD = re.compile(r"(?<![A-Za-z0-9_])(?:tests?|regression|e2e|coverage)(?![A-Za-z0-9_])|測試", re.I)
CODE = re.compile(r"(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)")
LEAD = re.compile(r"^\s*(?:[-*+]\s+)?(?:\[[xX]\]\s*)?(?:\d+(?:\.\d+)*\.?\s+)?")
CLAUSE = re.compile(r"[，,、。；;：:（）()→]|\.(?=\s|$)|\s[—–-]+\s|——")

# Chinese: matched with all white space removed, so `既有 tests 通過` reads like `既有tests通過`.
ZH_TEST = r"(?:測試(?:檔案?|案例)?|tests?)"
ZH_KIND = r"(?:單元|整合|回歸|迴歸|端對端)?"
ZH_RUN = r"(?:已經?)?(?:重新|重)?(?:跑|執行)?[過了]?"
ZH_PASS = r"(?:都|全部|全數|全|仍然?|照樣|照舊|也|皆|均)*(?:通過|過)?了?"
ZH_SAME = (r"(?:都|也|皆|均|因此|所以|而且|並且|且|並)*"
           r"(?:(?:不必|不用|不需要?|無需|沒有?|未)再?(?:修改|更改|改動|變更|改|動)[過到]?|(?:維持|保持)?不變)")
ZH_OLD = r"(?:所有|全部)?的?(?:既有|現有|原有)的?"
ZH_OTHER = r"[^加增補改寫擴新建刪移除搬併]"   # a word for changing is written with one of these
ZH_WHOLE = re.compile(rf"{ZH_RUN}{ZH_OLD}{ZH_KIND}{ZH_TEST}{ZH_PASS}(?:{ZH_SAME})?|"
                      rf"(?:不必|不用|不需要?|無需|沒有?|未)(?:新增|修改|更改|改動|改|動)[過到]?(?:任何)?(?:{ZH_OLD})?{ZH_TEST}|{ZH_TEST}{ZH_SAME}", re.I)
ZH_OPEN = re.compile(rf"{ZH_RUN}{ZH_OLD}{ZH_OTHER}{{0,12}}{ZH_TEST}{ZH_OTHER}*", re.I)
ZH_UNCHANGED = re.compile(ZH_SAME)
ZH_TAIL = re.compile(rf"{ZH_PASS}(?:{ZH_SAME})?|commit[0-9a-f]{{7,40}}")

# English: matched with every run of white space as one space.
EN_OLD = r"(?:all )?(?:the |our )?existing (?:(?:unit|integration|regression|e2e|end-to-end) )?(?:tests?|test suites?)"
EN_PASS = r"(?: (?:all|still|both|also))*(?: pass(?:es|ed)?)?"
EN_SAME = (r"(?:(?:and|are|were|is|was|left|stay|stayed|remain|remained) )*"
           r"(?:unchanged|untouched|not changed|not modified|without (?:any )?changes?|with no changes?|need(?:ed|s)? no changes?)")
EN_WHOLE = re.compile(rf"(?:(?:re-?)?r[au]n )?{EN_OLD}{EN_PASS}(?: {EN_SAME})?|"
                      r"no (?:tests?|test files?|test changes?)(?: (?:were |was )?(?:changed|modified|added|needed))?", re.I)
EN_OPEN = re.compile(rf"(?:(?:re-?)?r[au]n )?{EN_OLD}{EN_PASS}", re.I)
EN_UNCHANGED = re.compile(EN_SAME, re.I)
EN_TAIL = re.compile(rf"(?:all )?pass(?:es|ed)?|{EN_SAME}", re.I)


def claims(item):
    """Does this item say that tests were written or changed?"""
    text = CODE.sub(" ", LEAD.sub("", item)).replace("*", "")
    if not WORD.search(text):
        return False
    clauses = [" ".join(c.split()) for c in CLAUSE.split(text)]
    clauses = [c for c in clauses if c]
    seen = False   # a clause about the existing tests, which a tail can follow
    for i, clause in enumerate(clauses):
        after = clauses[i + 1] if i + 1 < len(clauses) else ""
        zh, zh_after = clause.replace(" ", ""), after.replace(" ", "")
        same_after = ZH_UNCHANGED.fullmatch(zh_after) or EN_UNCHANGED.fullmatch(after)
        if (ZH_WHOLE.fullmatch(zh) or EN_WHOLE.fullmatch(clause)
                or (same_after and (ZH_OPEN.fullmatch(zh) or EN_OPEN.fullmatch(clause)))):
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
