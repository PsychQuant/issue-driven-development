# The bash of idd-close Step 6.5 as it stood in skills/idd-close/SKILL.md until #781 moved it into
# scripts/distribution-sync.py: the block between the markers `distribution-detection`, not changed. test.sh runs it
# beside the script and compares. When Step 6.5 is changed on purpose, this folder and the comparison go; the cases
# with their expected texts stay.
# ── Step 6.5 prelude: resolve REPO_ROOT (must be non-empty before helpers fire) ──
# Earlier steps don't define REPO_ROOT. Detection helpers depend on absolute path
# resolution + walk-up — empty input causes infinite loops in `dirname` and false
# positives via `cd "" && pwd`. Resolve from git first;fallback to PWD.
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
if [ -z "$REPO_ROOT" ] || [ ! -d "$REPO_ROOT" ]; then
  echo "WARN: cannot resolve REPO_ROOT — Step 6.5 silent-skip" >&2
  AUDIT_LINE="

### Distribution Sync

- **Detected**: skipped (REPO_ROOT not resolvable — likely not in git work tree)
- **At**: $(date -u +%Y-%m-%dT%H:%M:%SZ)
"
  # Note: patch_closing_comment_append requires CLOSING_COMMENT_ID to be set;
  # if it's also empty, the helper warns and returns without aborting close.
  # Agent: skip remaining Step 6.5 logic, advance to Step 7 in skill order.
fi

# ── Helpers (inlined from references/distribution-detection.md) ──

# patch_closing_comment_append — appends a markdown block to the closing comment
# captured in Step 4 ($CLOSING_COMMENT_ID). All silent-skip and prompt-resolution
# paths in this step call this helper, so define it FIRST.
patch_closing_comment_append() {
  local append_block="${1}"
  local existing
  existing=$(gh api "/repos/${GITHUB_REPO}/issues/comments/${CLOSING_COMMENT_ID}" -q .body 2>/dev/null) || {
    echo "WARN: gh api fetch failed for comment $CLOSING_COMMENT_ID — audit trail PATCH skipped" >&2
    return 0
  }
  # Per-run path. It used to be a FIXED name directly under the temp directory
  # — no per-run component at all, not even `$$` — holding the full body that
  # is about to be PATCHed into someone's issue comment. Two sessions running
  # /idd-close at the same time overwrite each other's payload, and the failure
  # is silent in the worst direction: the PATCH succeeds, with the other run's
  # text. Exactly the criterion #288 wrote down, in a file that scan never
  # reached.
  PATCH_BODY=$(mktemp "${TMPDIR:-/tmp}/idd-close-patch-XXXXXX") || {
    echo "WARN: cannot create a scratch file — audit trail PATCH skipped" >&2; return 0; }
  printf '%s%s' "${existing}" "${append_block}" > "$PATCH_BODY"
  # （#483）comment 的改寫也經 gh-egress.sh（edit-comment 只收 --body-file）。整則重送、整則重掃：Step 4 帶過
  # --mention-attested <名單> 的話，這一行補上同一個旗標與名單，否則原本確認過的 @login 會被拒（結束碼 11）。
  bash "${CLAUDE_PLUGIN_ROOT}/scripts/gh-egress.sh" edit-comment "$CLOSING_COMMENT_ID" --repo "$GITHUB_REPO" \
    --body-file "$PATCH_BODY" --scrub-attested "$SCRUB_LEVEL" >/dev/null || {
    local rc=$?
    echo "WARN: the closing comment was not updated (gh-egress exit $rc) — audit trail incomplete" >&2
    case "$rc" in 16|17)   # a cloud session that shows its texts first (#778): the exact text is kept, so it can be sent after the person agreed
      echo "The text is kept in $PATCH_BODY. Only when the message above names a --shown value: show the person the whole text and, after they agree, send exactly that file: gh-egress.sh edit-comment $CLOSING_COMMENT_ID --repo $GITHUB_REPO --body-file '$PATCH_BODY' --shown THAT_VALUE --scrub-attested $SCRUB_LEVEL" >&2
      return 0 ;;
    esac
  }
  rm -f "$PATCH_BODY"
}

