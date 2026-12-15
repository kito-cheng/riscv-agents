#!/bin/bash
# uninstall.sh [--prefix DIR]: remove what install.sh added.
#   curl -fsSL https://raw.githubusercontent.com/kito-cheng/ai-agent-riscv-port-collection/main/uninstall.sh | bash
# Use the same --prefix as the install (default ~/.local).
# Keeps ~/.claude, ~/.claude.json, ~/.codex and ~/.gemini (your logins and settings).
set -eu

main() {
    local root="$HOME/.local" bin a
    case "${1:-}" in
        "") ;;
        --prefix) root="${2:?--prefix needs a folder}" ;;
        --prefix=*) root="${1#--prefix=}" ;;
        *) echo "usage: uninstall.sh [--prefix DIR]" >&2; exit 1 ;;
    esac
    root="$(realpath -m "$root")"
    bin="$root/bin"

    for a in claude codex agy; do
        if grep -qs '^# Launcher from ai-agent-riscv-port-collection' "$bin/$a"; then
            rm -f "$bin/$a"
        fi
        # Launchers from the earlier claude-box64 installer.
        if grep -qs "^# $a-box64: run the official" "$bin/$a-box64"; then
            if [ -L "$bin/$a" ] && [ "$(readlink "$bin/$a")" = "$a-box64" ]; then
                rm -f "$bin/$a"
            fi
            rm -f "$bin/$a-box64"
        fi
        rm -rf "$root/share/$a-box64"
    done
    # Only the cache folders the launchers made (<size>-<time>), and the Box64 build.
    find "$HOME/.cache/box64" -mindepth 1 -maxdepth 1 -type d -regex '.*/[0-9]+-[0-9]+' \
        -exec rm -rf {} + 2>/dev/null || true
    rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/ai-agent-riscv"
    echo "Removed. Your settings in ~/.claude, ~/.codex and ~/.gemini were kept."
}

main "$@"
