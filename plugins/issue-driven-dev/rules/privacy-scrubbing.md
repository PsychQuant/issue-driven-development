---
name: privacy-scrubbing
description: Mandatory repo-aware privacy-scrubbing gate every IDD skill MUST run before any GitHub issue egress (create / comment / edit)
---

# Privacy-Scrubbing Gate Rule

**The gate every IDD skill MUST pass a drafted body through BEFORE it dispatches to
GitHub via `gh issue create` / `gh issue comment` / `gh issue edit`.** The title and the body of a pull
request pass the same gate (#832): `gh-egress.sh pr-create` and `pr-edit`, never a raw `gh pr create`,
`gh pr edit` or `gh api …/pulls`.

Sibling to [`tagging-collaborators.md`](tagging-collaborators.md): both guard an
*irreversible* GitHub side effect. Tagging guards `@`-mentions; this rule guards
the leak of **local / private identifiers** into a public or third-party tracker.

## Why this rule exists

Every IDD skill ends by pushing an AI-drafted body over the **egress boundary** —
past that line the content is public, the notification is sent, the archive is
permanent, and none of it can be recalled. On a third-party clone (#192) or any
public repo, a drafted body easily carries:

- an absolute local home path (`/Users/<name>/...`, `/home/<name>/...`, `C:\Users\<name>\...`)
- a `~/.claude.json` project basename (leaks your local folder structure)
- a collaborator's real name (not public / not their consented context)
- unpublished research or internal context

This is the same privacy boundary as the global CLAUDE.md rule "third-party
verbatim content does not go to remote" — only here the leak path is the
**AI-drafted issue/comment body**, not a raw file.

## The two halves: LLM detects, a deterministic checkpoint enforces

The core tension: detection needs **semantic breadth** (private identifiers are
unbounded in form, cross-language, and personal-name-ness is contextual) — an LLM
strength and a regex dead-end. But "did the gate actually run?" cannot be left to
the AI remembering, across ~12 egress sites, long context, and unattended
`/loop`. So the two concerns are split:

| Concern | Owner | Mechanism |
|---|---|---|
| **Detection** (what is private?) | the **LLM**, semantically | this rule's self-review contract |
| **Enforcement** (did the gate run? did a literal leak slip?) | a **deterministic checkpoint** | `scripts/gh-egress.sh` wrapper |

### Detection is LLM semantic self-review — NOT a fixed pattern set (invariant)

At egress time the skill SHALL semantically inspect the drafted body and decide,
**by judgment**, whether it carries private identifiers. There is **no maintained
regex denylist, keyword catalogue, or NLP name-detector** as the detection
mechanism, and personal-name detection is LLM-semantic (understand from context
who is private) — **never** a fixed list or name-detection library.

Why not fixed detection:

- Private identifiers are unbounded and cross-language (home paths, internal
  codenames, unpublished project names, real name vs public handle…). A fixed
  regex/denylist necessarily both misses (false negative) and over-fires (flags
  the public `Tarski` as private).
- This mirrors this repo's [`.claude/rules/attribute-assessment.md`](../../.claude/rules/attribute-assessment.md):
  **"Deterministic match on a wrong feature is worse than honest AI judgment
  because it hides its mistake behind a rule."** "Is this content private?" is an
  attribute-assessment task — use AI judgment + disclosed reasoning, not keyword
  matching.
- The owner has explicitly rejected fixed detection. This rule MUST NOT introduce
  a maintained pattern set as the **primary** detector. (The wrapper's 2-item
  mechanical net below is an explicitly-bounded last-resort backstop, not the
  detector — and must not be grown into a semantic pattern set without a separate
  change.)

## Repo-visibility classification → three strictness levels

Classify the target repo's visibility, reusing the existing viewerPermission
own-vs-third-party detection (`references/config-protocol.md` §third-party
detection, #192) plus the `isPrivate` field folded into the same `gh repo view`
call (no extra round-trip):

| Level | Trigger | Gate behavior |
|---|---|---|
| **ENFORCE** | third-party — `viewerPermission ∉ {WRITE, MAINTAIN, ADMIN}` (incl. probe-fail fail-safe, #192) | **block-with-diff** — show a redaction diff, refuse dispatch until the user confirms |
| **WARN** | own + `isPrivate=false` (you have write access, repo is public) | **flag** — print a one-line concern, default **proceed** without blocking |
| **LIGHT** | `isPrivate=true` | do **not** block ordinary identifiers; still honor the CLAUDE.md "raw third-party verbatim content does not go to remote" rule |

In a Claude Code cloud session `gh repo view` is GraphQL and blocked; its 403 is not an answer about the repository. The
same fields come from `scripts/lib/gh-rest.sh repo-view --repo R --json viewerPermission,isPrivate` (#958).
`idd-edit-helper.py scrub-tier OWNER/REPO` prints the level in either place, and a permission that cannot be read is
still ENFORCE.

Adding `isPrivate` resolves the residue flagged at
`openspec/changes/archive/2027-01-02-add-third-party-clone-setup/design.md:145` — push-permission alone was a proxy
that conflated own-public with own-private; the gate can now give them different
strictness. (The *semantic* residue — "is this specific name/content private?" —
does not disappear; it is the acknowledged consequence of LLM-semantic detection,
tracked in the change's Open Question Q2.)

## ENFORCE = block-with-diff, never silent auto-redact

At ENFORCE, when a private identifier is detected:

1. show a **redaction diff** (original vs suggested redaction),
2. **refuse dispatch** until the user explicitly confirms,
3. dispatch the **confirmed** body only after confirmation.

The gate SHALL NOT silently rewrite (auto-redact) the body at any level. This
mirrors `sanitize_source_label`'s (#75) **refuse-not-strip** philosophy: a silent
body rewrite would break the audit trail, hide the AI's judgment, and rob the
user of a veto. WARN is the inverse: flag + one line, default proceed — on an
own-public repo most identifiers are acceptable and over-blocking is noise.

## Deterministic enforcement — the `scripts/gh-egress.sh` choke point

All egress routes through `bash "$CLAUDE_PLUGIN_ROOT/scripts/gh-egress.sh"
<create|comment|edit> …` instead of raw `gh issue …` (and `<pr-create|pr-edit> …` instead of raw `gh pr …`,
#832). The wrapper does two
things and **only** these:

1. **Enforce the self-review attestation.** After running the self-review above
   and resolving the strictness level, the skill passes
   `--scrub-attested <enforce|warn|light>` (the resolved level, which cannot be
   produced without having run the classification). Missing / invalid
   attestation → the wrapper **refuses dispatch** (non-zero exit). This makes the
   *existence* of the gate deterministic even though its *content* is the LLM's.
   (Q1 resolution: mechanism (a), a required per-call flag — not an env var,
   which could be left globally set and silently satisfy every dispatch.)
2. **A mechanical last-resort net** catching **only these mechanical
   items** — an absolute `/Users/<name>` home path, verbatim `~/.claude.json`
   content, and an unattested raw `@login` mention token (#117) — as
   belt-and-suspenders if the LLM misses one. It is **level-independent**
   (fires even at LIGHT: these are absolute leaks / irreversible notifications,
   not "ordinary identifiers"). It performs **no semantic pattern matching**; a
   semantically-private identifier that is not one of these mechanical items
   (e.g. an unpublished project codename) is deliberately **not** caught by the
   wrapper — that breadth is the LLM self-review's job.
3. **An email address or a `Message-ID:` header (#355), or a home path of Linux
   or Windows (#953), in a local session.**
   Shape matching, with a closed list of addresses that name nobody
   (`…@users.noreply.github.com`, `noreply@github.com`, the reserved
   documentation domains, `git@host:` with the path right after the colon, an scp-style remote). The home
   paths are `/home/<name>` and `C:\Users\<name>`, the second one with slashes
   too; written `C:/Users/<name>` it holds the macOS form, which item 2 refuses at
   every level and no flag releases. A `/home` directly after the host of a web address, or below a folder or
   a variable, does not count; a web route written alone and one in a query do, and
   so does a `/home` below a folder whose name ends outside ASCII, such as a Chinese one.
   Accounts of a CI service, a container image or the system do not count, a
   closed list, not extended by likeness: `user`, `runner`, `vsts`, `circleci`,
   `gitlab-runner`, `vscode`, `codespace`, `gitpod`, `node`, `jovyan`,
   `linuxbrew`, `public`, `default`, `runneradmin`, `vssadministrator`,
   `containeradministrator`, `containeruser`. This item
   is **level-dependent**: at ENFORCE it refuses (exit 10); at WARN and LIGHT
   the text is sent and the wrapper prints one warning. After the user confirmed
   at ENFORCE that an address or a path may be posted (block-with-diff above), pass
   it as `--email-attested <a,b>`, a path as the message names it, up to the
   account name. A cloud session keeps its own privacy line
   (exit 16, without the Windows form) and this item does not run there. It does not find every
   identifier (no UUIDs, no names, no home directory in another place, none
   glued to an option such as `cmake -S`): the self-review still comes first.

The wrapper MUST NOT grow a semantic check; the #202 D1/D2 boundary is
"mechanical token matching only". The 2→3 growth (#117 mention net) and the
3→4 growth (#272 reply tier-floor backstop — matching IDD's own metadata
marker tokens, not content) both stayed on the mechanical side of that line;
any future semantic expansion requires a separate openspec change (spec: "net
does not grow into semantic matching").

## Division of labor vs `sanitize_source_label` (#75)

Both run before egress; they do **not** overlap:

| | `sanitize_source_label` (#75) | privacy-scrubbing gate (this rule) |
|---|---|---|
| Layer | character / mention hygiene | semantic private-identifier review |
| Scope | the `<source>` **label** (footer filename / paste excerpt) | the **whole drafted body**, repo-aware |
| Does | strip C0/C1/DEL/bidi control chars; refuse `@`-mention tokens | LLM semantic self-review + strictness by repo visibility |
| Style | mechanical, deterministic | AI judgment + block-with-diff |

`sanitize_source_label` is **unchanged** — it keeps doing its control-char strip
and `@`-mention refuse on source labels. Privacy scrubbing is a **new semantic
layer on top**, not a replacement.

## Implementation contract for skill authors (no skipping)

Every IDD egress skill (`idd-issue`, `idd-comment`, `idd-edit`, `idd-diagnose`,
`idd-implement`, `idd-plan`, `idd-update`, `idd-clarify`, `idd-close`,
`idd-verify`, `idd-all-chain`, and the multi-finding Stage 4 dispatch) MUST:

1. **Reference this rule in its Step 0 Bootstrap Stage task list** (a
   `privacy_scrub_gate` task) so the self-review is a tracked, non-silent step.
2. **Resolve the strictness level once** from repo visibility (§classification),
   reusing the `gh repo view --json isFork,parent,viewerPermission,isPrivate`
   fold-in (in a cloud session `gh-rest.sh repo-view`, see above).
3. **Run the LLM semantic self-review** on the drafted body before dispatch; at
   ENFORCE, block-with-diff and get user confirmation; at WARN, flag + proceed.
4. **Route every `gh issue create/comment/edit` through
   `scripts/gh-egress.sh <verb> … --scrub-attested <level>`** — never raw
   `gh issue …`. A wrapper refusal (exit 10 to 15: 13 is the attestation, 10 and 11 the mechanical net)
   is a hard error for a single dispatch; in warn-continue batch dispatch
   (multi-finding Stage 4) it is recorded as a non-dispatched action and does
   NOT abort the remaining actions.
5. **Unattended, and the post needs a person first** (the ENFORCE confirmation,
   the reply layer-3 confirmation): do not send it. Record one line and go on —
   `references/unattended-contract.md` § Not sent (#483).

Every site goes through the wrapper. `scripts/egress-callsites.py` scans the code
blocks of the skills, references and rules, and its suite fails on a raw write.

## Reply layer-3 payload tier floor (#272)

`idd-comment --type=reply` is the only comment type that mandates verbatim
reproduction of a third party's words. Its three points-source layers carry
unequal risk: layers 1–2 (an existing comment / the issue body) re-quote
content **already on this repository's remote** — zero new exposure — while
layer 3 (**user-pasted external text**: an email, a DM, meeting notes) is the
one channel where NEW third-party verbatim content first reaches the remote.
Because the strictness level is repo-visibility-keyed, the characteristic reply
case (third-party words posted to the user's OWN repo) resolves to WARN/LIGHT
and never ENFORCE — so for layer-3 payloads the tier default is not enough:

1. **LIGHT does not apply** to a reply whose points source is user-pasted
   (marker `points-from=user-pasted`), regardless of repository visibility.
   The minimum is **WARN plus an explicit user confirmation** that the quoted
   third-party content may be pushed to the remote.
2. **Unattended contexts SHALL NOT post** such a reply: refuse with an
   explanatory notice and defer to an attended session (no human is present to
   give the confirmation the floor requires).
3. Layers 1–2 remain governed by the repository-visibility default (the floor
   binds layer 3 only — proportionality).

The floor is a **minimum, not a replacement**: the effective tier is
`max(repo-derived tier, WARN)` — a third-party repo's ENFORCE stays ENFORCE
(block-with-diff runs unchanged); confirmation never downgrades a stricter
tier. The layer-1/2 exemption presupposes the comment URL belongs to the
**destination repository**; a cross-repo comment URL is an external source and
carries the layer-3 floor (re-quoting another repo's content here is a new
cross-audience disclosure).

Deterministic backstop: `gh-egress.sh` net item 4 refuses (attestation band,
exit 13) when the drafted body carries both the `type=reply` and
`points-from=user-pasted` **token substrings** while the attested level is
`light`. Honest mechanics: the check is two raw fixed-string matches over the
whole drafted prose (fences NOT stripped — fenced content still reaches the
remote, and stripping would be a trivial bypass), so a body merely *discussing*
both tokens at `light` over-refuses; that friction is accepted (fail-safe,
escapable by re-attesting at `warn`), and — unlike the entity-encoded `@`
net — there is **no backtick escape hatch** for it. Item 4 is
**level-dependent** (fires only at `light`) — a tier-floor attestation check,
unlike items 1–3 which are level-independent zero-tolerance nets. It matches
token substrings from IDD's own marker vocabulary — it is not, and must not
grow into, semantic content matching. A marker-less body bypasses the backstop
by construction, and the unattended-refuse clause above is SKILL-prose-enforced
(the wrapper has no unattended signal — a deliberate boundary): the SKILL-side
confirmation step is the primary gate; the wrapper is belt-and-suspenders.
Anchor: the CLAUDE.md "raw third-party verbatim content does not go to remote"
iron rule — this floor is its mechanical enforcement for the one channel reply
opened.

## Related rules

- [`tagging-collaborators.md`](tagging-collaborators.md) — the sibling
  irreversible-GitHub-side-effect guard (`@`-mentions).
- [`.claude/rules/attribute-assessment.md`](../../.claude/rules/attribute-assessment.md)
  — why "is this private?" is AI judgment, not keyword matching.
- `references/config-protocol.md` §third-party detection — the viewerPermission +
  `isPrivate` classification this gate reuses.

## Discussion snapshots (#331)

`idd-discuss` uses `gh-egress.sh check --body-file <file> --title=<title>
--scrub-attested <level>` on the exact rendered payload immediately before its GraphQL mutation.
`check` runs the same attestation, privacy and mention nets and exits without invoking gh. It is
validation only: a pass does not supply user authorization or certify semantic correctness. No
scanner is duplicated in the Discussion publisher. Existing issue dispatch verbs are unchanged.

## Markdown boundary parser (#332)

The common egress wrapper delegates code-region recognition to the maintained parser pinned in
`scripts/requirements-egress.txt` (markdown-it-py 4.0.0 and linkify-it-py 2.0.3). It does not infer inert code from an
awk/sed delimiter toggle. Raw non-code source, including entities and conservatively handled
unsupported/mapping-ambiguous syntax, remains subject to the existing mention checks. Missing or
unsupported parser dependencies and parse failures refuse dispatch; install the requirements
with the same Python interpreter used by `gh-egress.sh`. This is a runtime prerequisite for all
issue and Discussion egress, not only a test dependency.

Source fidelity is part of this boundary: body files containing NUL are rejected before Bash
command substitution can alter their bytes. Each body argument is parsed independently so one
argument's fence cannot exempt another argument's mentions. The existing URL exemption stops at
GFM's `<` boundary; following raw or encoded mentions remain visible to the gate.

URL exemptions use maintained link recognition on the original inline source, with conservative
GFM prefix and complete hostname checks, before code removal. Unsupported or ambiguous contexts
remain in the scan; there is no post-processing regex that globally deletes URL-shaped strings.
This deliberately prefers refusal over granting an exemption to a merely URL-like prefix.

The retained mention surface is checked again using standard-library character-reference decoding
with source-origin flags. If the decoded at-sign or any ASCII login character comes from an entity,
dispatch is refused even when a prefix or full login is attested. This check runs after code/URL
exemptions, never re-parses the retained surface as Markdown, and never joins across fragment lines.
Decoder absence/inconsistency refuses dispatch. No entity-name or person-name denylist is maintained.

Zero-length character-reference decodings retain deletion offsets; a deletion inside a reconstructed
mention refuses dispatch too. Removing an encoded separator must not erase its provenance. Table
inline code remains a documented conservative scan context; use a standalone fenced block for
literal examples rather than treating an unsuccessful exemption as notification authorization.
