#!/usr/bin/env bash
# actionability.sh — the single shared implementation of "can this issue be
# worked on right now?" (PsychQuant/issue-driven-development#298 → #316)
#
# Source this from a skill or test runner:
#   . "$CLAUDE_PLUGIN_ROOT/scripts/lib/actionability.sh" \
#     || { echo "FATAL: missing $CLAUDE_PLUGIN_ROOT/scripts/lib/actionability.sh" >&2; exit 1; }
#
# WHY THIS FILE EXISTS
# Before #298 there were three private narrowings of the `### Complexity` field
# and they disagreed. idd-list truncated `Simple when triggered` to `Simple` and
# routed a parked issue to /idd-implement; idd-all and idd-implement produced a
# non-tier string that matched no dispatch row and was not `UNKNOWN` either, so
# the existing abort net could not catch it. One implementation, four consumers,
# no private parsing — that is the whole point of this file. The four consumers ask it
# through scripts/actionability-gate.sh, which fetches and prints (#370). Do not re-inline a
# regex in a SKILL.md; extend here instead.
#
# THE RULE (round 2, validated on all 159 real diagnoses in this repo: 159/159
# as hand-reviewed — 149 routable, 9 deferral, 1 correctly reported missing;
# 0 false positives — see /idd-diagnose #316 and the frozen corpus fixture)
#   1. strip leading/trailing markdown decoration (`**`, `` ` ``, `_`)
#   2. the value must BEGIN WITH one of  Simple | Plan | Spectra | SDD-warranted
#      (whole word; longest match first). That leading word IS the tier.
#      Everything after it — same-line rationale, a parenthetical, an em-dash
#      note, a ` via <source>` provenance suffix — is legal and ignored for
#      tier extraction. 93% of the corpus writes the tier this way; a closed
#      value domain (round 1, PR #318) would have rejected 42% of it.
#   3. scan the ENTIRE value (not just the part after the tier) for deferral
#      vocabulary:  when triggered | parking lot | deferred | 暫緩
#      (case-insensitive; hyphen/underscore/space tolerant). A hit withholds
#      the issue under its own reason, because a deferral is a legitimate
#      state — not a data defect to repair.
#
# WHAT THE FROZEN BLOCKING CORPUS DOES AND DOES NOT PROVE (verify #318 round 3)
#   scripts/tests/actionability-gate/fixtures/corpus-blocking.json holds every
#   `### Blocking` section in this repo's issue bodies — 55 rows, 54 sections
#   under CommonMark (#290's heading sits below an unclosed fence); 54 rows are
#   CLOSED issues the gate never evaluates — signal 3's live effect on
#   2026-09-07 was one issue, #316 itself. The reader agrees with the hand
#   review on 54/55 rows;
#   row #1 is an accepted false positive (an informational second bullet). Each
#   row now carries the original body, so the shared extractor — fences,
#   headings, CR — is exercised by the corpus, not bypassed by a synthesised
#   body. The corpus is a legitimate sample of producer style; it is NOT proof
#   of gate correctness on the live backlog.
#
# RISK POSTURE
#   The `parking-lot` label is the PRIMARY parked signal (human-authored,
#   mutable, removable). Deferral vocabulary is a SECONDARY high-precision net:
#   a miss falls back to pre-#298 behaviour, a false positive is a hard stop —
#   so the vocabulary stays conservative. It is a heuristic, NOT a closed
#   enumeration; do not "complete" it by analogy.
#
# REASON VOCABULARY (this one IS closed — five values)
#   complexity-unparseable | complexity-missing | complexity-deferral-marker
#   parking-lot-label      | blocking-nonempty

