#!/bin/bash
# Version-aware auto-download wrapper for idd-route binary.
#
# Design (mirrors plugins/che-word-mcp/bin/che-word-mcp-wrapper.sh):
# - Reads desired version from plugin.json `binaries.idd-route.version` (falls back
#   to top-level `version` field for backward compat with other plugins)
# - Compares against ~/bin/.idd-route.version sidecar
# - Re-downloads when plugin update bumps the desired version
# - Atomic file swap (temporary file + mv) so partial downloads never break a working install
# - Downloads the version that plugin.json names and no other: without a readable version, or when
#   that release does not have the file, nothing is installed and no version is recorded (#463)
# - Checks the file against `binaries.idd-route.sha256` before it is made executable. A file that is
#   not the recorded one is not installed, and nothing is run. The installed file is compared on every
#   run: another file is downloaded again, and not run when that fails. Without a recorded value the
#   file is installed and one line says that it was not checked.
# - Removes its temporary file when it is interrupted
#
# Source repo: https://github.com/PsychQuant/idd-route-swift
# Asset name: literal `idd-route` (universal arm64+x86_64 macOS binary)

set -u

REPO="PsychQuant/idd-route-swift"
BINARY_NAME="idd-route"
INSTALL_DIR="$HOME/bin"
BINARY="$INSTALL_DIR/$BINARY_NAME"
VERSION_FILE="$INSTALL_DIR/.${BINARY_NAME}.version"

# Locate plugin root via wrapper's own path. Wrapper lives at PLUGIN_ROOT/bin/*.sh.
PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PLUGIN_JSON="$PLUGIN_ROOT/.claude-plugin/plugin.json"

# Read a field of `.binaries.idd-route` from plugin.json (multi-line JSON parse via awk); empty when
# it is not there.
binary_field() {
    awk -v field="\"$1\"" '
        /"binaries"/ { in_bin = 1 }
        in_bin && /"idd-route"/ { in_target = 1; sub(/.*"idd-route"/, "") }
        in_target && index($0, field) {
            v = substr($0, index($0, field) + length(field));
            if (match(v, /^[[:space:]]*:[[:space:]]*"[^"]*"/)) {
                v = substr(v, RSTART, RLENGTH);
                sub(/^[^"]*"/, "", v);
                sub(/".*/, "", v);
                print v;
            }
            exit
        }
        in_target && /}/ { exit }
    ' "$PLUGIN_JSON" 2>/dev/null || true
}

# Read desired binary version from plugin.json.
# Prefer `.binaries.idd-route.version` (decoupled from plugin shell version);
# fall back to top-level `version` field for plugins that haven't adopted the
# binaries field yet.
DESIRED_VERSION=""
DESIRED_SHA256=""
if [[ -f "$PLUGIN_JSON" ]]; then
    DESIRED_VERSION=$(binary_field version)
    DESIRED_SHA256=$(binary_field sha256)

    # Fallback to top-level version
    if [[ -z "$DESIRED_VERSION" ]]; then
        DESIRED_VERSION=$(grep -oE '"version":[[:space:]]*"[^"]+"' "$PLUGIN_JSON" 2>/dev/null \
            | head -1 | cut -d'"' -f4 || true)
    fi
fi
# The version becomes part of an address and of a file: anything else than a version is not one.
case "$DESIRED_VERSION" in *[!0-9A-Za-z.+-]*) DESIRED_VERSION="" ;; esac

# Read currently installed version from sidecar (empty if missing).
INSTALLED_VERSION=""
[[ -f "$VERSION_FILE" ]] && INSTALLED_VERSION=$(tr -d '[:space:]' < "$VERSION_FILE" 2>/dev/null || true)

# The SHA-256 of a file; fails when it cannot be taken.
sha256_of() {
    local out
    if command -v sha256sum &>/dev/null; then out=$(sha256sum < "$1") || return 1
    elif command -v shasum &>/dev/null; then out=$(shasum -a 256 < "$1") || return 1
    else return 1; fi
    printf '%s\n' "${out%% *}"
}

# Is the installed file one that may be run? Without a recorded SHA-256 any executable is.
installed_is_recorded() {
    [[ -z "$DESIRED_SHA256" ]] || [[ "$(sha256_of "$BINARY")" == "$DESIRED_SHA256" ]]
}

