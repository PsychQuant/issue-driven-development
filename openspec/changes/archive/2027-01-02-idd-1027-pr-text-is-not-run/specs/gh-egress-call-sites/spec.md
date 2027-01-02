## ADDED Requirements

### Requirement: The texts of a pull request of idd-implement pass no shell expansion

`idd-implement` Step 5.5 SHALL take the summary of the pull request from a file whose path is filled into the block and checked there by `scripts/block-values.py`. The template of `references/pr-flow.md` SHALL take the summary, the verification and the related issues each from a here-document whose delimiter is quoted. Both SHALL read the title of an issue from GitHub into a variable. So no shell runs or replaces anything in these texts, and whoever writes them escapes nothing.

The here-document that puts the body together SHALL hold only variables and fixed text, and no unquoted here-document in a skill, a reference or a rule SHALL hold a text in braces for somebody to fill in. In the two blocks it SHALL NOT stand inside a command substitution: bash 3.2 reads a quote or a `#` there as shell code.

A summary nobody wrote SHALL stop the block with exit 1 before the push, and no pull request SHALL be opened: a path that was not filled in, a file that is not there or is empty, and a summary of white space. So SHALL each of these texts that begins with `{` and ends with `}`, which is the text of a template.

Limits: in `pr-flow.md` a line that is exactly the delimiter, `IDD_PR_TEXT`, ends the text there, and the reference says so. What the texts say is checked by `gh-egress.sh`, as before.

#### Scenario: A summary and an issue title hold what a shell would run

- **GIVEN** a summary and the title of an issue that hold code spans, `$( )`, `${ }`, quotes, backslashes and a line that is the end of another here-document, written without any escape
- **WHEN** the block of Step 5.5, or that of `pr-flow.md`, opens the pull request, in bash, in bash 3.2 or in zsh
- **THEN** nothing in these texts has run, and the pull request holds each of them character for character

##### Example: the texts reach the pull request as they were written

| Block | What is written there | In the pull request |
| --- | --- | --- |
| Step 5.5, the summary file | `` `touch ran1` ``, `"$(touch ran2)"`, `${HOME}`, `$PATH`, single quotes, `C:\new\`, a line ` # like a comment`, the lines `EOF` and `IDD_PR_TEXT`, an open `$(` and a single backtick | the same lines; no file `ran1` or `ran2` |
| Step 5.5 and `pr-flow.md`, the title on GitHub | `` Crash in `touch ran8` of $(touch ran9), "x" isn't ${HOME} or C:\new\t (half `` | the same title; no file `ran8` or `ran9` |
| `pr-flow.md`, the three texts | the lines above without `IDD_PR_TEXT`; code spans and `$( )` in the verification and in the related issues | the same |
| every other unquoted here-document of a skill, a reference or a rule | there is no `{…}` in it to fill in | |

#### Scenario: A text that nobody wrote

- **GIVEN** one of the two blocks in which a text was not filled in, or was filled in with nothing
- **WHEN** the block runs
- **THEN** it exits 1 and says which text it is, nothing is pushed, and no pull request is opened

##### Example: a text that is missing stops before the push

| Block | The text | Exit |
| --- | --- | --- |
| Step 5.5 | the block as it is written | 1; GitHub is not asked anything |
| Step 5.5 | the summary left as `'<FILE>'` | 1 |
| Step 5.5 | a file that is not there, an empty file, a file of blanks | 1 |
| Step 5.5 | a file that holds `{from issue title + Implementation Plan}` | 1 |
| `pr-flow.md` | the summary, the verification or the related issues as it is in the template | 1 |
| `pr-flow.md` | a summary of blanks | 1 |

### Requirement: idd-implement Step 5.5 pushes the branch of the work and opens one pull request for the run

The block SHALL carry its values itself: whether the caller opens the pull request, the path of Step 0.5 (`pr` or `no-pr`), every issue of the run, the repository, the folder of the work, the file with the summary and the privacy level. When one of them is missing or does not have its form, or when the default branch or the title of an issue cannot be read, it SHALL stop with exit 1 and push nothing. With the path `no-pr`, or when the caller opens the pull request, it SHALL end with 0, push nothing and ask GitHub nothing.

The branch SHALL be the one the folder is on. The block SHALL refuse the default branch, a folder that is on no branch, and a name that begins with `+` or `refs/`. It SHALL push `refs/heads/<branch>:refs/heads/<branch>`, so that a tag of the same name does not change what is pushed. When git refuses the push, the block SHALL say so and exit 1 without opening a pull request.

For one issue the title of the pull request SHALL be that of the issue, and the body SHALL begin with `Refs #N`. Two or more issues (a cluster) SHALL get one pull request: its title is `cluster: <slug> (#A #B)`, where the slug is the name of the branch without `idd/cluster-`, and its body begins with `Refs #A #B` and then has the section `## Cluster` with one line `- Refs #N — <title>` per issue.

Limit: the titles in that section are the words of the authors of the issues. A closing word in front of an issue number in one of them closes that issue when the pull request is merged; `idd-verify` Step 0.8 looks for this before the merge.

#### Scenario: A cluster of three issues

- **GIVEN** a run over #34, #36 and #38 on the branch `idd/cluster-sanitizer`
- **WHEN** the block of Step 5.5 runs
- **THEN** one pull request is opened, its title and the first line of its body name the three issues, and its body has a line with the title of each

##### Example: the title and the first lines of the pull request

| Issues | Title | The body begins with |
| --- | --- | --- |
| `34` | the title of #34 | `Refs #34`, then `## Summary` |
| `34 34` | the title of #34 | `Refs #34` |
| `34 36 38` | `cluster: sanitizer (#34 #36 #38)` | `Refs #34 #36 #38`, then `## Cluster` with `- Refs #34 — <title>`, `- Refs #36 — <title>` and `- Refs #38 — <title>`, then `## Summary` |
| `34 36 40`, and the title of #40 cannot be read | no pull request; exit 1 | |
| `#34` | no pull request; exit 1 | |

#### Scenario: The push is refused

- **GIVEN** origin has a branch of the same name with a commit of somebody else
- **WHEN** the block of Step 5.5 pushes
- **THEN** it says that the push failed and exits 1, no pull request is opened, and the commit of the other person stays

##### Example: which branch Step 5.5 pushes and when it stops

| The folder is on | Result |
| --- | --- |
| `idd/34-x`, and a tag `idd/34-x` is there too | the branch is pushed, the tag is not; the pull request is opened |
| the default branch | exit 1; nothing is pushed |
| `+main`, or `refs/heads/main` as the name of a branch | exit 1; `main` on origin does not move |
| a commit without a branch | exit 1; nothing is pushed |
| `idd/34-x`, and the default branch cannot be read | exit 1; nothing is pushed |
| `idd/34-x`, and origin refuses the push | exit 1; no pull request |
| `idd/34-x`, and `gh-egress.sh` refuses the title or the body | the exit code of the wrapper |
| `idd/34-x`, and a pull request of it is open | exit 0; nothing is pushed, no second one is opened |
| `idd/34-x`, with the path `no-pr` or with `--pr-by-caller` | exit 0; nothing is pushed, GitHub is not asked anything |
| `idd/34-x`, with the path left empty | exit 1; nothing is pushed |
