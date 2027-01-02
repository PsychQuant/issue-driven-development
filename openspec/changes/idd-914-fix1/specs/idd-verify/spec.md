## MODIFIED Requirements

### Requirement: A review of several issues reads every one of them

When `idd-verify` is given several issues (`/idd-verify #N #M …`), it SHALL read for each of them what it reads for one: the requirements (title and body), the attachments, the record of writes outside the diff, the earlier rounds, and under the `code` profile the `**Spec**:` declaration with the checks on it. The report goes to the first issue, or to the pull request, and a section with a coverage line of its own for each issue is part of it. Step 0.5 SHALL take the list from the arguments, and SHALL stop when the list is empty although an issue was given, does not begin with the first issue, or holds anything but issue numbers: a list that lost an issue looks like a review of fewer. With `--pr` and no issue, the issues are those the pull request names. With `--pr` and issues, the issues given stay the list: a further number in the text of the pull request SHALL be asked about, and its issue is read only when the person says so.

Under the `code` profile the rules of the requirements reviewer (`verify-round.py rules`) SHALL name the issues and ask for a line `#N: X of Y` for each: how many of its requirements the change addresses. The coverage line of each section is taken from there. For one issue, for every other reviewer and under every other profile the rules SHALL be the same as without this.

The spec context SHALL hold one part for each issue, under `Issue #N`, and the devil's-advocate focus the form and the two statuses for each, with its number. An issue whose comments cannot be read is `unreadable` by itself, and the others are still read. The diff is one, so one set of review rules applies to it: the one of the strictest declaration, in the order `unreadable`, `invalid`, `change`, `no-behaviour-change`, `third-party-clone`, `legacy`, `declined`. When that is one of the first three, the rules of every seat SHALL also name the issues that declare `no behaviour change` and say that a behaviour change made for one of them is HIGH, with the definition and the four cases that go with such a declaration. When no issue was given and the declaration that applies is `third-party-clone`, `legacy` or `declined`, the block SHALL print a line that the rules about the specs are not used and for which issues of the pull request that is so, and the report carries it under `### Scope Check`: the text under review chose those issues. For one issue the spec context, the focus and the rules are what the requirement "Reviewers check behaviour against the specs" says, without a number.

#### Scenario: Two issues are reviewed together

- **WHEN** `idd-verify` is given two issues
- **THEN** each step that reads an issue reads both, and says of which one a result is

##### Example: what is read for each issue of a review

| Given | Result |
| --- | --- |
| `#80 #82 #8`: the list of Step 0.5 | 80 82 8 |
| `#42` | 42 |
| `--pr` alone: the list of Step 0.5, before the pull request is read | empty |
| `#80 #82`, and the list is empty, not filled in, begins with 82, or says `80 #82` | stops |
| `#42 --pr 9`, and the text of the pull request says `Refs #42` and `Similar to #340.` | 42; #340 is asked about |
| `#42 #340 --pr 9`, the same text | 42 340; nothing is asked |
| `--pr 9` alone, the same text | 340 42 |
| `--pr 9` alone, and its text names only #4, which has no Implementation Complete | the line `→ Spec rules: not used. …` with #4 and `legacy`; with `#4 --pr 9` there is no such line |
| `#80 #82 #8`: attachments complete for #80, missing for #82, not readable for #8 | all three are asked for; exit 2, and a line for #82 and for #8 |
| #1 declares a change that is not archived, #2 `no behaviour change` | two parts; focus `#1: declaration change, links ok, archived refuse; #2: declaration no-behaviour-change, links ok, archived pass`; the rules for a change, in either order, and the rule that a behaviour change made for #2 is HIGH |
| #2 declares `no behaviour change`, the comments of #3 cannot be read | #2 as above, #3 `unreadable` |
| one issue | one part, no number in front |

##### Example: what the requirements reviewer is asked for

| The issues | The rules |
| --- | --- |
| #7 and #8, `code` profile | those of the requirements reviewer have one rule more, with `#7: X of Y` and `#8: X of Y`, and the prompt built from them too; those of the other five are as for one issue |
| #7 alone, or not known | no such rule |
| #7 and #8, `code` profile, #8 declares `no behaviour change` and the strictest declaration is `change`, `invalid` or `unreadable` | every seat has one rule more besides: a behaviour change made for #8 is HIGH, with the definition and the four cases |
| #7 and #8, `prose` profile, where every lens takes the file of the requirements reviewer | no such rule |