# Decide whether to download.
NEED_DOWNLOAD=false
REASON=""
if [[ ! -x "$BINARY" ]]; then
    NEED_DOWNLOAD=true
    REASON="binary not installed"
elif [[ -n "$DESIRED_VERSION" ]] && [[ "$INSTALLED_VERSION" != "$DESIRED_VERSION" ]]; then
    NEED_DOWNLOAD=true
    REASON="plugin wants v${DESIRED_VERSION}, installed is v${INSTALLED_VERSION:-unknown}"
elif ! installed_is_recorded; then
    NEED_DOWNLOAD=true
    REASON="the installed file was not confirmed as the recorded one (SHA-256)"
fi

# Nothing new was installed: go on with the binary that is there, or stop.
keep_or_stop() {
    if [[ -x "$BINARY" ]] && ! installed_is_recorded; then
        echo "$BINARY_NAME: ERROR — $1, and the file at $BINARY was not confirmed as the recorded one (SHA-256), so it is not run" >&2
        exit 1
    elif [[ -x "$BINARY" ]]; then
        echo "$BINARY_NAME: WARNING — $1, keeping existing binary" >&2
    else
        echo "$BINARY_NAME: ERROR — $1. Install manually: https://github.com/$REPO/releases" >&2
        exit 1
    fi
}

# An interrupted run leaves no temporary file and no download behind. curl runs in the background, because bash
# handles a signal only after a foreground command has ended.
TMP=""
CURL_PID=""
clean_up() {
    set +u
    # the signal can come after curl was started and before its process number was noted
    [[ "$CURL_PID" != starting ]] || CURL_PID=$!
    [[ -z "$CURL_PID" ]] || { kill "$CURL_PID"; wait "$CURL_PID"; } 2>/dev/null
    [[ -z "$TMP" ]] || rm -f "$TMP"
}
trap clean_up EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

fetch() { # url file
    local rc
    CURL_PID=starting
    curl -fsSL --proto '=https' --proto-redir '=https' --max-time 300 "$1" -o "$2" 2>/dev/null &
    CURL_PID=$!
    wait "$CURL_PID"
    rc=$?
    CURL_PID=""
    return "$rc"
}

if $NEED_DOWNLOAD; then
    if [[ -z "$DESIRED_VERSION" ]]; then
        keep_or_stop "no version of the binary can be read from $PLUGIN_JSON"
    else
        # A release asset has a fixed address, so no API call (and no rate limit) is needed for it.
        URL="https://github.com/$REPO/releases/download/v$DESIRED_VERSION/$BINARY_NAME"
        echo "$BINARY_NAME: $REASON — downloading from $REPO..." >&2
        mkdir -p "$INSTALL_DIR"
        TMP=$(mktemp "$BINARY.tmp.XXXXXX") || TMP=""
        if [[ -z "$TMP" ]]; then
            keep_or_stop "cannot write to $INSTALL_DIR"
        elif ! fetch "$URL" "$TMP" || [[ ! -s "$TMP" ]]; then
            rm -f "$TMP"
            keep_or_stop "download of v$DESIRED_VERSION failed ($URL)"
        else
            if [[ -n "$DESIRED_SHA256" ]]; then
                GOT_SHA256=$(sha256_of "$TMP") || GOT_SHA256=""
                if [[ "$GOT_SHA256" != "$DESIRED_SHA256" ]]; then
                    rm -f "$TMP"
                    echo "$BINARY_NAME: ERROR — the file at $URL is not the recorded one (SHA-256 ${GOT_SHA256:-could not be taken}, recorded $DESIRED_SHA256); nothing was installed and nothing is run" >&2
                    exit 1
                fi
            else
                echo "$BINARY_NAME: note — the plugin records no SHA-256 for v$DESIRED_VERSION, so the download was not checked" >&2
            fi
            if chmod 755 "$TMP" && mv "$TMP" "$BINARY"; then
                echo "$DESIRED_VERSION" > "$VERSION_FILE"
                echo "$BINARY_NAME: installed v$DESIRED_VERSION" >&2
            else
                rm -f "$TMP"
                keep_or_stop "v$DESIRED_VERSION could not be put at $BINARY"
            fi
        fi
    fi
fi

exec "$BINARY" "$@"