# ── Marketplace half: one scan, by the one implementation (#549) ──
# scripts/marketplace-members.py judges path sources and the object sources `github`, `url` and
# `git-subdir`; its rows (verdict / candidate / unjudged / detected / note) are listed in
# references/distribution-detection.md. A scan that did not run leaves no `detected` row, and the
# audit then says "not determined": a check that did not judge never reads as "not a distribution repo".
# --issue: in a marketplace host, only the plugins this issue's change touched are candidates (#574).
# --github-repo: the issue's merged pull request is read first, the local history is the fallback (#816).
MARKET_SCAN=$(python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/marketplace-members.py" scan \
  --repo-root "$REPO_ROOT" --cwd "${CWD:-$PWD}" --issue "$NUMBER" --github-repo "${GITHUB_REPO:-}") || MARKET_SCAN=""
market_rows() {
  local key="${1}"
  printf '%s\n' "$MARKET_SCAN" | awk -F'\t' -v k="$key" '$(1) == k { print $(2) }'
}
PLUGIN_CANDIDATES=$(market_rows candidate)
NA_DETECTED=$(market_rows detected | head -1)
[ -n "$NA_DETECTED" ] || NA_DETECTED="not determined: the marketplace check gave no answer (skipped)"
# further audit bullets (entries the scan did not judge, the commits it read in a host): written into every
# audit block of this step
MARKET_NOTES=$(market_rows note | sed 's/^/- /')
[ -z "$MARKET_NOTES" ] || MARKET_NOTES="$MARKET_NOTES
"

# is_plugin_marketplace_member / resolve_plugin_name — answered from the scan above
is_plugin_marketplace_member() { [ -n "$PLUGIN_CANDIDATES" ] && echo "true" || echo "false"; }
resolve_plugin_name() { printf '%s\n' "$PLUGIN_CANDIDATES" | head -1; }

# has_binary_wrapper — scan every regular file in bin/ for GitHub release patterns (line-agnostic).
# `*`, not `*.sh`: a wrapper run as a bare command has no extension (#344). -I skips binary files.
has_binary_wrapper() {
  local repo_root="${1}"
  local bin_dir="$repo_root/bin"
  [ -d "$bin_dir" ] || { echo "false"; return; }
  local pattern='gh release download|gh api[[:space:]]+.*/releases|api\.github\.com/.*/releases|github\.com/.*/releases/(download|tags|latest)'
  local match="" f
  shopt -s nullglob 2>/dev/null
  for f in "$bin_dir"/*; do
    [ -f "$f" ] || continue
    if grep -qIE "$pattern" "$f" 2>/dev/null; then match="$f"; break; fi
  done
  shopt -u nullglob 2>/dev/null
  [ -n "$match" ] && echo "true" || echo "false"
}

# infer_distribution_type — orchestrator returning plugin/mcp/cli/plugin+mcp/plugin+cli/n/a
infer_distribution_type() {
  local repo_root="${1}"
  local is_plugin=$(is_plugin_marketplace_member "$repo_root")
  local has_wrapper=$(has_binary_wrapper "$repo_root")
  local binary_kind=""
  if [ "$has_wrapper" = "true" ]; then
    # same files has_binary_wrapper reads: an extensionless `bin/foo-mcp` is mcp too (#344)
    local f mcp_match=""
    for f in "$repo_root/bin"/*; do
      [ -f "$f" ] || continue
      case "${f##*/}" in *mcp*) mcp_match="$f"; break ;; esac
    done
    [ -n "$mcp_match" ] && binary_kind="mcp" || binary_kind="cli"
  fi
  if [ "$is_plugin" = "true" ] && [ -n "$binary_kind" ]; then
    echo "plugin+$binary_kind"
  elif [ "$is_plugin" = "true" ]; then echo "plugin"
  elif [ -n "$binary_kind" ]; then echo "$binary_kind"
  else echo "n/a"; fi
}

# ── Detection invocation ──
DISTRIBUTION_TYPE=$(infer_distribution_type "$REPO_ROOT")
# #866: done without a change in the repository → nothing can be published
if [ "$DISTRIBUTION_TYPE" != "n/a" ] && python3 -I "${CLAUDE_PLUGIN_ROOT}/scripts/no-repo-change.py" \
     --cwd "${CWD:-$PWD}" --repo "${GITHUB_REPO:-}" --issue "${NUMBER:-}" >/dev/null 2>&1; then
  DISTRIBUTION_TYPE="n/a"; NA_DETECTED="no change in the repository (skipped)"
fi
# Returns: plugin / mcp / cli / plugin+mcp / plugin+cli / n/a

# Resolve plugin name when applicable (required for plugin-update <name> chain).
# Empty string for pure mcp/cli/n/a — caller branches handle empty case.
PLUGIN_NAME=""
case "$DISTRIBUTION_TYPE" in
  plugin|plugin+*)
    PLUGIN_NAME=$(resolve_plugin_name "$REPO_ROOT")
    if [ -z "$PLUGIN_NAME" ]; then
      # Detection said plugin but there is no name — demote to n/a so we don't
      # fire AskUserQuestion with a malformed chain command. The audit says
      # "not determined", not "not a distribution repo".
      echo "WARN: distribution type=$DISTRIBUTION_TYPE but plugin name unresolvable — demoting to n/a" >&2
      DISTRIBUTION_TYPE="n/a"
      NA_DETECTED="not determined: a marketplace lists this repository but the plugin name could not be read (skipped)"
    fi
    ;;
esac

# Silent skip: nothing to sync. $NA_DETECTED is one of the texts listed below this block.
if [ "$DISTRIBUTION_TYPE" = "n/a" ]; then
  AUDIT_LINE="

### Distribution Sync

- **Detected**: $NA_DETECTED
${MARKET_NOTES}- **At**: $(date -u +%Y-%m-%dT%H:%M:%SZ)
"
  patch_closing_comment_append "$AUDIT_LINE"
  # Silent skip — proceed to Step 7 (do NOT use `exit 0` here; in markdown-skill
  # context that would terminate the entire close flow including Step 7 batch
  # close special rules. Instead, the agent reading this skill branches at
  # agent level: `n/a` path is complete, advance to Step 7 in skill order.)
fi

# Silent skip: env var rollback (overrides prompt for distribution-detected repos)
if [ "$DISTRIBUTION_TYPE" != "n/a" ] && [ "$IDD_DISTRIBUTION_SYNC_PROMPT" = "false" ]; then
  AUDIT_LINE="

### Distribution Sync

- **Detected**: $DISTRIBUTION_TYPE
- **Choice**: prompt skipped (IDD_DISTRIBUTION_SYNC_PROMPT=false, per IC_R011-style rollback)
${MARKET_NOTES}- **At**: $(date -u +%Y-%m-%dT%H:%M:%SZ)
"
  patch_closing_comment_append "$AUDIT_LINE"
  # Same agent-level advance: skip prompt, proceed to Step 7.
fi
