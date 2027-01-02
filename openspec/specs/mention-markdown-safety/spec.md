# mention-markdown-safety Specification

## Purpose

TBD - created by archiving change 'add-idd-discuss'. Update Purpose after archive.

## Requirements

### Requirement: Verified code boundaries only
The shared mention gate SHALL use the maintained pinned Markdown parser to recognize code regions. Unmatched inline delimiters, misleading closing-fence info strings, and GFM table boundaries SHALL NOT exempt live mention text. Ambiguous or unrepresented source SHALL remain in the scan.

#### Scenario: False fence close
- **WHEN** a fenced block contains an apparent closing delimiter with an info suffix followed by a valid closing fence and an unattested mention
- **THEN** the trailing mention remains subject to the gate and publication is refused

#### Scenario: Table divides apparent inline code
- **WHEN** a GFM table cell boundary divides backtick delimiters surrounding a mention
- **THEN** the mention is not exempted as a cross-cell code span

---
### Requirement: Original non-code bytes and conservative failure
Entity spelling and non-code source boundaries SHALL be preserved for the existing mechanical checks. Parser absence, incompatible version, or failure SHALL refuse dispatch. Code removal SHALL NOT concatenate adjacent text into a spurious URL or email exemption.

#### Scenario: Parser is missing
- **WHEN** the pinned dependency cannot be loaded
- **THEN** the helper reports the required dependency and no gh dispatch occurs

---
### Requirement: Fidelity across body sources and URL boundaries
The wrapper SHALL reject NUL-bearing body files before conversion to shell strings and SHALL parse each body source independently. URL exemptions SHALL stop at the GFM less-than boundary.

#### Scenario: Multiple body flags contain separate code delimiters
- **WHEN** an earlier body argument opens a code fence and a later body contains an unattested mention
- **THEN** the later body is checked independently and dispatch is refused

#### Scenario: NUL would change Markdown syntax in shell substitution
- **WHEN** a readable body file contains NUL bytes
- **THEN** the wrapper refuses before loading the content into a Bash variable

#### Scenario: Mention follows less-than after a URL
- **WHEN** a raw or entity-encoded mention follows `<` after an otherwise valid URL
- **THEN** the mention is not removed with the URL

---
### Requirement: Positive bounded URL exemptions
Only URL ranges identified by the maintained recognizer in the original inline source, with supported GFM prefix and complete hostname checks, SHALL be exempted. URL-like substrings with invalid prefixes or domains and ambiguous HTML/table contexts SHALL remain in the scan.

#### Scenario: Non-link URL-shaped text
- **WHEN** a body contains `xhttps://example.org/` or an underscore-bearing domain followed by an unattested mention
- **THEN** the mention remains subject to refusal rather than being deleted by a URL prefix match

---
### Requirement: Encoded account characters cannot bypass attestation
After code and qualified URL exclusions, the retained surface SHALL be decoded using the standard library while preserving entity-origin flags. A decoded mention whose at-sign or any account character originated from an entity SHALL be refused regardless of attestation. Fragment boundaries SHALL not be joined; decoder failure SHALL refuse dispatch.

#### Scenario: Only the account name is encoded
- **WHEN** a retained mention spells an account character as a decimal, hexadecimal, or named entity
- **THEN** the encoded mention is refused even if its raw prefix is attested

---
### Requirement: The scan looks for a python3 that loads the parser

`gh-egress.sh` SHALL run the mention scan with the `python3` the shell finds first. When that scan fails, the wrapper SHALL ask that interpreter whether it loads the pinned parser (`lib/mention_scan_text.py --probe`, run isolated like the scan). When it does, the wrapper SHALL refuse with exit 12 and SHALL name that interpreter: a scan that fails with a loaded parser is not retried with another interpreter. When it does not, the wrapper SHALL ask the `python3` of every later absolute entry of `PATH`, in `PATH` order and each path once, and SHALL scan again with the first one that loads the pinned parser. An interpreter whose parser is another version than the pinned one counts as one that does not load it. Entries of `PATH` that are not absolute SHALL NOT be searched.

When no `python3` loads the pinned parser the wrapper SHALL refuse with exit 12, SHALL list every interpreter it asked with what that interpreter answered, and SHALL NOT print an install command that names the bare `python3`. A call whose first scan succeeds SHALL start no additional interpreter. The other steps of the wrapper that run `python3` are not part of this requirement.

#### Scenario: The first python3 has no parser and a later one has

- **WHEN** the first `python3` on `PATH` cannot import the parser and a later `PATH` entry holds a `python3` with the pinned parser
- **THEN** the body is scanned by the later interpreter and dispatched, and an unattested mention in it is still refused with exit 11

#### Scenario: No python3 on PATH loads the parser

- **WHEN** two different `python3` are on `PATH` and neither loads the pinned parser
- **THEN** the wrapper exits 12, nothing is dispatched, and the message names both interpreters

##### Example: which python3 runs the scan

| `PATH`, in order | Result |
| --- | --- |
| one without the parser, then one with it | dispatched, nothing printed about the search |
| two without the parser, then one with it | dispatched |
| one whose parser is not the pinned version, then one with the pinned one | dispatched |
| two without the parser, no other | exit 12; both paths listed with what each said; no `python3 -m pip install` line |
| the same interpreter twice, without the parser | exit 12; listed once |
| one that loads the parser and whose scan fails, then a good one | exit 12; the first is named; nothing dispatched |
| one without the parser, no other; no attestation given | exit 13 (the attestation refusal comes first) |
| one without the parser, no other; a macOS home path in the body | exit 10 (the privacy net still answers) |

