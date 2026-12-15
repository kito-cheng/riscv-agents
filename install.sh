#!/bin/bash
# install.sh: install Claude Code, Codex and agy on riscv64 Linux, run by a patched Box64.
#   curl -fsSL https://raw.githubusercontent.com/kito-cheng/ai-agent-riscv-port-collection/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- --agents claude,codex
# Options:
#   --prefix DIR        install into DIR/bin and DIR/share (default ~/.local)
#   --agents LIST       agents from claude,codex,agy (default: the last list, or all three)
#   --build-box64       build Box64 from source instead of downloading a prebuilt binary
#   --noproxy           clear proxy settings when an agent starts
#   --keep-proxy        keep proxy settings (the default)
#   --force             replace a claude, codex or agy command that is not from this installer
#   --claude VERSION    Claude Code version: latest, stable or a version such as 2.1.346
# Run it again to update Box64 and the launchers. Use `<agent> update` to update an agent.
set -eu

self="${BASH_SOURCE[0]:-}"
tmp=""

main() {
    local repo_url="${AGENT_RISCV_REPO:-https://github.com/kito-cheng/ai-agent-riscv-port-collection}"
    local repo_ref="${AGENT_RISCV_REF:-refs/heads/main}"
    local release_url="${BOX64_RELEASE_URL:-https://github.com/kito-cheng/box64/releases/latest/download}"
    local asset
    local root="$HOME/.local" agents="" build=0 proxy="" force=0 claude_ver=""
    local src prefix bin config a

    while [ $# -gt 0 ]; do
        case "$1" in
            --prefix) [ $# -ge 2 ] || die "--prefix needs a folder"; root="$2"; shift ;;
            --prefix=*) root="${1#--prefix=}" ;;
            --agents) [ $# -ge 2 ] || die "--agents needs a list"; agents="$2"; shift ;;
            --agents=*) agents="${1#--agents=}" ;;
            --build-box64) build=1 ;;
            --noproxy) proxy=1 ;;
            --keep-proxy) proxy=0 ;;
            --force) force=1 ;;
            --claude) [ $# -ge 2 ] || die "--claude needs a version"; claude_ver="$2"; shift ;;
            --claude=*) claude_ver="${1#--claude=}" ;;
            -h|--help) usage; return 0 ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done

    [ "$(uname -m)" = riscv64 ] || die "this needs riscv64 Linux, not $(uname -m)"
    for a in curl tar sha256sum sha512sum flock rg; do
        command -v "$a" >/dev/null || die "missing tool: $a (see README.md)"
    done
    command -v jq >/dev/null || command -v python3 >/dev/null || die "missing tool: jq or python3"

    root="$(realpath -m "$root")"
    prefix="$root/share/claude-box64"
    bin="$root/bin"
    config="$prefix/config"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    if [ -z "$agents" ]; then
        agents="$(sed -n 's/^agents=//p' "$config" 2>/dev/null || true)"
        agents="${agents:-claude,codex,agy}"
    fi
    for a in ${agents//,/ }; do
        case "$a" in claude|codex|agy) ;; *) die "unknown agent: $a (choose from claude,codex,agy)" ;; esac
    done

    # The launchers come from this checkout, or from the repo archive when piped from curl.
    if [ -n "$self" ] && [ -f "$self" ] && [ -f "$(dirname "$self")/bin/claude" ]; then
        src="$(cd "$(dirname "$self")" && pwd)"
    else
        echo "== Download the launchers"
        mkdir "$tmp/repo"
        curl -fsSL --max-time 300 "$repo_url/archive/$repo_ref.tar.gz" | tar -xz -C "$tmp/repo" --strip-components=1 \
            || die "cannot download $repo_url"
        src="$tmp/repo"
    fi

    mkdir -p "$prefix" "$bin"
    echo "== Install Box64"
    if [ "$build" = 1 ]; then
        "$src/scripts/build-box64.sh"
        put_box64 "${XDG_CACHE_HOME:-$HOME/.cache}/ai-agent-riscv/box64-src/build/box64" "$prefix"
    else
        if is_rva23; then asset=box64-riscv64-rva23.tar.gz; else asset=box64-riscv64-rv64gc.tar.gz; fi
        curl -fL --max-time 600 "$(progress)" -o "$tmp/$asset" "$release_url/$asset" \
            || die "cannot download $release_url/$asset"
        curl -fsSL --max-time 60 -o "$tmp/$asset.sha256" "$release_url/$asset.sha256" \
            || die "cannot download $release_url/$asset.sha256"
        (cd "$tmp" && sha256sum -c --quiet "$asset.sha256") || die "checksum mismatch for $asset"
        tar -xzf "$tmp/$asset" -C "$tmp" box64/box64 box64/BUILDINFO
        sed -n 's/^commit: */Box64 commit /p' "$tmp/box64/BUILDINFO"
        put_box64 "$tmp/box64/box64" "$prefix"
    fi

    echo "== Install launchers"
    for a in claude codex agy; do
        want "$a" "$agents" || continue
        put_launcher "$a" "$src/bin/$a" "$bin" "$force"
    done

    # The answers stay in the config file.
    if [ -z "$proxy" ]; then
        proxy="$(sed -n 's/^clear_proxy=//p' "$config" 2>/dev/null || true)"
        proxy="${proxy:-0}"
    fi
    printf 'clear_proxy=%s\nagents=%s\n' "$proxy" "$agents" > "$config"
    if [ "$proxy" = 1 ]; then echo "Proxy settings: cleared"; else echo "Proxy settings: kept"; fi

    local failed=""
    for a in claude codex agy; do
        want "$a" "$agents" && is_ours "$bin/$a" || continue
        echo "== Install $a"
        if [ "$a" = claude ] && [ -n "$claude_ver" ]; then
            "$bin/claude" update "$claude_ver" || failed="$failed $a"
        elif [ -L "$root/share/$a-box64/current" ]; then
            echo "Keep version $(basename "$(readlink "$root/share/$a-box64/current")") (run '$a update' to update)"
        else
            "$bin/$a" update || failed="$failed $a"
        fi
    done

    echo "== Done"
    for a in claude codex agy; do
        if want "$a" "$agents" && is_ours "$bin/$a"; then
            echo "$a: $("$bin/$a" --version 2>&1 | tail -1)"
        fi
    done
    case ":$PATH:" in
        *":$bin:"*) ;;
        *) echo "NOTE: add this to your shell startup file: export PATH=\"$bin:\$PATH\"" ;;
    esac
    [ -z "$failed" ] || die "not installed:$failed (see the messages above)"
}

