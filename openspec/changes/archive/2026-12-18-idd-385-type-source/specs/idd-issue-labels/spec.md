## ADDED Requirements

### Requirement: The type an existing issue declares is read with the same table

`scripts/issue-labels.py type-signals --repo R --issue N` SHALL read issue N over REST and print one line that says which type its labels and its body `## Type` declare. It SHALL use the table of issue types and label names of this capability read the other way, built from the same data as `resolve` and not kept as a second copy: a label whose name, without regard to letter case, is a name of a row is a type label of that row's type, and the same word as a body value is that type. So `enhancement` is `feature` and `documentation` is `docs`, for a label and for a body value. A name that is not in the table is not a type label, and a body value that is not in the table is not a signal. Only the name `meeting` gives `meeting`.

The line is `#N type signals: LABEL=… LABEL_NAMES=… BODY=… DECLARES_MEETING=… RESOLVED=…`. Every value comes from the closed sets below; no field holds text taken from the issue.

| field | values |
| --- | --- |
| `LABEL` | one of the five types · `none` (no type label) · `conflict` (type labels of two or more different types) |
| `LABEL_NAMES` | the type labels the issue carries, lower-cased, in table order, comma-separated · `-` |
| `BODY` | one of the five types · `none` (no `## Type` heading outside a code fence, or no line under it) · `out-of-set` (the first non-empty line under the heading does not begin with a word of the table) · `ambiguous` (it begins with one and names a different type before the first bracket) |
| `DECLARES_MEETING` | `yes` when a label is `meeting` or the body Type line has the word meeting · `no` |
| `RESOLVED` | see the next table |

`RESOLVED` is decided by these four rows, in this order, and by nothing else:

| condition | `RESOLVED` |
| --- | --- |
| `LABEL` is one of the five types | that type |
| otherwise, `BODY` is `bug`, `feature`, `refactor` or `docs` | that type |
| otherwise, `BODY` is `meeting` | `body-meeting` |
| otherwise | `infer` |

The leading word of the body Type line is read as `idd_diagnosis_type` reads `### Type`: after leading spaces and a run of `*`, `_` or backtick, the run of ASCII letters, which a letter, a digit, `_` or `-` must not follow. Exit status 0: the line was printed. Exit status 1: the issue could not be read; stdout is `#N type signals: unavailable` and stderr has the reason. Exit status 2: a usage error (the issue is not a number, no repository); nothing is printed and no request is made.

`idd-diagnose` Step 1 SHALL run this command before it writes `### Type` and SHALL write the type by the printed `RESOLVED`: a type is written as it is; `body-meeting` is written as `meeting` only when the body-meeting trust check of Step 1 says the issue author is trusted, and otherwise the type is inferred from the content; `infer` means the type is inferred from the content. A type inferred from the content SHALL NOT be `meeting`. When the line says `unavailable`, Step 1 SHALL run the command once more; if it still says so, the diagnosis SHALL NOT stop: the labels and the body that Step 1 already read are judged by the same table and the same rows, and the Diagnosis says that they were read by hand. The first word under `### Type` of a Diagnosis SHALL be one of `bug`, `feature`, `refactor`, `docs`, `meeting`; a label name such as `enhancement` SHALL NOT be written there.

#### Scenario: a default repository's enhancement label

- **WHEN** `idd-diagnose` runs on an issue whose only type label is `enhancement` and whose body says `## Type` / `bug`
- **THEN** the printed line has `RESOLVED=feature`, and the Diagnosis records `feature`

#### Scenario: a body that says meeting

- **WHEN** an issue has no type label and its body says `## Type` / `meeting`
- **THEN** the printed line has `RESOLVED=body-meeting`, never `RESOLVED=meeting`, and the trust check of Step 1 decides

##### Example: the type signals of an issue

| labels | body Type line | `LABEL` | `LABEL_NAMES` | `BODY` | `DECLARES_MEETING` | `RESOLVED` |
| --- | --- | --- | --- | --- | --- | --- |
| `bug` | no heading | `bug` | `bug` | `none` | `no` | `bug` |
| `enhancement`, `question` | no heading | `feature` | `enhancement` | `none` | `no` | `feature` |
| `documentation` | no heading | `docs` | `documentation` | `none` | `no` | `docs` |
| `question`, `P1` | no heading | `none` | `-` | `none` | `no` | `infer` |
| `bug` | `feature` | `bug` | `bug` | `feature` | `no` | `bug` |
| `meeting`, `bug` | no heading | `conflict` | `bug,meeting` | `none` | `yes` | `infer` |
| `enhancement`, `bug` | `refactor` | `conflict` | `bug,enhancement` | `refactor` | `no` | `refactor` |
| `enhancement`, `feature` | no heading | `feature` | `feature,enhancement` | `none` | `no` | `feature` |
| none | `enhancement` | `none` | `-` | `feature` | `no` | `feature` |
| none | `feature（enhancement）` | `none` | `-` | `feature` | `no` | `feature` |
| none | `**Bug** (regression in the docs build)` | `none` | `-` | `bug` | `no` | `bug` |
| none | `chore`; `bugfix` | `none` | `-` | `out-of-set` | `no` | `infer` |
| none | `{bug / feature / refactor / docs / meeting}` | `none` | `-` | `out-of-set` | `yes` | `infer` |
| none | `bug / feature` | `none` | `-` | `ambiguous` | `no` | `infer` |
| none | a `## Type` heading inside a code fence | `none` | `-` | `none` | `no` | `infer` |
| `meeting` | no heading | `meeting` | `meeting` | `none` | `yes` | `meeting` |
| none | `meeting` | `none` | `-` | `meeting` | `yes` | `body-meeting` |
| `bug` | `meeting` | `bug` | `bug` | `meeting` | `yes` | `bug` |
| the issue cannot be read | | stdout `#N type signals: unavailable`, exit status 1 | | | | |
| issue `7/../x` | | nothing printed, no request, exit status 2 | | | | |

- **GIVEN** an issue with the labels and the body of the row
- **WHEN** `issue-labels.py type-signals --repo R --issue N` runs
- **THEN** it prints the line with the values of the row

##### Example: Step 1 prints the signals before it writes the type

| issue | the block of `idd-diagnose` Step 1 prints |
| --- | --- |
| #11, label `enhancement`, body `bug` | `#11 type signals: LABEL=feature LABEL_NAMES=enhancement BODY=bug DECLARES_MEETING=no RESOLVED=feature` |
| #12, no label, body `meeting` | a line with `RESOLVED=body-meeting` |
| #13, labels `bug` and `meeting`, body `chore` | a line with `LABEL=conflict LABEL_NAMES=bug,meeting BODY=out-of-set DECLARES_MEETING=yes RESOLVED=infer` |
| an issue that cannot be read | `#N type signals: unavailable`, no `RESOLVED` |
| issue number `7/../x` | `type signals: unavailable`, no request |

- **GIVEN** the block is run with only the issue number, the repository and the plugin root set
- **WHEN** it runs under bash and under `zsh -f`
- **THEN** it prints what the row says