# ── section extraction (shared by both readers below) ────────────────────────
#
# _idd_section_lines <body> <heading-text>
#   stdout : every non-blank, non-subheading line under `### <heading-text>`,
#            in order; empty when the section is absent or empty
# _idd_section_first_line <body> <heading-text>
#   stdout : the first of those lines (the scalar-field reader)
#
#   - a trailing CR is stripped first: GitHub's web textarea submits CRLF, and
#     awk's default FS does not treat `\r` as blank, so a CRLF "empty line" has
#     NF=1 and would be taken as the value (verify #318 round-2 HIGH)
#   - heading anchored at line start, so prose mentioning "### Complexity"
#     cannot match
#   - ``` and ~~~ fences are tracked: a template example quoted inside a
#     fence is not a section (verify #318 H4)
#   - fences follow the two CommonMark rules that decide what GitHub shows:
#     a fence runs until its own closer, and an UNCLOSED fence runs to the end
#     of the body — everything below it is code, not a section. That is a producer
#     defect in the body (live instance #290: one ``` at line 8; GitHub shows
#     its `### Blocking` as code, and so does this reader), to be detected and
#     repaired in the body — surfacing it was not taken up (#336) — never patched around here. Round 4 tried
#     "odd marker count → stop tracking fences for this body": it did not
#     change #290's gate verdict, it exposed FENCED TEMPLATES as real sections
#     (a closed ``` block containing a `~~~` line; a fenced example followed
#     by one stray opener), and the state-machine variant ("stop tracking if
#     still open at EOF") failed the same shape. Any "detect imbalance → stop
#     tracking" rule is a one-key switch. Do not reintroduce one.
#   - where this line-based reader DEPARTS from markdown-it or CommonMark —
#     the list is known, not exhaustive: a line reader is not a parser, and
#     more shapes may exist. Each shape below was measured against
#     markdown-it-py 4.0.0 and (round 7) pandoc 3.10's CommonMark reader, and
#     is pinned by test as a DOCUMENTED DIVERGENCE. The two oracles are not the
#     same: markdown-it strips NBSP / U+3000 from heading text, CommonMark
#     strips only spaces and tabs (D10). Measured basis: on the snapshot of
#     2026-09-08 (243 bodies + 164 Diagnosis comments) the reader and
#     markdown-it agree on section presence, content and verdict for all 217
#     sections; none of D1–D7 occurs there, and no body of the 2026-10-06
#     snapshot (273) contains NBSP or U+3000.
#       D1 fence length is not compared — a ```` opener is closed by the first
#          ``` line, so a nested example is read as outside (either direction)
#       D2 indentation is not checked — a ``` indented 4+ spaces or by a tab
#          is indented code in CommonMark but opens a fence here; left open it
#          hides the real section below (fail-open)
#       D3 a ``` line with trailing text closes a fence here; CommonMark does
#          not count it as a closer (either direction)
#       D4 an opener whose info string contains a backtick (a paragraph line
#          that starts with an inline span written with three backticks) is
#          not a fence in CommonMark but opens one here that never closes
#          (fail-open)
#       D5 a closer indented 4+ spaces inside a fence closes it here; in
#          CommonMark it is content and the fence continues (either direction)
#       D6 a fence opened on a list-item line (`- ```…`) is not seen here; its
#          indented closer is then taken as an opener that runs to the end of
#          the body (fail-open). A fence inside a blockquote is NOT a
#          divergence: neither side reads its contents.
#       D7 an HTML comment holding a fake `### Blocking` is hidden by GitHub
#          but read here — the first matching heading wins (either direction)
#     Round 7, measured under C.UTF-8 on macOS. The awk follows the locale AND
#     the platform: on glibc + gawk (Ubuntu 24.04) NBSP is not blank, so the
#     NBSP shapes behave as under C, and `### Blocking<U+3000>` is read. The
#     D8–D10 pins take their expected value from the platform awk:
#       D8 an NBSP-indented ``` opens a fence here; both oracles read paragraph
#          text, so the section below is hidden (fail-open)
#       D9 `###<NBSP>X` / `##<NBSP>X` count as headings here; neither oracle
#          treats them as headings — `###<NBSP>Blocking` is read as the section
#          (either direction), `##<NBSP>Next` ends it early (fail-open)
#       D10 trailing NBSP / U+3000 after the heading text: `### Blocking<NBSP>`
#          is read (markdown-it agrees, CommonMark does not), `### Blocking
#          <U+3000>` is not (CommonMark agrees, markdown-it does not)
#       D11 an ATX heading indented 1–3 spaces is not read; both oracles read
#          it (fail-open)
#       D12 an ATX heading with a closing sequence (`### Blocking ###`) is not
#          read; both oracles read it (fail-open)
#     Anyone who can edit the body can also delete a blocker outright, so for
#     text the author wrote this list is an honesty statement. Third-party text
#     copied INTO a body (idd-issue --from-discussion) is held back only by its
#     per-line `>` quoting, a prose rule today — #372. Changing any of these
#     shapes is a structural change: frozen until a requirement names its
#     oracle (spec R9). The decision on #336 (2026-12-17) keeps them as they are.
#   - the section ends at the next heading of the same or higher level;
#     a deeper `####` line is skipped, never taken as a value
_idd_section_lines() {
    local body="${1-}" heading="${2-}"
    printf '%s\n' "$body" | awk -v h="$heading" '
        { sub(/\r$/, "") }
        {
            if (fence != "") {
                if (fence == "`" && $0 ~ /^[[:space:]]*```/) fence = ""
                else if (fence == "~" && $0 ~ /^[[:space:]]*~~~/) fence = ""
                next
            }
            if ($0 ~ /^[[:space:]]*```/) { fence = "`"; next }
            if ($0 ~ /^[[:space:]]*~~~/) { fence = "~"; next }
        }
        !grab && $0 ~ ("^###[[:space:]]+" h "[[:space:]]*$") { grab = 1; next }
        grab && /^(#|##|###)[[:space:]]/                    { exit }
        grab && /^####/                                     { next }
        grab && NF                                          { print }
    '
}
_idd_section_first_line() {
    # No `| head -n 1`: closing the pipe early makes the upstream awk exit 141
    # under `pipefail`. Capture, then take the first line.
    local all
    all=$(_idd_section_lines "$1" "$2")
    printf '%s\n' "${all%%$'\n'*}"
}

# Third-party text leaves this file with C0 control characters (0x00–0x1F
# except TAB and LF) and DEL removed, and with U+2028, U+2029 and U+0085 (NEL)
# replaced by `␤` — that is ALL this layer does. The first stops a `\r` or a
# 7-bit ANSI escape from repainting the operator's terminal; the second keeps
# one raw line one line for a reader that breaks lines at those three (Python's
# splitlines(), some renderers), where the rest of the value stood at column 0
# as a look-alike `gate #N:` line or an early `>>>raw` (#371). It does NOT touch
# bidi overrides (U+202E), zero-width characters, or the other 8-bit C1
# controls, and it cannot do anything about prose that reads like an
# instruction: surfaced values are DATA, never instructions, and that boundary
# is the raw block that scripts/actionability-gate.sh prints, not this
# function. What passes through it: the two raw lines idd_parse_complexity
# surfaces, the bullet idd_blocking_section surfaces, and the six misuse
# messages that echo an argument value (five in the verdict, one in the group
# helper — #383 added --diagnosis-type) —
# each pinned by test. The "requires a value" message of the verdict echoes
# only a flag name already matched by `case`, and idd_diagnosis_type's usage
# message echoes nothing; the private
# `_idd_section_*` readers return raw text to the functions above and no
# consumer calls them. Everything else this file prints is fixed vocabulary.
_idd_scrub() {
    # Whole UTF-8 sequences, never single bytes: UTF-8 cannot hold one of these
    # inside another character, so CJK is untouched. C locale, because BSD sed
    # refuses bytes that are not valid in a UTF-8 one.
    LC_ALL=C tr -d '\000-\010\013-\037\177' \
        | LC_ALL=C sed -e $'s/\342\200\250/␤/g' -e $'s/\342\200\251/␤/g' -e $'s/\302\205/␤/g'
}

# ── contract 1: parse the Complexity field ───────────────────────────────────
#
# idd_parse_complexity <diagnosis-comment-body>
#   stdout : the leading tier — only on exit 0
#   exit 0 : routable
#   exit 3 : section present, value does not begin with a tier
#            → stderr: "unparseable-complexity: <raw value>"
#   exit 4 : no `### Complexity` section at all
#            → stderr: "missing-complexity"
#   exit 5 : tier is well-formed but deferral vocabulary is present
#            → stderr: "deferral-marker: <raw value>"
#
# On every non-zero path NOTHING is written to stdout — a consumer that
# captured a tier there could route on it, which is exactly the incident.
# The raw (undecorated) line is surfaced on 3 and 5 so the operator sees what
# the artifact actually says.
#
# Callers under `set -e` MUST use the conditional-capture shape:
#   if TIER=$(idd_parse_complexity "$BODY" 2>"$err"); then CEXIT=0; else CEXIT=$?; fi
idd_parse_complexity() {
    local body="${1-}"
    local raw

    raw=$(_idd_section_first_line "$body" Complexity)

    if [ -z "$raw" ]; then
        printf 'missing-complexity\n' >&2
        return 4
    fi

    # Strip markdown bold/italic/code decoration around the value. Diagnoses in
    # the wild write `**Spectra**`; the decoration is presentation, not value.
    local val="$raw"
    val="${val#"${val%%[![:space:]]*}"}"        # ltrim
    val="${val%"${val##*[![:space:]]}"}"        # rtrim
    val="$(printf '%s' "$val" | sed -E 's/^[*`_]+//; s/[*`_]+$//')"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"

    # Tier = leading whole word. Longest first so `SDD-warranted` is tried before
    # anything that could be its prefix; the boundary class keeps `Simpler`
    # from reading as `Simple` while letting `Spectra（…）` / `Plan — …` /
    # `Spectra**(…)` / `Plan via …` all through.
    local tier="" t
    for t in SDD-warranted Spectra Simple Plan; do
        case "$val" in
            "$t"|"$t"[!A-Za-z0-9]*) tier="$t"; break ;;
        esac
    done

    if [ -z "$tier" ]; then
        printf 'unparseable-complexity: %s\n' "$raw" | _idd_scrub >&2
        return 3
    fi

    # Deferral vocabulary anywhere in the value — including inside a
    # parenthetical or after a ` via ` suffix (verify #318 H3). Conservative on
    # purpose: see RISK POSTURE above before adding a term.
    if printf '%s\n' "$val" | grep -qiE 'when[[:space:]_-]+triggered|parking[[:space:]_-]*lot|deferred|暫緩'; then
        printf 'deferral-marker: %s\n' "$raw" | _idd_scrub >&2
        return 5
    fi

    printf '%s\n' "$tier"
    return 0
}

# ── contract 2: the three-signal gate ────────────────────────────────────────
#
# idd_actionability_verdict --complexity-exit N --parking-label yes|no --blocking-section yes|no
#                           [--diagnosis-type bug|feature|refactor|docs|meeting|unknown|none]
#   stdout : "actionable"
#            "not-actionable: <reason>[; <reason>...]"
#   exit 0 : actionable      exit 1 : not actionable      exit 2 : bad usage
#
# Pass requires ALL THREE signals clear. The `- [~]` Strategy skip marker is NOT
# an input: it is a close-time per-item disposition owned by idd-close, and
# reusing it here would answer a different question than the one being asked.
#
# Exit 2 is API misuse and MUST NOT be conflated with "not actionable" by a
# consumer — it means the consumer fed the gate garbage, not that the issue is
# parked.
#
# --diagnosis-type (#383, optional; get it with idd_diagnosis_type from the
# latest TRUSTED Diagnosis): when it is `meeting`, the Complexity signal
# contributes NO reason — the meeting type deliberately writes no tier (#57),
# so unparseable / missing / deferral there says nothing about whether the
# issue can move. --complexity-exit is still required and validated, and
# parking-lot and ### Blocking are evaluated as usual: parking a meeting is the
# label's job. `none` (no trusted Diagnosis) and every other value leave the
# verdict exactly what it was before this flag existed, so an undiagnosed issue
# stays complexity-missing whatever its body says. Passed but empty is misuse
# (exit 2) — a consumer whose lookup came back empty must not be read as "no
# type given".
#
# Why the Diagnosis and not the issue (verify r4, maintainer decision
# 2026-10-14): rounds 1-4 took the type from the issue label or, failing that,
# the issue BODY — which the issue author can rewrite at any time. An author
# could switch off the Complexity signal after a maintainer's diagnosis, or
# flip the type after implement so that later phases skipped verify, and every
# round found another way to hide a `## Type` from a markdown reader. The
# Diagnosis is written by /idd-diagnose and author-filtered by every consumer;
# the Complexity signal is read from the same text.
idd_actionability_verdict() {
    local cexit="" label="" blocking="" dtype="" dtype_set=0

    while [ $# -gt 0 ]; do
        case "$1" in
            --complexity-exit|--parking-label|--blocking-section|--diagnosis-type)
                # A value-less flag must be a named error, not an infinite loop
                # (verify #318 H1: `shift 2` on a single remaining arg fails
                # without shifting, so the loop never advanced).
                if [ $# -lt 2 ]; then
                    printf 'idd_actionability_verdict: %s requires a value\n' "$1" | _idd_scrub >&2
                    return 2
                fi
                case "$1" in
                    --complexity-exit)  cexit="$2"    ;;
                    --parking-label)    label="$2"    ;;
                    --blocking-section) blocking="$2" ;;
                    --diagnosis-type)   dtype="$2"; dtype_set=1 ;;
                esac
                shift 2
                ;;
            *)
                printf 'idd_actionability_verdict: unknown argument: %s\n' "$1" | _idd_scrub >&2
                return 2
                ;;
        esac
    done

    # Fail loud on missing or malformed input. A gate that silently treats an
    # unanswered signal as "clear" would re-open the exact hole #298 closed —
    # this is the Lazy Developer lens: the cheap path must not be the unsafe one.
    case "$cexit" in
        0|3|4|5) ;;
        *) printf 'idd_actionability_verdict: --complexity-exit must be 0, 3, 4 or 5 (got: %s)\n' "${cexit:-<empty>}" | _idd_scrub >&2; return 2 ;;
    esac
    case "$label" in
        yes|no) ;;
        *) printf 'idd_actionability_verdict: --parking-label must be yes or no (got: %s)\n' "${label:-<empty>}" | _idd_scrub >&2; return 2 ;;
    esac
    case "$blocking" in
        yes|no) ;;
        *) printf 'idd_actionability_verdict: --blocking-section must be yes or no (got: %s)\n' "${blocking:-<empty>}" | _idd_scrub >&2; return 2 ;;
    esac
    if [ "$dtype_set" -eq 1 ]; then
        case "$dtype" in
            bug|feature|refactor|docs|meeting|unknown|none) ;;
            *) printf 'idd_actionability_verdict: --diagnosis-type must be bug, feature, refactor, docs, meeting, unknown or none (got: %s)\n' "${dtype:-<empty>}" | _idd_scrub >&2; return 2 ;;
        esac
    fi

    local reasons=()
    if [ "$dtype" != "meeting" ]; then
        [ "$cexit" = "3" ]  && reasons+=("complexity-unparseable")
        [ "$cexit" = "4" ]  && reasons+=("complexity-missing")
        [ "$cexit" = "5" ]  && reasons+=("complexity-deferral-marker")
    fi
    [ "$label" = "yes" ]    && reasons+=("parking-lot-label")
    [ "$blocking" = "yes" ] && reasons+=("blocking-nonempty")

    if [ ${#reasons[@]} -eq 0 ]; then
        printf 'actionable\n'
        return 0
    fi

    local joined
    joined=$(printf '%s; ' "${reasons[@]}")
    printf 'not-actionable: %s\n' "${joined%; }"
    return 1
}

# ── contract 3: the third signal — `### Blocking` in the issue body ──────────
#
# idd_blocking_section <issue-body>
#   stdout : the first line of the `### Blocking` section that states a real
#            blocker; empty when the section is absent or every bullet is a
#            none-placeholder
#   exit 0 : always
#
# `### Blocking` is a LIST field (idd-update's template is a bullet list), so
# unlike `### Complexity` it is read per bullet: any bullet that is not a
# placeholder makes the section non-empty. Round 2 read only the first line —
# `- (none)` followed by a real `- 等 …` bullet came back empty (verify #318
# round-2, logic HIGH-1). Lines that do not start a bullet are continuations
# of the bullet above and are not judged on their own.
#
# A placeholder is judged on its LEADING TOKEN, because the producer's real
# style is "placeholder + annotation" (`- (none — 可動)`, `- (none) — closed`):
# of the 55 rows frozen in scripts/tests/actionability-gate/fixtures/
# corpus-blocking.json (54 sections under CommonMark), 48 are semantically
# empty, and round 2 — which anchored the match to the whole line — withheld
# 30 of them when it read the original bodies, #316 itself among them. The rule
# below agrees with the hand review on 54 of the 55 rows; two other candidate
# rules were tested there and rejected (one cleared every real blocker, one
# left 21 false positives). Counts measured under a UTF-8 locale.
#
# Recognised token, any case, optionally bulleted / decorated / parenthesised:
#   none · n/a · 無     followed by end of line, a closing paren, or a
#   separator (— – - , 、 : ： ;). A bare bullet or bare decoration is also
#   empty. A full stop is NOT a terminator: round 4 added `.` / `。` with no
#   corpus need (0/55 rows) and `- None. Waiting on X` / `- 無。等 #99 merge`
#   read as "no blocker" — the fail-open direction; round 5 reverted it. The
#   bare `- None.` therefore reads as a blocker (fail-closed, visible; the
#   corpus has no such row).
#
# THE RULE FOR MISSES, stated as a rule (not as examples — see
# common-spec-prose-enumeration): the leading token decides the bullet. Both
# directions follow from that and are accepted, documented, and pinned by test:
#   fail-open  : a placeholder token followed by a clause (`- (none) but
#                actually blocked by #86`, `- n/a — blocked by #99`) reads as
#                EMPTY; a real blocker written as an ordered-list item, a `+`
#                bullet, a blockquote, a table row, a `####` line or a bare
#                paragraph AFTER a placeholder bullet is a continuation and is
#                NOT read (only `-` / `*` bullets, or the section's first
#                line, are judged);
#   fail-closed: a lead-in sentence before the first bullet (`目前阻塞如下：`
#                then `- (none)`) is judged as the first line and reads as a
#                BLOCKER.
# The live corpus has zero cases of either shape. The bullet class is NOT
# widened (`- * +`, `1.`, `1)`): the corpus is insensitive to it (0/55 rows
# change, measured in verify #318 round 4), so the choice is a design judgment,
# not a measured result — it is left narrow because widening enlarges the
# fail-closed side. Decided in #336 (2026-12-17): the PRODUCER has a contract
# (idd_blocking_written, contract 5 below) and this reader gets no further
# exceptions. Do not extend this by analogy.
#
# CHANGE GATE (round 7) — the normative text is spec R9 (openspec/changes/
# add-actionability-gate/specs/actionability-gate/spec.md); in one line each:
#   (i)  VOCABULARY rules (placeholder tokens and terminators, deferral
#        vocabulary, and the locale of the greps that apply them) move only
#        toward WITHHOLDING, unless the change is a revert or every element it
#        adds is required by a measured corpus row named in the commit;
#   (ii) STRUCTURAL rules (heading, fence, bullet and section boundaries, the
#        Complexity trim, and the locale of the matchers that implement them)
#        are FROZEN until a requirement names the oracle they converge on and
#        the measured shapes they change (left frozen by the decision on #336).
# Round 6 tried a property here ("toward the markdown_it render, never toward
# clearing on the corpus, the live snapshot or a direction pin"); the round-6
# verify showed it gives no determinate answer, so it is withdrawn.
#
# Locale: multibyte characters are written as alternations, never inside a
# bracket expression (under LC_ALL=C a bracket splits into bytes and `— – 、 ：`
# turned every kana / CJK-punctuation lead byte into a separator — both
# directions flipped and the suite itself failed 3 assertions). That fixed the
# members but not the classes: `[[:space:]]` counts U+3000 / NBSP as blank in
# a UTF-8 locale and not in C, so `- none　` was empty under one and a blocker
# under the other. The two placeholder greps below therefore run as
# `LC_ALL=C command grep`: C, the same choice `_idd_scrub` makes, and `command`
# because production is not BSD grep — skills `.`-source this file in Claude
# Code's zsh, whose shell snapshot defines `grep` as a ugrep function that
# ignores LC_ALL. Consequence, pinned by VALUE in both locales and under a
# shadowing grep function: `- none　` reads as a blocker (withholding side; the
# corpus has no such row). That is the whole locale claim: the PLACEHOLDER rule
# does not depend on the environment.
# The known environment dependences of the other matchers — known, not
# exhaustive — measured in round 7 on macOS (bash under C.UTF-8 and C, the
# production zsh) and on Ubuntu 24.04 (GNU grep 3.11, gawk, mawk). The platform
# matters as much as the locale: macOS's C library classifies NBSP as blank
# under a UTF-8 locale and glibc does not; U+3000 is blank to grep on both, to
# gawk, and not to macOS's awk or mawk. With what a C-locale pin would do:
#   - deferral grep: `Simple when<U+3000>triggered` is withheld under UTF-8 on
#     both platforms and routable under C; `Plan when<NBSP>triggered` is
#     withheld only on macOS under UTF-8 — on Linux it routes in any locale. A
#     C pin makes both routable everywhere measured (#298's incident) — refused
#     by (i), and by the U+3000 direction pin in the test;
#   - bullet detector: `- (none)` + `-<U+3000>等 #99 merge` is a blocker under
#     UTF-8 on both platforms and empty under C; with NBSP instead, a blocker
#     only on macOS under UTF-8. A C pin loses both — a structural change,
#     frozen by (ii), and caught by the U+3000 direction pin;
#   - awk section extractor: MIXED on macOS. A C pin moves D8 and `##<NBSP>Next`
#     (D9) toward withholding and toward both oracles; moves `###<NBSP>Blocking`
#     (D9), an NBSP-indented closer inside a fence, and an NBSP-led line that
#     leaves a fence unclosed toward clearing, also toward both oracles; and on
#     `### Blocking<NBSP>` (D10) it clears a blocker that markdown-it reads
#     and CommonMark does not. Round 6 judged this pin harmless from two
#     shapes; that was wrong. On glibc + gawk the NBSP shapes already take the
#     C path and a C pin instead stops reading `### Blocking<U+3000>`. Frozen by
#     (ii); the D8–D10 pins, keyed on the platform awk, catch it;
#   - Complexity trim (the `[![:space:]]` parameter expansions):
#     `<NBSP>Plan` routes as Plan on macOS under UTF-8 and is unparseable
#     (exit 3) under C and on Linux; `### Complexity<NBSP>` is a section on
#     macOS under UTF-8 and missing (exit 4) otherwise. Recorded per platform.
# Which environment, and which oracle, is canonical per construct is left open
# by the decision on #336: these stay as they are.
#
# Rejected candidate rules (measured on the same 55 rows against the SEMANTIC
# hand review — 48 empty / 7 real blockers; kept so nobody re-derives them):
#   '^[[:space:]]*([-*][[:space:]]+)?[_*`（(]*[[:space:]]*(none|n/a|無|-)([^[:alnum:]]|$)'
#       → 0 FP but 7 FN: the optional bullet group lets `-` in the token set
#         eat the bullet dash, so every `- 等 …` bullet read as empty.
#   '^[[:space:]]*([-*][[:space:]]+)?[_*`]*[(（]?[[:space:]]*(none|n/a|無)[[:space:]]*([)）]|$)'
#       → 21 FP, 0 FN: requires `)` or EOL right after the token, so
#         `- (none — 可動)` (#316 itself) still read as a blocker. (Against the
#         fixture's rule-oriented `expect_empty` — 47 / 8 — it is 20 FP; the
#         one-row difference is row #1, the accepted false positive.)
_idd_is_none_placeholder() { # line
    printf '%s\n' "$1" | LC_ALL=C command grep -qiE '^[[:space:]]*([-*][[:space:]]+)?[_*`]*(（|\()?[[:space:]]*[_*`]*(none|n/a|無)[_*`]*[[:space:]]*(\)|）|$|[,:;-]|—|–|、|：)' \
    || printf '%s\n' "$1" | LC_ALL=C command grep -qE '^[[:space:]]*[-*]?[_*`]*[[:space:]]*$'
}
idd_blocking_section() {
    local body="${1-}" line first=1
    while IFS= read -r line; do
        if [ "$first" = 1 ] || printf '%s\n' "$line" | grep -qE '^[[:space:]]*[-*][[:space:]]'; then
            first=0
            if ! _idd_is_none_placeholder "$line"; then
                printf '%s\n' "$line" | _idd_scrub
                return 0
            fi
        fi
    done < <(_idd_section_lines "$body" Blocking)
    return 0
}

# idd_blocking_branch_issue <issue-body>
#   stdout : the number M of the first `### Blocking` bullet that begins `工作在 #M 的分支上` (#755), without the `#`;
#            empty when no bullet begins so. A checkbox may stand before the words, and the `**` or
#            `__` of bold around all or part of them; the bullet is `-`, `*` or `+`
#   exit 0 : always
#
# idd-diagnose and idd-update write that bullet when the work of an issue is to finish the branch another issue has. The
# verdict does not read it: such a bullet blocks as any other. Only digits leave this function, never the author's words.
idd_blocking_branch_issue() {
    _idd_section_lines "${1-}" Blocking \
        | LC_ALL=C sed -nE 's/^[[:space:]]*[-*+][[:space:]]+(\[[ xX]\][[:space:]]+)?(\*\*|__)?工作在(\*\*|__)?[[:space:]]*(\*\*|__)?#([1-9][0-9]*)(\*\*|__)?[[:space:]]*(\*\*|__)?的分支上.*$/\5/p' \
        | awk 'NR == 1'
    return 0
}

# ── display helper: which group does a not-actionable issue belong to? ───────
#
# idd_actionability_group <reason-list>
#   stdout : "blocked" | "parked" | "undiagnosed"      exit 2 : empty/unknown reasons
#
#   parked      — any of parking-lot-label / complexity-deferral-marker /
#                 complexity-unparseable is present (a human parked it, the
#                 diagnosis said so, or the value is a defect to repair)
#   blocked     — otherwise, blocking-nonempty is present (alone, or together
#                 with complexity-missing — spec R6 "Missing diagnosis with a
#                 real blocker is blocked"): the pre-#298 blocked-state grouping
#                 (#84) — heading, banner and footer counts — must not regress
#   undiagnosed — otherwise (complexity-missing alone): the issue has simply
#                 not been diagnosed yet. That is every issue's birth state, not
#                 a parked state — on the live backlog it is the DOMINANT state
#                 (11 of 14 open issues on 2026-09-07, measured before this change
#                 filed its own follow-ups), and filing it under
#                 "Parked" hid `→ /idd-diagnose #N` from the operator (verify
#                 #318 round-2 DA-CRIT-1). The display keeps that command.
idd_actionability_group() {
    local reasons="${1-}"
    case "$reasons" in
        *parking-lot-label*|*complexity-deferral-marker*|*complexity-unparseable*) printf 'parked\n' ;;
        *blocking-nonempty*)                                                        printf 'blocked\n' ;;
        *complexity-missing*)                                                       printf 'undiagnosed\n' ;;
        *) # an empty or unknown reason list is API misuse (called on an
           # actionable issue?) — fail loud like the verdict does, never
           # quietly park a routable issue
           printf 'idd_actionability_group: empty or unknown reason list (got: %s)\n' "${reasons:-<empty>}" | _idd_scrub >&2; return 2 ;;
    esac
}