usage() { sed -n 2,13p "$self" 2>/dev/null | cut -c3- || echo "see README.md"; }
die() { echo "install: $*" >&2; exit 1; }
want() { case ",$2," in *",$1,"*) return 0 ;; esac; return 1; }
progress() { if [ -t 2 ]; then echo --progress-bar; else echo -sS; fi; }
is_ours() { grep -qs '^# Launcher from ai-agent-riscv-port-collection' "$1"; }
# Launchers from the earlier claude-box64 installer, which named them <agent>-box64.
is_old() { grep -qs "^# $2-box64: run the official" "$1"; }

# The RVA23 build needs these extensions of its -march that Linux reports; other machines get the rv64gc build.
is_rva23() {
    local isa base exts e missing=""
    isa="$(sed -n 's/^isa[[:space:]]*:[[:space:]]*//p' /proc/cpuinfo | head -1)"
    base="${isa%%_*}"; exts="_${isa#*_}_"
    case "${base#rv64}" in *v*) ;; *) missing="v" ;; esac
    for e in zba zbb zbs zicbom zicbop zicboz zicond zihintntl zihintpause zimop zcmop zcb zfa zfhmin \
             zawrs zkt zvbb zvfhmin zvkt; do
        case "$e" in zba|zbb|zbs) case "${base#rv64}" in *b*) continue ;; esac ;; esac
        case "$exts" in *"_${e}_"*) ;; *) missing="$missing $e" ;; esac
    done
    [ -z "$missing" ] || { echo "Not an RVA23 CPU (missing:$missing): use the rv64gc build"; return 1; }
}

put_box64() {   # put_box64 <new box64> <prefix>: replace only if it changed, so saved translations stay valid
    "$1" --version >/dev/null 2>&1 || die "$1 does not run on this machine"
    if cmp -s "$1" "$2/box64"; then
        echo "Box64 is up to date"
    else
        install -m 755 "$1" "$2/.box64.new"
        mv -f "$2/.box64.new" "$2/box64"
        echo "Installed $("$2/box64" --version 2>&1 | head -1)"
    fi
}

put_launcher() {   # put_launcher <name> <file> <bin dir> <force>
    local name="$1" file="$2" bin="$3" force="$4" dest="$3/$1" old
    # Remove the old <name>-box64 launcher and its <name> link.
    if is_old "$bin/$name-box64" "$name"; then
        [ -L "$dest" ] && [ "$(readlink "$dest")" = "$name-box64" ] && rm -f "$dest"
        rm -f "$bin/$name-box64"
        echo "Removed the old $name-box64 launcher"
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        if ! is_ours "$dest"; then
            if [ "$force" != 1 ]; then
                echo "NOTE: $dest is not from this installer, so it was not changed. Run again with --force."
                return 0
            fi
            old="$dest.bak.$(date +%Y%m%d%H%M%S)"
            mv "$dest" "$old"
            echo "Moved the old $name to $old"
        fi
    fi
    install -m 755 "$file" "$bin/.$name.new"
    mv -f "$bin/.$name.new" "$dest"
    echo "Installed $dest"
}

main "$@"
