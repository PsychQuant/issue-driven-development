# skill-section-reader Specification

## Purpose

How a session gets back the rules of one step of a skill after Claude Code compacted its context. Of each skill only the beginning is put back then, out of one budget for all skills that starts with the one used last, so the later steps of a long skill are gone, and a skill that was started early may be gone altogether.

## Requirements

### Requirement: A section of a skill can be read on its own

`scripts/skill-section.py <skill> "<text>"` SHALL print the section of the one heading that begins with the text, from that heading to the next one of the same or a higher level, as it stands in `skills/<skill>/SKILL.md` of the plugin the script belongs to, whatever the working directory is. Without a text it SHALL print the path of that file and its headings, each with its line and the size of its section. It SHALL write nothing to disk.

- **The heading**: the text is compared without the `#`s of both. It SHALL end where a word or a number of the heading ends. A heading that is the text and nothing more SHALL be taken before one that only begins with it. When no heading or more than one fits, the script SHALL print no section, list the headings that there are, and exit 1. `--from <line>` picks the section that has the line.
- **Not a heading**: a line of the frontmatter, of a fenced code block, or of a quotation.
- **The folder of the plugin**: `${CLAUDE_PLUGIN_ROOT}` SHALL be printed as the path of the plugin, as Claude Code does when it loads a skill, so that a command in the section runs as it stands.
- **Pages**: a page SHALL be at most 28,000 bytes, because the Bash tool of Claude Code puts a longer output into a file; only a single line that is longer than that is printed whole. It SHALL end at the end of a line and not inside a code block, unless the block alone is longer than a page; the next page SHALL then begin with a line that says so. The last line of every page but the last SHALL hold the complete command for the next one.

#### Scenario: a later step is needed after a compaction

- **GIVEN** a session whose context was compacted, in which only the beginning of `idd-all` is left
- **WHEN** it runs `skill-section.py idd-all "Phase 4"`
- **THEN** it has the rules of Phase 4 as they stand in the file, without the rest of the skill

##### Example: which section a text names

| text | headings of the skill | result |
| --- | --- | --- |
| `Step 0.5` | `Step 0.5: the first`, `Step 0.5.1: the second` | the section of `Step 0.5: the first` |
| `Phase 2` | `Phase 2b`, `Phase 2` | the section of `Phase 2` |
| `Report` | `Report`, `Report and close` | the section of `Report` |
| `## Phase 3:` | `Phase 3: work`, `Phase 3 in rest mode` | the section of `Phase 3: work` |
| `核心` | `核心原則` | the section of `核心原則` |
| `Phase 3` | `Phase 3: work`, `Phase 3 in rest mode` | no section; both are listed; exit 1 |
| `Step 0` | `Step 0.5: the first`, `Step 0.5.1: the second` | no section; every heading of the skill is listed; exit 1 |
| `Output`, with `--from` and the line of the second one | `Output` twice | the section of the second one |

##### Example: what counts as a heading

- **GIVEN** a skill that also has a line with `#` in the frontmatter, in a quotation, in code blocks of backticks and of tildes, in an indented and in a quoted code block, in a block that holds a shorter line of its own kind, and in a block that nothing ends
- **WHEN** its headings are listed
- **THEN** none of those lines is among them, and every heading outside is

##### Example: a section longer than a page

- **GIVEN** a section of about 24,000 bytes of text and a code block of about 12,000 bytes, and another section that is one code block of about 36,000 bytes
- **WHEN** each is read, and then each next page with the command in the last line of the one before
- **THEN** the pages put together are the lines of the section, and none is longer than 28,000 bytes
- **AND** the first section has two pages, and the second of them begins with the first line of the code block
- **AND** the second page of the other section begins with a line that says it begins inside a code block

##### Example: every section of every skill

- **WHEN** every heading of every skill of this plugin is read, with all its pages
- **THEN** the pages put together are the lines of the file from that heading to the next one of the same or a higher level, and none is longer than 28,000 bytes

---
### Requirement: A long skill says at its top how to get a section back after a compaction

Every `SKILL.md` of this plugin with more than 50,000 characters SHALL have, as the first paragraph under its title, where it is still there after a compaction, a paragraph which says that after a compaction only the beginning of the file is left, that the section of a step SHALL be read before the step is done and not be replaced by what the summary remembers, and which command reads a section of this skill.

#### Scenario: the later steps are gone

- **GIVEN** a session in which `idd-close` stands only up to Step 1.55
- **WHEN** it goes on with Step 1.6
- **THEN** the paragraph at the top tells it to read that section first, and how

##### Example: the skills longer than 50,000 characters

- **WHEN** the skills of this plugin are read
- **THEN** each one with more than 50,000 characters has the paragraph directly under its title
- **AND** the command in it names that skill and, run as it is written, prints a section

---
### Requirement: After a compaction the session is told which skills to read back

The plugin SHALL have a SessionStart hook (`hooks/compact-skill-note.py`) that runs after a context compaction only. When skills of this plugin were started in the session, by the Skill tool or typed by the user, it SHALL print one line which names them, the one used last first, whether they are long or not, and holds the complete command of `scripts/skill-section.py` with the installed path. Nothing else of the transcript SHALL be printed: a name that is not a skill of this plugin is left out. In every other case it SHALL print nothing: another way of starting, no skill used, an input or a transcript that cannot be read or is not a regular file. It SHALL always exit 0. Of a very long transcript it MAY read the beginning and the end only.

#### Scenario: a session that used a skill of IDD is compacted

- **GIVEN** a run of `/idd-all` in which the skill itself is gone from the context after a compaction
- **WHEN** the session goes on
- **THEN** it is told that `idd-all` was used and how to read its steps

##### Example: what the hook prints

- **GIVEN** a session that started `idd-all`, `idd-diagnose`, `idd-verify` and `idd-diagnose` again
- **WHEN** the hook runs after a compaction
- **THEN** it prints one line that names `idd-diagnose`, `idd-verify` and `idd-all` in this order
- **AND** the command in the line, run as it is written, prints the headings of `idd-diagnose`, also when the path of the plugin has a space in it

##### Example: when the hook speaks

| the session | the hook |
| --- | --- |
| the user typed `/idd-all`, with or without `issue-driven-dev:` before the name | prints the line |
| one line of the transcript is not JSON, another says that `idd-list` was started | prints the line with `idd-list` |
| began in another way than by a compaction | prints nothing |
| used no skill of this plugin, or one of another plugin with the same name | prints nothing |
| names a skill that this plugin does not have | prints nothing |
| only mentions `/idd-all`, in a message, an attachment, a tool result or an answer | prints nothing |
| used a skill in a subagent only | prints nothing |
| has a transcript that is missing, empty, a symlink, a pipe or a folder | prints nothing |
| gave the hook an input that is not JSON or has no path in it | prints nothing |

##### Example: where the hook is wired

- **WHEN** `hooks/hooks.json` is read
- **THEN** the hook stands there once, on SessionStart with the matcher `compact`
