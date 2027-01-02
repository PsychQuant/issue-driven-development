# skill-section-reader Specification

## Purpose

How a session gets back the rules of one step of a skill after Claude Code compacted its context. Of each skill only the beginning is put back then, out of one budget for all skills that starts with the one used last, so the later steps of a long skill are gone, and a skill that was started early may be gone altogether.

## Requirements

### Requirement: A section of a skill can be read on its own

`scripts/skill-section.py <skill> "<text>"` SHALL print the section of the one heading that begins with the text, from that heading to the next one of the same or a higher level, as it stands in `skills/<skill>/SKILL.md` of the plugin the script belongs to, whatever the working directory is. Without a text it SHALL print the path of that file and its headings, each with its line and the size of its section in characters. It SHALL write nothing to disk.

- **The heading**: the text is compared without the `#`s of both. It SHALL end where a word or a number of the heading ends. A heading that is the text and nothing more SHALL be taken before one that only begins with it. When the text has `#`s and more than one heading is left, those of that level SHALL be taken before the others. When no heading or more than one fits, the script SHALL print no section, list the headings that there are, and exit 1.
- **A line**: `--from <line>` SHALL pick, of the headings that fit, the one whose section has the line, and the innermost one when such sections lie inside each other. The section SHALL then be printed from that line on, not from its heading. A page that does not begin at the heading SHALL begin with a line which says where it begins and where the section does.
- **What it cannot use**: for a skill, a heading, a line or other arguments that it cannot use, the script SHALL print nothing but the reason, on stderr, and exit 1 when the skill, the heading or the line is not there, and 2 for arguments of another form than these.
- **Not a heading**: a line of the frontmatter, of a fenced code block, or of a quotation. Of Markdown the script reads only headings that begin with `#`, and code blocks whose fence is the first text on its line or in a quotation. Where another form changes which headings there are, it can be wrong: a code block that begins on the line of a list item, for example, a comment of HTML, or a heading marked by the line below it. No `SKILL.md` of this plugin SHALL have such a place.
- **The folder of the plugin**: `${CLAUDE_PLUGIN_ROOT}` SHALL be printed as the path of the plugin, as Claude Code does when it loads a skill, so that a command in the section runs as it stands.
- **Pages**: a page SHALL be at most 28,000 bytes, because the Bash tool of Claude Code puts a longer output into a file; only a single line that does not fit there beside the lines of the script is printed whole. It SHALL end at the end of a line and not inside a code block, unless the block does not fit on a page beside the room that the script keeps for its own first and last line, so that a block which would just fit MAY be cut too; the first line of the next page SHALL then say so. The last line of every page but the last SHALL hold the complete command for the next one.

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
| `Phase 5` | `Phase 5c: push`, `Phase 5: release` | the section of `Phase 5: release` |
| `## Phase 3:` | `Phase 3: work`, `Phase 3 in rest mode` | the section of `Phase 3: work` |
| `### Phase 3` | `## Phase 3: work`, and in its section `### Phase 3 in rest mode` | the section of `Phase 3 in rest mode` |
| `核心` | `核心原則` | the section of `核心原則` |
| `Phase 3` | `Phase 3: work`, `Phase 3 in rest mode` | no section; both are listed; exit 1 |
| `Step 0` | `Step 0.5: the first`, `Step 0.5.1: the second` | no section; every heading of the skill is listed; exit 1 |
| `Output`, with `--from` and the line of the second one | `Output` twice | the section of the second one |
| `Phase 3`, with `--from` and the line of the first one | `## Phase 3: work`, and in its section `### Phase 3 in rest mode` | the section of `Phase 3: work`, with the other one in it |
| `Phase 3`, with `--from` and the line of the second one | the same | the section of `Phase 3 in rest mode` |

##### Example: where a page begins

- **GIVEN** a section that begins at its heading and has text below it
- **WHEN** it is read with `--from` and the line of that text
- **THEN** the first line printed says that the page begins at that line, and at which line the section begins, and the text is the second one
- **AND** with `--from` and the line of the heading, the heading is the first line printed

##### Example: what is refused

| what the script is given | result |
| --- | --- |
| a skill that the plugin does not have, also when the working directory has one of that name | the skills that there are, on stderr; exit 1 |
| a heading, with `--from` and a line outside its section | that the line is not in the section, and where the section is, on stderr; exit 1 |
| `../demo` or another text that is not the name of a skill | exit 2 |
| no skill; an empty heading; `--from` without a heading, or without the number of a line | exit 2 |

