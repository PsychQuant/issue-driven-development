## MODIFIED Requirements

### Requirement: A body that could not be read is not written back

A step that reads an issue body or a comment, adds a block and writes the whole text back SHALL NOT write when the read failed. The exit status of the read decides, not the text: an empty body was read and SHALL be written, and what a failed read printed SHALL NOT be taken for the body. The step SHALL print one line that says the block was not written, and the run SHALL go on. The text SHALL be read in the same call that writes it, not taken from an earlier step: what was written in between would be lost. The four code blocks of the Example below SHALL behave as it says.

#### Scenario: The Diagnosis comment cannot be read back

- **WHEN** the audit block of `idd-diagnose` Step 3.4 runs and `gh api` exits with a code other than 0
- **THEN** `gh-egress.sh` is not called, one line on stderr says that the audit was not written, the block exits 1, and the Diagnosis comment is unchanged

##### Example: a body that could not be read is not written back

| Block | Read | Exit | Result |
| --- | --- | --- | --- |
| `idd-diagnose` Step 3.4 E | gh fails, and prints an error as JSON on stdout | 1 | nothing is written; stderr: `讀不到原本的留言` |
| `idd-diagnose` Step 3.4 E | an empty comment | 0 | the comment is the audit |
| `idd-issue` `--parent` handler | gh fails | 1 | nothing is written; stderr names the parent |
| `idd-issue` `--parent` handler | an empty body | 0 | the body gets the entry of the child |
| `idd-issue` `--blocked-by` handler, Layer 2 | gh fails | 0 | nothing is written; stderr names the child; the native dependency is still tried |
| `idd-issue` `--blocked-by` handler, Layer 2 | the child, edited after it was created | 0 | the edit stays, the blockquote lines come before it |
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | the body | 0 | the body keeps its text and gains the placeholder |
| `idd-issue` Step 4.6, after a failed `/idd-clarify` | gh fails | 0 | nothing is written; stderr says so, and Step 4.7 follows |
