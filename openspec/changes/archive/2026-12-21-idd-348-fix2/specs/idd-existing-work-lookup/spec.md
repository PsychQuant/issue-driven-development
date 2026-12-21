## MODIFIED Requirements

### Requirement: A commit lookup for an issue SHALL use the bounded pattern

A step that looks for the commits that reference issue N SHALL run `git log -E --grep` with the pattern that `scripts/issue-ref.py N` prints, which is `scripts/lib/issuerefs.py`'s rule for `#N` as a POSIX extended expression: nothing of A-Z, a-z, 0-9, `_`, `/` or `-` right before `#`, and no digit right after N, on any line of the message. `scripts/issue-ref.py` SHALL refuse anything that is not an issue number (1 to 9 digits, no leading zero) with exit 2 and nothing on stdout, and a step SHALL NOT run the lookup when the pattern could not be built, since an empty `--grep` matches every commit. The steps are this closed list: `idd-update` Step 3, `idd-close` Step 1 and Step 1.6 (with `scripts/close-final-state.py`, which reads its pattern as an extended expression), `idd-issue` Step 4.8, `idd-verify` Step 0.5, the report of `idd-all-chain`, `idd-report`, `idd-reorganize`, and `scripts/marketplace-members.py`, which takes the same pattern from the module. No lookup is exempt. The check of `idd-verify` that a PR refs the issue SHALL compare whole lines of the PR's `#N` list. When `idd-verify` is given no input it SHALL NOT turn a count of matches into a range: `scripts/issue-ref.py --range --base <default branch> N` SHALL print `HEAD~K..HEAD` only when the commits of that range are exactly the K commits that reference `#N`, SHALL print nothing (exit 0) when no commit references it, and SHALL exit 3 with nothing on stdout when they are not the last commits of HEAD; `idd-verify` SHALL then stop and ask for `--commits`, `--since` or `--branch`.

#### Scenario: Another issue's commit came last

- **WHEN** a branch has a commit that references `#10` and, after it, one that references only `#107`, and `idd-verify #10` runs without an input
- **THEN** `issue-ref.py --range` exits 3, no range is reviewed, and the user is asked to name the input

#### Scenario: A smaller issue number

- **WHEN** a repository has commits that reference `#10`, `#107` and `owner/repo#10`, and a step looks up the commits of issue 10
- **THEN** it finds the commit that references `#10` and neither of the others

##### Example: which commits reference issue 10

| Commit message | Found for issue 10 |
| --- | --- |
| `fix: the parser (#10)` | yes |
| `Refs #10 in a subject` | yes |
| `#10 at the start` | yes |
| `ends with #10.` | yes |
| a message whose third line is `Refs #10` | yes |
| `bestASR #107 unrelated` | no |
| `x#100 glued` | no |
| `cross-repo PsychQuant/other#10 mention` | no |
| `another repo#10 mention` | no |
| `a different issue #1000` | no |
