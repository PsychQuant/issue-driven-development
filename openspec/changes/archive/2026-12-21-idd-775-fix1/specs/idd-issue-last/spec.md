## MODIFIED Requirements

### Requirement: A rerun adds to the existing discussion issue

A discussion issue SHALL carry one marker line, alone on its line and outside code blocks, of the shape `<!-- idd:last v=1 sources=<numbers, sorted, comma-separated> -->`, or `sources=conversation` when no issue was named. `scripts/issue-last.py marker` SHALL print it.

Before an issue is created, `scripts/issue-last.py find` SHALL list the issues of the target repository over REST, without the search endpoint, and SHALL count as a discussion issue only one whose body holds the marker and whose author can write to the repository (author association `OWNER`, `MEMBER` or `COLLABORATOR`); a pull request is not one. With sources given, the match SHALL be the open discussion issue whose sources are exactly the ones given, the lowest number when there are several; a closed one SHALL be listed apart and SHALL NOT be the match. Without sources the helper SHALL list the open discussion issues and SHALL decide no match: whether one of them is on the same topic is the model's judgement. When the list cannot be read the helper SHALL exit 3 and nothing SHALL be created.

When a discussion issue on the same topic exists, no new issue SHALL be created: the new material SHALL be posted on it as one comment through `/idd-comment --repo <the repository the duplicate was found in> --type note` (with `--target` nothing is written back, and a bare number would let `/idd-comment` take the repository of the current directory), as the write-back rule of the `issue-write-back` capability has it for new information, without asking first, and the report SHALL say so. When it cannot be told whether a candidate is on the same topic, a new issue SHALL be created and its Coverage section SHALL link the candidate.

#### Scenario: the same issues are gathered again

- **WHEN** `/idd-issue last #61 #77 #103` is called and an open discussion issue with exactly these sources exists
- **THEN** no issue is created, one comment with the new material is posted on that issue, and the report names it

#### Scenario: the duplicate is in the target repository

- **WHEN** `/idd-issue last #61 --target them/up` runs in a clone of `mine/other` and `find` matches `them/up#200`
- **THEN** the comment is posted with `/idd-comment #200 --repo them/up`, never on `mine/other#200`

#### Scenario: a marker written by an account that cannot write

- **WHEN** the only issue that holds the marker for the sources was opened by an account without write access
- **THEN** it is not a discussion issue, and a new issue is created

#### Scenario: the list of issues cannot be read

- **WHEN** `issue-last.py find` cannot read the issues of the repository
- **THEN** it exits 3, and no issue is created and no comment is posted

##### Example: which issue is the match

| Issue | State | Author can write | Marker | Match for sources 61, 77, 103 |
| ----- | ----- | ---------------- | ------ | ----------------------------- |
| #200 | open | yes | `sources=61,77,103` | yes (the lowest number) |
| #201 | open | no | `sources=61,77,103` | no |
| #202 | closed | yes | `sources=61,77,103` | no, listed as closed |
| #203 | open | yes | `sources=conversation` | no |
| #204 | open | yes | the marker only inside a code block | no |
| #205 | open | yes | `sources=61,77` | no (the match for 61, 77) |
| #207 | a pull request | yes | `sources=61,77,103` | no |
| #208 | open | yes | the marker after other text on its line | no |
| #209 | open | yes | `sources=61,77,103` | no (#200 is lower) |
