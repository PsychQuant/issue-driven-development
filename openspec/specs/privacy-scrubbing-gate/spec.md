# privacy-scrubbing-gate Specification

## Purpose

TBD - created by archiving change 'add-privacy-scrubbing-gate'. Update Purpose after archive.

## Requirements

### Requirement: Privacy-scrubbing gate SHALL run before any GitHub issue egress

Every IDD skill that dispatches to GitHub via `gh issue create`, `gh issue comment`, or `gh issue edit` SHALL pass the drafted body through a repo-aware privacy-scrubbing gate BEFORE dispatch. The gate SHALL prevent local / private identifiers (absolute home paths, `~/.claude.json` project basenames, non-public collaborator real names, unpublished context) from leaking into public or third-party repos.

#### Scenario: draft with a home path in a third-party clone is gated

- **WHEN** an IDD skill is about to dispatch an issue body containing `/Users/alice/projects/foo` in a repo classified as third-party
- **THEN** the gate SHALL run before dispatch and classify the draft as containing a private identifier
- **AND** dispatch SHALL NOT proceed until the gate's outcome is resolved (see block-with-diff requirement)

#### Scenario: gate runs on all three egress verbs

- **WHEN** a skill invokes create, comment, or edit egress
- **THEN** the gate SHALL run for each of the three verbs
- **AND** no egress verb SHALL bypass the gate

---
### Requirement: Detection SHALL be LLM semantic self-review, not a fixed pattern set

The gate's detection mechanism SHALL be an LLM semantic self-review performed at egress time. The system SHALL NOT rely on a maintained regex denylist, keyword list, or NLP name-detector as the detection mechanism. Personal-name detection SHALL be handled by LLM semantic judgment (understanding from context who is private), NOT by fixed lists or name-detection libraries.

#### Scenario: detection uses semantic judgment over a drafted body

- **WHEN** the gate evaluates a drafted body
- **THEN** it SHALL instruct the AI to semantically inspect the body for private identifiers
- **AND** the classification of a token as private-or-not SHALL come from LLM judgment, not from matching against a maintained pattern set

No executable check: the review is a judgement of the model that runs the skill; the gate only proves that the step ran.

#### Scenario: no maintained private-identifier pattern set is introduced

- **WHEN** the change is implemented
- **THEN** the codebase SHALL NOT contain a maintained denylist / regex catalogue / name-detector used as the primary detection mechanism for private identifiers
- **AND** personal-name detection SHALL be documented as LLM-semantic in `rules/privacy-scrubbing.md`

---
### Requirement: A single deterministic choke-point wrapper SHALL enforce that the gate ran

All GitHub issue egress SHALL route through a single choke-point wrapper `scripts/gh-egress.sh` instead of calling `gh issue create/comment/edit` directly. The wrapper SHALL deterministically enforce that the privacy self-review step was performed before dispatch (via a required attestation), and SHALL refuse to dispatch when that attestation is absent. The wrapper SHALL NOT perform semantic pattern matching.

#### Scenario: egress without self-check attestation is refused

- **WHEN** the wrapper is invoked to dispatch an egress action but the self-review attestation is absent
- **THEN** the wrapper SHALL refuse to dispatch
- **AND** SHALL surface that the privacy self-review step must run first

#### Scenario: wrapper is the single egress call site

- **WHEN** an IDD skill needs to create/comment/edit a GitHub issue
- **THEN** it SHALL call `bash scripts/gh-egress.sh <verb> …` rather than raw `gh issue <verb> …`
- **AND** the egress logic SHALL live in the wrapper alone (call sites are pure substitutions)

#### Scenario: wrapper does not do semantic detection

