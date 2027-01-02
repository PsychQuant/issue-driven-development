# The bash of idd-close Step 6.5 after the question, as it stood until #781 (see detection.sh): the command that is
# offered, and the audit of each choice. Not changed.
# Compose chain command(s) — referenced as $CHAIN_DESC in AskUserQuestion below.
# For mixed types, this is two skills with explicit ordering (D3 v1).
case "$DISTRIBUTION_TYPE" in
  plugin)       CHAIN_DESC="/harness-devtools:plugin-update ${PLUGIN_NAME}" ;;
  mcp)          CHAIN_DESC="/harness-devtools:mcp-deploy" ;;
  cli)          CHAIN_DESC="/harness-devtools:cli-deploy" ;;
  plugin+mcp)   CHAIN_DESC="/harness-devtools:mcp-deploy → /harness-devtools:plugin-update ${PLUGIN_NAME}" ;;
  plugin+cli)   CHAIN_DESC="/harness-devtools:cli-deploy → /harness-devtools:plugin-update ${PLUGIN_NAME}" ;;
esac

# Build outcome line per choice. Match against the AskUserQuestion option labels
# emitted in the prose section above (substring match on the leading verb works
# because options have distinct first words: "chain", "skip", "not applicable").
case "$USER_CHOICE" in
  "chain to "*)
    # Invoke target skill(s) via Skill(...) tool at agent level (NOT inside this
    # bash block — the Skill tool is a Claude Code agent-level tool). Per D3
    # mixed-type ordering: for plugin+mcp/plugin+cli, invoke binary-deploy
    # first, then plugin-update. Capture outcome summary from each invocation.
    OUTCOME="invoked \`${CHAIN_DESC}\`, see chained skill output above"
    ;;
  "skip"*)
    OUTCOME="pending — run \`${CHAIN_DESC}\` when ready"
    ;;
  "not applicable"*)
    OUTCOME="this fix doesn't reach user-facing distribution surface"
    ;;
esac

AUDIT_BLOCK="

### Distribution Sync

- **Detected**: ${DISTRIBUTION_TYPE}
- **Choice**: ${USER_CHOICE}
- **Outcome**: ${OUTCOME}
${MARKET_NOTES}- **At**: $(date -u +%Y-%m-%dT%H:%M:%SZ)
"

patch_closing_comment_append "$AUDIT_BLOCK"
