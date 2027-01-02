## ADDED Requirements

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