- **WHEN** a body contains a semantically-private identifier that is not one of the mechanical zero-tolerance items (e.g., an unpublished project name)
- **THEN** the wrapper itself SHALL NOT flag it (semantic breadth is the LLM self-review's job)
- **AND** the wrapper's only content inspection SHALL be the mechanical last-resort net

---
### Requirement: The wrapper's mechanical net SHALL be a closed list of mechanical items

As a last-resort safety net, the wrapper SHALL refuse a small closed list of items that are matched by shape, and nothing is added to it by likeness: (1) an absolute home path of the form `/Users/<name>`; (2) a project path copied out of the user's `~/.claude.json` (the bare file name is public and is not matched); (3) an `@login` mention that was not attested; (4) a reply whose points come from pasted third-party text, attested at `light`; (5) an email address, a `Message-ID:` header, or a home path of Linux or Windows, as the capability `gh-egress-identifier-net` says. Items 1 to 3 SHALL be checked at every level. The net SHALL be a backstop, NOT the detection mechanism, and a further item SHALL need a change of its own.

#### Scenario: literal home path caught even if LLM misses it

- **WHEN** a drafted body contains `/Users/<name>` with an account name in place of `<name>`, and the LLM self-review did not flag it
- **THEN** the wrapper refuses the dispatch, at every level

#### Scenario: an ordinary body is not caught

- **WHEN** a body holds an unpublished code name, or the bare file name `.claude.json`
- **THEN** the wrapper lets it through: the self-review is what finds a code name

---
### Requirement: Repo-visibility classification SHALL drive gate strictness across three levels

The gate SHALL take its strictness from the account's permission on the target repository and from the repository's visibility, in this order: an account without write access (`viewerPermission` not `WRITE`, `MAINTAIN` or `ADMIN`), or a permission that could not be read, gives ENFORCE; write access to a private repository gives LIGHT; write access to any other gives WARN. At LIGHT the gate does not block ordinary identifiers and SHALL still honour the rule that raw third-party verbatim content does not go to a remote. Where a skill already reads the repository to tell a third-party clone, `isPrivate` is read in the same call.

#### Scenario: the level of a repository

- **WHEN** the level is resolved for a public repository of one's own, a private one, somebody else's, and one that cannot be read
- **THEN** the levels are `warn`, `light`, `enforce` and `enforce`

---
### Requirement: ENFORCE SHALL block with a redaction diff, never silent auto-redact

At ENFORCE strictness, when the gate detects a private identifier it SHALL show a redaction diff (original vs suggested redaction) and refuse dispatch until the user confirms. The gate SHALL NOT silently modify (auto-redact) the body. This mirrors the existing `sanitize_source_label` (#75) refuse-not-strip philosophy.

#### Scenario: ENFORCE shows diff and blocks

- **WHEN** the gate at ENFORCE detects a private identifier
- **THEN** it SHALL display a redaction diff and refuse dispatch
- **AND** SHALL wait for explicit user confirmation before any dispatch

#### Scenario: no silent auto-redaction

- **WHEN** the gate detects a private identifier at any strictness level
- **THEN** it SHALL NOT silently rewrite the body and dispatch
- **AND** any redaction SHALL be surfaced to the user (diff at ENFORCE, flag at WARN) rather than applied invisibly

#### Scenario: user confirmation allows dispatch

- **WHEN** the user reviews the ENFORCE redaction diff and confirms
- **THEN** dispatch SHALL proceed with the confirmed body

In an unattended run nobody can confirm, and the post is not sent (capability `gh-egress-call-sites`).

No executable check: showing the difference and waiting for the answer are steps of the model that runs the skill.

---
### Requirement: Privacy-scrubbing contract SHALL live in a shared home separate from sanitize_source_label

The privacy-scrubbing policy SHALL be kept in `rules/privacy-scrubbing.md` (sibling to `rules/tagging-collaborators.md`), with the `scripts/gh-egress.sh` wrapper as its enforcement. It SHALL define the three levels, the self-review and the block with a difference. `sanitize_source_label` keeps its own work, control characters and `@` mentions in source labels; the gate is a layer on top of it, not a replacement.

#### Scenario: policy rule exists as a sibling rule

- **WHEN** a skill needs the policy
- **THEN** it reads `rules/privacy-scrubbing.md`, which holds the three levels and names what `sanitize_source_label` does instead

---
### Requirement: Every egress site SHALL go through the wrapper

Every skill that creates, comments on or edits an issue SHALL call `scripts/gh-egress.sh` and not `gh issue`, and SHALL name `rules/privacy-scrubbing.md` or its gate step. Which lines count, and which stay raw on purpose, is the subject of the capability `gh-egress-call-sites`.

#### Scenario: a skill is about to post

- **WHEN** the shipped skills, references and rules are scanned
- **THEN** no code block holds a raw write of an issue body or a comment
