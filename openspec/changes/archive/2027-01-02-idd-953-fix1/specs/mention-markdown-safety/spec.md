## MODIFIED Requirements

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