<!-- @trace
source: idd-580-scan-interpreter
updated: 2026-12-19
code:
  - plugins/issue-driven-dev/rules/privacy-scrubbing.md
  - plugins/issue-driven-dev/scripts/egress-callsites.py
  - plugins/issue-driven-dev/skills/idd-clarify/SKILL.md
  - plugins/issue-driven-dev/skills/idd-close/SKILL.md
  - plugins/issue-driven-dev/skills/idd-plan/SKILL.md
  - plugins/issue-driven-dev/skills/idd-issue/SKILL.md
  - plugins/issue-driven-dev/scripts/lib/unattended-state.sh
  - plugins/issue-driven-dev/scripts/gh-egress.sh
  - plugins/issue-driven-dev/references/external-agent-delegation.md
  - plugins/issue-driven-dev/scripts/lib/mention_scan_text.py
  - plugins/issue-driven-dev/skills/idd-all-chain/SKILL.md
  - plugins/issue-driven-dev/skills/idd-all/SKILL.md
  - plugins/issue-driven-dev/skills/idd-diagnose/SKILL.md
  - plugins/issue-driven-dev/skills/idd-verify/SKILL.md
  - plugins/issue-driven-dev/references/unattended-contract.md
tests:
  - plugins/issue-driven-dev/scripts/tests/gh-egress/test.sh
  - plugins/issue-driven-dev/scripts/tests/gh-egress-rollout/test.sh
  - plugins/issue-driven-dev/scripts/tests/mention-markdown/test_mention_markdown.py
  - plugins/issue-driven-dev/scripts/tests/unattended-state/test.sh
  - plugins/issue-driven-dev/scripts/tests/verify-scratch-paths/test.sh
-->

---
### Requirement: The logins a text already names are listed by a python3 that loads the parser

`idd-edit-helper.py existing-mentions FILE` lists the logins that a posted text names, for a write that keeps this text. It SHALL read the text with the scan `gh-egress.sh` uses. When the `python3` that runs it cannot scan the text, the first `python3` on `PATH` that loads the pinned parser SHALL do it: the absolute entries of `PATH` are asked in their order with `lib/mention_scan_text.py --probe`, as for the scan itself. When that one fails too, no further one SHALL be asked. When there is none, or the scan failed, the command SHALL print no login, print the reason on stderr and exit 1, and the step that called it SHALL write nothing.

The Python scripts that look for such a `python3` SHALL do it with one function, `find` in `scripts/lib/parser_python.py`. These are five, and the list SHALL NOT be extended by similarity: `idd-edit-helper.py existing-mentions`, `lib/summary_fold.py`, `clarity-rows.py`, `attach-upload.py`, and `diagnosis-resume.py` for `body-digest` and `stamp`. Every other Python command that needs the parser uses the `python3` that runs it, `diagnosis-resume.py check` and the splice of `idd-update` among them, and is not part of this requirement.

#### Scenario: A project's virtual environment stands first on PATH

- **GIVEN** the `.venv/bin` of a project at the front of `PATH`, with a `python3` that has no parser for Markdown
- **WHEN** one of the steps below runs, on an issue body or a Diagnosis that already names logins
- **THEN** it does what it does without this virtual environment, as long as a later `python3` on `PATH` has the parser

##### Example: what the steps write then

| Step | A later `python3` has the parser | No `python3` has it |
| --- | --- | --- |
| `idd-diagnose` Step 0.5, the answers to Clarity rows | the answers, with the logins of the body attested | nothing, and it says what is missing |
| `idd-diagnose` Step 1, the digest of the body | the same digest | no digest |
| `idd-diagnose` Step 3.4, the Vagueness Pre-check with a deferred record | both, and the summary asks a person to look at it | nothing, and it says what is missing |
| `idd-diagnose` Step 5, the stamp | the stamp | nothing, and it says what is missing |
| `idd-clarify` Step 6.5, the answers | the answers, with the logins of the body attested | nothing |

<!-- @trace
source: idd-352-fix3
updated: 2027-01-02
code:
  - plugins/issue-driven-dev/scripts/lib/parser_python.py
  - plugins/issue-driven-dev/scripts/lib/summary_fold.py
  - plugins/issue-driven-dev/scripts/idd-edit-helper.py
  - plugins/issue-driven-dev/scripts/clarity-rows.py
  - plugins/issue-driven-dev/scripts/attach-upload.py
  - plugins/issue-driven-dev/scripts/diagnosis-resume.py
  - plugins/issue-driven-dev/CHANGELOG.md
tests:
  - plugins/issue-driven-dev/scripts/tests/plain-summary/test.sh
  - plugins/issue-driven-dev/scripts/tests/clarity-rows/test.sh
  - plugins/issue-driven-dev/scripts/tests/diagnosis-resume/test.sh
  - plugins/issue-driven-dev/scripts/tests/in-place-correction/test.sh
  - plugins/issue-driven-dev/scripts/tests/attach-upload/test.sh
-->
