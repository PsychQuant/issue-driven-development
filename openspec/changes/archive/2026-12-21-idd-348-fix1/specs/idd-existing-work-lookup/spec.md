## MODIFIED Requirements

### Requirement: One helper SHALL answer whether work already exists for an issue

A script `scripts/check-existing-work.sh <owner/repo> <issue-number>...` SHALL return, for every issue number given, a verdict and the list of evidence it found, as JSON on stdout. It SHALL fetch the open PRs, the merged PRs and the remote branches once for the whole call and match every issue on the client side. It SHALL be the only implementation of the question "does work already exist for issue N" (the evidence kinds and the verdict): no calling skill SHALL carry its own matcher for "which PR addresses issue N". The exit status SHALL be 0 whenever a result was produced, including a result whose verdict is `unknown`, 1 when no result could be produced at all, and 2 for a usage error.

The rule for whether a text references `#N` has two layers, mentioned and declared, and SHALL have one definition: the module `scripts/lib/issuerefs.py`. The helper SHALL import it and SHALL NOT define the pattern itself. Besides the helper, exactly three programs import the module directly, and this list SHALL NOT be extended by analogy: `scripts/pr-ref-index.py`, which sorts the open PRs of a whole `idd-list` listing into declared and mentioned (requirement "The idd-list index SHALL use the same matching rule"); `scripts/issue-ref.py`, which prints the same rule as a pattern for `git log -E --grep`; and `scripts/marketplace-members.py`, which looks up the commits of an issue to narrow the plugins to sync (both: requirement "A commit lookup for an issue SHALL use the bounded pattern"). None of them asks a question about existing work; for that, `idd-list` calls the helper like every other skill. When the module cannot be loaded the helper SHALL exit 1 with nothing on stdout and name the module on stderr, so that its callers read the result as `unknown`.

#### Scenario: Several issues in one call

- **WHEN** the helper is called with three issue numbers
- **THEN** the PR lists and the branch list SHALL be fetched once, not once per issue
- **AND** the JSON SHALL contain one entry per issue number

#### Scenario: A caller needs the matching rule

- **WHEN** a skill other than the helper needs to know whether work already exists for an issue
- **THEN** it SHALL call the helper and SHALL NOT embed its own pattern

#### Scenario: The idd-list index sorts the PRs of a listing

- **WHEN** `scripts/pr-ref-index.py` decides which open PR declares which listed issue
- **THEN** it SHALL import `scripts/lib/issuerefs.py` and SHALL NOT embed its own pattern

#### Scenario: The module is missing

- **WHEN** the helper runs and `scripts/lib/issuerefs.py` cannot be loaded
- **THEN** it SHALL exit 1, print nothing on stdout and name `issuerefs.py` on stderr

### Requirement: A commit lookup for an issue SHALL use the bounded pattern

A step that looks for the commits that reference issue N SHALL run `git log -E --grep` with the pattern that `scripts/issue-ref.py N` prints, which is `scripts/lib/issuerefs.py`'s rule for `#N` as a POSIX extended expression: nothing of A-Z, a-z, 0-9, `_`, `/` or `-` right before `#`, and no digit right after N, on any line of the message. `scripts/issue-ref.py` SHALL refuse anything that is not an issue number (1 to 9 digits, no leading zero) with exit 2 and nothing on stdout, and a step SHALL NOT run the lookup when the pattern could not be built, since an empty `--grep` matches every commit. The steps are this closed list: `idd-update` Step 3, `idd-close` Step 1 and Step 1.6 (with `scripts/close-final-state.py`, which reads its pattern as an extended expression), `idd-issue` Step 4.8, `idd-verify` Step 0.5, the report of `idd-all-chain`, `idd-report`, `idd-reorganize`, and `scripts/marketplace-members.py`, which takes the same pattern from the module. No lookup is exempt. The check of `idd-verify` that a PR refs the issue SHALL compare whole lines of the PR's `#N` list.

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
