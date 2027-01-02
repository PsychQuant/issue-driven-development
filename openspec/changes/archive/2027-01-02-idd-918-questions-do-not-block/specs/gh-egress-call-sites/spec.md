## MODIFIED Requirements

### Requirement: Unattended, a post that needs a person first is not sent

In an unattended run, a post that needs a person's answer before it may be sent SHALL NOT be sent without it (a run of `idd-all` asks for it as a question of the run, capability `run-questions`; without a question list nothing is asked), SHALL be recorded as one line, and SHALL NOT stop the run. "Needs a person first" is a closed list of two cases, not extended by likeness: (1) the privacy self-review at the `enforce` level found text to redact, which `rules/privacy-scrubbing.md` sends only after the user confirms; (2) a reply whose points come from text the user pasted, which needs the user's explicit consent. The run SHALL NOT attest a level it did not review, SHALL NOT attest a lower level, and SHALL NOT fall back to a raw `gh` call to get the post through.

`scripts/lib/unattended-state.sh` SHALL provide `record_not_sent <repo_root> <what> <why>`, which appends `Not sent: <what> — <why>` on one line and refuses (exit 2) an empty `<what>`, and `list_not_sent <repo_root>`, which prints the lines and prints nothing when there are none. `mark_unattended` SHALL empty the list and `clear_unattended` SHALL remove it. `idd-all` (Phase 6) and `idd-all-chain` (Phase 4) SHALL print the lines of `list_not_sent` before they clean up. The other refusals of `gh-egress.sh` (exit 10 to 15) and the cloud-session exits 16 and 17 are outside this requirement.

#### Scenario: An enforce-level review finds something in an unattended run

- **WHEN** an unattended run is about to comment on a third-party repository and its self-review finds a collaborator's name to redact
- **THEN** the comment is not sent, `record_not_sent` adds one line that names the action and its target and not the text, the run goes on, and the final report prints that line

##### Example: what an unattended run does with a post that needs a person

| Calls, in order | `list_not_sent` prints |
| --- | --- |
| none | nothing |
| `mark_unattended`; `record_not_sent R "comment on #12" "enforce: the review found text to redact"`; `record_not_sent R` with a two-line `<what>` and a reason | two lines, in order, each on one line |
| then `record_not_sent R "" "why"` | exit 2; still two lines |
| then `record_not_sent R "edit of #14" ""` | a third line ending in `no reason given` |
| then `mark_unattended` again | nothing |
| `record_not_sent`, then `clear_unattended` | nothing; the file is gone |