# ── contract 4: the Diagnosis type (#383) ────────────────────────────────────
#
# idd_diagnosis_type <latest trusted Diagnosis text, possibly empty>
#   stdout : bug | feature | refactor | docs | meeting | unknown | none
#   exit 0 : resolved (`unknown` and `none` included)      exit 2 : bad usage
#
# The gate needs to know whether an issue is a meeting, because the meeting
# type (#57) deliberately writes no Complexity tier (#383). The ONLY source is
# the `### Type` of the latest trusted Diagnosis — the text every consumer has
# already fetched, author-filtered, as LATEST_DIAGNOSIS for the Complexity
# signal. Never the issue labels or body: the issue author can rewrite the
# body at will (verify r4; see idd_actionability_verdict above).
#
#   - empty input (no trusted Diagnosis) → `none`
#   - otherwise the first non-empty line of the `### Type` section, read with
#     the same section reader as ### Complexity, by the five steps of the
#     actionability-gate spec: strip leading spaces/tabs and a run of `*` `_`
#     backtick; take the leading ASCII-letter run; strip a run of `*` `_`
#     backtick after it; the next character, if any, must not be an ASCII
#     letter, digit, `_` or `-`; the lower-cased word must be an IDD type
#     (`meeting（…）`, `**meeting**`, `meeting_` are meeting; `meeting-notes`,
#     `meeting2`, `- meeting` are not)
#   - anything else, including no `### Type` heading → `unknown`
# Only `meeting` relaxes the gate, so every unrecognised shape fails safe.
idd_diagnosis_type() {
    if [ $# -ne 1 ]; then
        printf 'idd_diagnosis_type: requires exactly one argument (the latest trusted Diagnosis, possibly empty)\n' >&2
        return 2
    fi
    if [ -z "$1" ]; then printf 'none\n'; return 0; fi
    local line word
    line=$(_idd_section_first_line "$1" "Type")
    word=$(printf '%s\n' "$line" | LC_ALL=C awk '
        {
            sub(/^[ \t]*[*`_]*/, "")
            if (match($0, /^[A-Za-z]+/)) {
                w = substr($0, 1, RLENGTH); rest = substr($0, RLENGTH + 1)
                sub(/^[*_`]+/, "", rest)
                if (rest !~ /^[A-Za-z0-9_-]/) print tolower(w)
            }
        }')
    case "$word" in
        bug|feature|refactor|docs|meeting) printf '%s\n' "$word" ;;
        *)                                 printf 'unknown\n' ;;
    esac
    return 0
}

