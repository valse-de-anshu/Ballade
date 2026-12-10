#!/usr/bin/env bash
# Smart clipboard copy & paste helper for Cliphist.qml
# Usage:
#   cliphist-copy.sh copy <entry> [local_file_path] [cliphist_bin]
#   cliphist-copy.sh paste <entry> [local_file_path] [cliphist_bin] [paste_delay]

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVE_SCRIPT="${SCRIPT_DIR}/cliphist-serve.py"
READY_FILE="/tmp/qs-cliphist-serve.ready"

MODE="${1:-copy}"
ENTRY="${2:-}"
LOCAL_PATH="${3:-}"
CLIPHIST_BIN="${4:-cliphist}"
PASTE_DELAY="${5:-0.15}"

serve_files() {
    local token="$$-$(date +%s%N)"
    rm -f "$READY_FILE"
    setsid -f python3 "$SERVE_SCRIPT" --ready-token "$token" --files "$@" >/dev/null 2>&1
    # Wait briefly for Wayland clipboard ownership to become active
    for _ in $(seq 1 40); do
        if [[ -f "$READY_FILE" ]] && [[ "$(cat "$READY_FILE" 2>/dev/null)" == "$token" ]]; then
            return 0
        fi
        sleep 0.015
    done
    return 1
}

copy_binary_entry() {
    local entry="$1"
    if [[ "$CLIPHIST_BIN" == *cliphist* ]]; then
        if [[ "$entry" =~ ^([0-9]+)$'\t'\[\[[[:space:]]*binary[[:space:]]+data ]]; then
            local entry_id="${BASH_REMATCH[1]}"
            local cache_dir="/tmp/quickshell/media/cliphist"
            mkdir -p "$cache_dir"
            local out_img="${cache_dir}/${entry_id}.png"
            if [[ "$entry" == *" png "* ]]; then
                printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode > "$out_img"
            elif command -v magick >/dev/null 2>&1; then
                printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode | magick - "$out_img" 2>/dev/null || \
                    printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode > "$out_img"
            else
                printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode > "$out_img"
            fi
            if [[ -s "$out_img" ]]; then
                serve_files "$out_img" && return 0
            fi
            printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode | wl-copy -t image/png
        else
            printf '%s\n' "$entry" | "$CLIPHIST_BIN" decode | wl-copy
        fi
    else
        local entry_num="${entry%%$'\t'*}"
        "$CLIPHIST_BIN" decode "$entry_num" | wl-copy
    fi
}

trigger_paste() {
    sleep "$PASTE_DELAY"
    local active_class=""
    if command -v hyprctl >/dev/null 2>&1; then
        active_class=$(hyprctl activewindow -j 2>/dev/null | sed -n 's/.*"class":[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
    fi
    case "${active_class,,}" in
        *kitty*|*alacritty*|*foot*|*wezterm*|*konsole*|*gnome-terminal*|*ghostty*|*xterm*|*urxvt*|*tilix*|*terminator*)
            # Ctrl+Shift+V for terminals
            ydotool key -d 1 29:1 42:1 47:1 47:0 42:0 29:0
            ;;
        *)
            # Ctrl+V for browsers, file managers, editors, and GUI apps
            ydotool key -d 1 29:1 47:1 47:0 29:0
            ;;
    esac
}

if [[ -z "$ENTRY" ]]; then
    exit 1
fi

if [[ -n "$LOCAL_PATH" && -e "$LOCAL_PATH" ]]; then
    serve_files "$LOCAL_PATH" || wl-copy < "$LOCAL_PATH"
else
    copy_binary_entry "$ENTRY"
fi

if [[ "$MODE" == "paste" ]]; then
    trigger_paste
fi
