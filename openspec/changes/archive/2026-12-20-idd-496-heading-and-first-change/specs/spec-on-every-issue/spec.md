## MODIFIED Requirements

### Requirement: One way to choose the Implementation Complete comment

`scripts/spec-change.py ic --comments <file>` SHALL read the comments of an issue as GitHub's REST API returns them (one JSON array, or several arrays one after another as `gh api --paginate` prints them) and SHALL print the body of the newest comment whose `author_association` is `OWNER`, `MEMBER` or `COLLABORATOR` and whose body starts, after leading whitespace, with the marker `<!-- idd:comment type=implementation-complete -->` or with `## Implementation Complete` not directly followed by an ASCII letter, a digit, `_` or `-`. It SHALL print nothing when no comment qualifies. The author association stands in for write access: the comments API does not report a commenter's permission, and a member or collaborator can lack write access to the repository. A comment whose body is not a string is not chosen. The command SHALL exit 0 in both cases and 2, printing nothing, when the file cannot be read, is empty, is not such JSON, or nests too deeply to read. `idd-verify` and `idd-close` SHALL choose the comment with this command and with no other selection.

#### Scenario: The newest trusted comment wins

- **GIVEN** an Implementation Complete comment by the owner, and a later one by a member
- **WHEN** `spec-change.py ic` reads the comments
- **THEN** it prints the member's comment

##### Example: choosing the Implementation Complete comment

| Comments, oldest first | Printed | Exit |
| --- | --- | --- |
| an Implementation Complete by an `OWNER`, then one by a `MEMBER` | the `MEMBER`'s body | 0 |
| an Implementation Complete by a `COLLABORATOR`, then one by a `CONTRIBUTOR` | the `COLLABORATOR`'s body | 0 |
| a body that starts with the marker, by an `OWNER` | that body | 0 |
| a body that starts with a blank line and then the marker, by an `OWNER` | that body | 0 |
| an Implementation Complete, then `## Implementation Completeness review`, both by an `OWNER` | the first body | 0 |
| an Implementation Complete, then `## Implementation Complete (auto-posted …)`, both by an `OWNER` | the second body | 0 |
| a `## Diagnosis` by an `OWNER` only | nothing | 0 |
| no comments | nothing | 0 |
| two pages printed one after the other, the newest Implementation Complete on the second | the comment on the second page | 0 |
| the file does not exist | nothing | 2 |
| the file is not JSON | nothing | 2 |
| the file is empty | nothing | 2 |
| JSON nested a hundred thousand arrays deep | nothing | 2 |

### Requirement: A fix after a verify round goes through the same wrapper

A fix made after a verify round SHALL leave the specs agreeing with the behaviour on the same branch. When the fix adds or modifies a requirement, it SHALL be made as a further Spectra change of the same issue, named `idd-<N>-fix<k>` where `k` is the number of the verify round, through the same wrapper in the light form, archived before the next verify round; the next Implementation Complete comment SHALL list every change of the issue on its `**Spec**:` line. When a requirement that states the behaviour already exists with an Example, the fix SHALL add or correct the test that carries the Example's marker and needs no further change. When verify finds that a `no behaviour change` declaration does not hold, the fix SHALL create the issue's first change, named `idd-<N>-<slug>`, through the same wrapper, SHALL post an Implementation Plan whose `**Spec plan**:` line names that change before the propose, so that an interrupted run finds it, SHALL archive it before the next verify round, and the next Implementation Complete comment SHALL declare `change <name>`. A fix for a Blocking finding SHALL leave a requirement that states the property the finding showed was violated, with an Example whose test fails on the commit before the fix.

What a fix round leaves:

| Finding | Before the fix | The fix round leaves | Further change |
| --- | --- | --- | --- |
| Blocking: the behaviour is wrong and no requirement states it | no requirement | an added requirement, an Example, a test that failed before the fix | `idd-<N>-fix<k>` |
| Blocking: the behaviour is wrong; a requirement states it and has no Example | a requirement with no Example | the requirement gains an Example, and its test | `idd-<N>-fix<k>` |
| Blocking: the behaviour is wrong; a requirement and an Example state it | the test is missing or does not check it | the corrected test with the marker | none |
| a lower finding whose fix changes behaviour that no requirement states | no requirement | an added or modified requirement, an Example, a test | `idd-<N>-fix<k>` |
| HIGH: a `no behaviour change` declaration does not hold | no change | the issue's first change, archived; the next comment declares it | `idd-<N>-<slug>` |
| a finding fixed by wording in documentation only | not applicable | no spec change | none |

No executable check: whether a requirement states the violated property, and whether its test failed before the fix, are judged by the reviewers of the next verify round; the link check of the fix round's range covers the added requirement.

#### Scenario: A Blocking finding becomes a requirement with a check

- **GIVEN** verify round 2 reports as Blocking that a script exits 0 on a failed lookup, and no requirement states its exit codes
- **WHEN** the fix round runs
- **THEN** the branch gains the archived change `idd-<N>-fix2` whose requirement states the exit code, with an Example and a test that fails on the commit before the fix, and the new Implementation Complete comment lists both changes