# ── contract 5: what a producer may write into `### Blocking` (#336) ─────────
#
# idd_blocking_written <status block>
#   exit 0 : the section states a blocker, or says that nothing blocks in the
#            one allowed way: its first line is exactly `- (none)`, and what
#            follows is explanation, not a list item
#   exit 1 : anything else the reader above would call empty — an annotated or
#            otherwise spelled placeholder, a list item below `- (none)` that
#            the reader does not judge, an empty or absent section
#            → stderr: what was found and what to write
#
# For producers (idd-update Step 5), never for a consumer: the reader keeps its
# rule, so a value that is already in a body is judged as before. The oracle is
# the reader itself — whatever it calls empty must have been written on purpose.
idd_blocking_written() {
    local lines found
    [ -z "$(idd_blocking_section "${1-}")" ] || return 0
    lines=$(_idd_section_lines "${1-}" Blocking)
    found="${lines%%$'\n'*}"
    if [ "$found" = "- (none)" ]; then
        found=$(printf '%s\n' "$lines" | LC_ALL=C sed -n '2,$p' | LC_ALL=C command grep -E '^[[:space:]]*([-*+]|[0-9]+[.)])([[:space:]]|$)') || return 0
        found="${found%%$'\n'*}"
    fi
    printf "### Blocking: write exactly '- (none)' when nothing blocks, with any explanation on the next line and not as a list item (found: %s)\n" "${found:-<nothing>}" | _idd_scrub >&2
    return 1
}