##### Example: what counts as a heading

- **GIVEN** a skill that also has a line with `#` in the frontmatter, in a quotation, in code blocks of backticks and of tildes, in an indented and in a quoted code block, in a block that holds a shorter line of its own kind, and in a block that nothing ends
- **WHEN** its headings are listed
- **THEN** none of those lines is among them, and every heading outside is, as a CommonMark parser finds them
- **AND** the size of a section counts the sections inside it, and characters, not bytes

##### Example: a section longer than a page

- **GIVEN** a section of about 24,000 bytes of text and a code block of about 27,000 bytes, another section that is one code block of about 36,000 bytes, and a third one in which one line has 27,900 bytes
- **WHEN** each is read, and then each next page with the command in the last line of the one before
- **THEN** the pages put together are the lines of the section, and none is longer than 28,000 bytes but the one that holds only the line of 27,900 bytes
- **AND** the first section has two pages, and on the second of them the code block stands from its first line on
- **AND** the first line of the second page of the other section says that the page begins inside a code block

##### Example: every section of every skill

- **WHEN** every heading that a CommonMark parser finds in every skill of this plugin is read, with all its pages
- **THEN** the pages put together are the lines of the file from that heading to the next one of the same or a higher level, and none is longer than 28,000 bytes
- **AND** the script lists these headings and no other

##### Example: random skills

- **GIVEN** 300 skills made from a fixed seed, out of headings of four levels whose texts repeat and begin alike, code blocks with fences of different kinds and lengths, quotations and long lines
- **WHEN** each is read like the skills of this plugin, each heading with `--from` and its own line
- **THEN** the same holds for each of them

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

The plugin SHALL have a SessionStart hook (`hooks/compact-skill-note.py`) that runs after a context compaction only. When skills of this plugin were started in the session, by the Skill tool or typed by the user, it SHALL print one line which names them, the one used last first, whether they are long or not, says that the section of a step SHALL be read before the step is done and not be replaced by what the summary remembers, and holds the complete command of `scripts/skill-section.py` with the installed path and how it prints one section. Nothing else of the transcript SHALL be printed: a name that is not a skill of this plugin is left out. A line of the transcript that cannot be read SHALL be left out, and the others count. In every other case it SHALL print nothing: another way of starting, no skill used, an input or a transcript that cannot be read or is not a regular file. It SHALL always exit 0, also when its line cannot be written. Of a very long transcript it MAY read the beginning and the end only, and where Python has no way to refuse a symlink (Windows), it MAY follow one.

#### Scenario: a session that used a skill of IDD is compacted

- **GIVEN** a run of `/idd-all` in which the skill itself is gone from the context after a compaction
- **WHEN** the session goes on
- **THEN** it is told that `idd-all` was used and how to read its steps

##### Example: what the hook prints

- **GIVEN** a session that started `idd-all`, `idd-diagnose`, `idd-verify` and `idd-diagnose` again
- **WHEN** the hook runs after a compaction
- **THEN** it prints one line that names `idd-diagnose`, `idd-verify` and `idd-all` in this order, and says to read the section of a step before the step is done, and how
- **AND** the command in the line, run as it is written, prints the headings of `idd-diagnose`, also when the path of the plugin has a space in it

##### Example: when the hook speaks

| the session | the hook |
| --- | --- |
| the user typed `/idd-all`, with or without `issue-driven-dev:` before the name | prints the line |
| has lines in its transcript that are not JSON or are nested very deep, before and after the one that says that `idd-list` was started | prints the line with `idd-list` |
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

---
### Requirement: The code blocks of a skill do not end early

In a `SKILL.md` of this plugin every code block SHALL be closed, and a code block that shows another one SHALL have a longer fence or one of the other kind. Otherwise the end of the inner block ends the outer one, the headings behind it count as code, and the section of a step is cut off without a sign.

#### Scenario: a step shows a comment that has a code block in it

- **GIVEN** `idd-implement`, whose Step 5 holds a command with the text of a comment, and that text shows two code blocks
- **WHEN** a session reads Step 5, Step 5.2 and Step 5.5 with `skill-section.py`
- **THEN** Step 5 is there to its end, and the other two are found

##### Example: the code blocks of every skill

- **WHEN** the code blocks that a CommonMark parser finds in every skill of this plugin are read
- **THEN** each ends with a fence
- **AND** no line in it begins a block with a language name and a fence of the same kind that is as long or longer
