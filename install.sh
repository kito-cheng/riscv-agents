#!/bin/bash
# install.sh: install Claude Code, Codex and agy on riscv64 Linux, run by a patched Box64.
#   curl -fsSL https://raw.githubusercontent.com/kito-cheng/riscv-agents/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- --agents claude,codex
# Options:
#   --prefix DIR        install into DIR/bin and DIR/share (default ~/.local)
#   --agents LIST       agents from claude,codex,agy (default: the last list, or all three)
#   --build-box64       build Box64 from source instead of downloading a prebuilt binary
#   --noproxy           clear proxy settings when an agent starts
#   --keep-proxy        keep proxy settings (the default)
#   --force             replace a claude, codex or agy command that is not from this installer
#   --claude VERSION    Claude Code version: latest, stable or a version such as 2.1.346
#   -y, --yes           ask no questions (also when no terminal is available)
# On a terminal it asks which agents to install, checks what it needs and asks before it starts.
# Run it again to update Box64 and the launchers. Use `<agent> update` to update an agent.
set -eu

self="${BASH_SOURCE[0]:-}"
tmp=""
interactive=0

main() {
    local repo_url="${RISCV_AGENTS_REPO:-https://github.com/kito-cheng/riscv-agents}"
    local repo_ref="${RISCV_AGENTS_REF:-refs/heads/main}"
    local release_url="${BOX64_RELEASE_URL:-https://github.com/kito-cheng/box64/releases/latest/download}"
    local asset
    local root="$HOME/.local" agents="" build=0 proxy="" force=0 claude_ver="" yes=0
    local src prefix bin config a glibc libc=glibc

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
            -y|--yes) yes=1 ;;
            -h|--help) usage; return 0 ;;
            *) die "unknown option: $1 (see --help)" ;;
        esac
        shift
    done

    [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = riscv64 ] \
        || die "this needs riscv64 Linux, not $(uname -s) $(uname -m)"
    glibc="$(getconf GNU_LIBC_VERSION 2>/dev/null | sed -n 's/^glibc //p' || true)"
    if [ -z "$glibc" ]; then
        [ -e /lib/ld-musl-riscv64.so.1 ] || die "Box64 needs a Linux distribution with glibc or musl"
        libc=musl
    fi
    if [ "$yes" = 0 ] && [ -t 1 ] && ( : <>/dev/tty ) 2>/dev/null; then interactive=1; fi

    # BusyBox realpath has no -m.
    if realpath -m / >/dev/null 2>&1; then
        root="$(realpath -m "$root")"
    else
        case "$root" in /*) ;; *) root="$PWD/$root" ;; esac
    fi
    prefix="$root/share/claude-box64"
    bin="$root/bin"
    config="$prefix/config"
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT

    if [ -z "$agents" ]; then
        agents="$(sed -n 's/^agents=//p' "$config" 2>/dev/null || true)"
        agents="${agents:-claude,codex,agy}"
        if [ "$interactive" = 1 ]; then
            agents="$(choose_agents "$agents" "$root")" || die "cancelled"
        fi
    fi
    for a in ${agents//,/ }; do
        case "$a" in claude|codex|agy) ;; *) die "unknown agent: $a (choose from claude,codex,agy)" ;; esac
    done

    asset=""
    check_requirements
    if [ "$interactive" = 1 ]; then
        echo
        echo "Install into $(tilde "$root"):"
        if [ "$build" = 1 ]; then
            echo "  Box64   build from source (about 20 minutes on 8 cores)"
        else
            echo "  Box64   prebuilt ${asset%.tar.gz}"
        fi
        echo "  Agents  ${agents//,/, }"
        ask "Continue? [Y/n]" y || die "cancelled"
    fi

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
        put_box64 "${XDG_CACHE_HOME:-$HOME/.cache}/riscv-agents/box64-src/build/box64" "$prefix"
    else
        curl -fL --max-time 600 "$(progress)" -o "$tmp/$asset" "$release_url/$asset" \
            || die "cannot download $release_url/$asset"
        curl -fsSL --max-time 60 -o "$tmp/$asset.sha256" "$release_url/$asset.sha256" \
            || die "cannot download $release_url/$asset.sha256"
        (cd "$tmp" && sha256sum -c "$asset.sha256" >/dev/null) || die "checksum mismatch for $asset"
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
        *) echo "NOTE: add this to your shell startup file: export PATH=\"$(tilde "$bin" '$HOME'):\$PATH\"" ;;
    esac
    [ -z "$failed" ] || die "not installed:$failed (see the messages above)"
}

usage() { sed -n 2,15p "$self" 2>/dev/null | cut -c3- || echo "see README.md"; }
die() { echo "install: $*" >&2; exit 1; }
want() { case ",$2," in *",$1,"*) return 0 ;; esac; return 1; }
progress() { if [ -t 2 ]; then echo --progress-bar; else echo -sS; fi; }
is_ours() { grep -qs '^# Launcher from riscv-agents' "$1"; }
# Launchers from the earlier claude-box64 installer, which named them <agent>-box64.
is_old() { grep -qs "^# $2-box64: run the official" "$1"; }

ask() {   # ask <question> <default y|n>: a yes or no answer from the terminal
    local answer
    printf '%s ' "$1" >/dev/tty
    IFS= read -r answer </dev/tty || answer=""
    case "${answer:-$2}" in y|Y|yes|Yes|YES) return 0 ;; esac
    return 1
}

choose_agents() {   # choose_agents <default list> <root>: print the agents picked on the terminal
    local names=(claude codex agy) about=("Claude Code (Anthropic)" "Codex CLI (OpenAI)" "Antigravity CLI (Google)")
    local on=() i cur=0 key rest mark ver list=""
    for i in 0 1 2; do if want "${names[i]}" "$1"; then on[i]=x; else on[i]=" "; fi; done
    exec 3<>/dev/tty
    printf '\nChoose the agents to install. Up/Down to move, Space or 1-3 to select, Enter to go on, q to quit.\n' >&3
    while :; do
        for i in 0 1 2; do
            mark=" "; [ "$i" = "$cur" ] && mark=">"
            ver=""
            [ -L "$2/share/${names[i]}-box64/current" ] \
                && ver="  installed: $(basename "$(readlink "$2/share/${names[i]}-box64/current")")"
            printf '%s [%s] %-6s  %-25s%s\033[K\n' "$mark" "${on[i]}" "${names[i]}" "${about[i]}" "$ver" >&3
        done
        IFS= read -rsn1 key <&3 || key=q
        case "$key" in
            $'\e')
                rest=""; IFS= read -rsn2 -t 0.1 rest <&3 || true
                case "$rest" in
                    "[A") cur=$(( (cur + 2) % 3 )) ;;
                    "[B") cur=$(( (cur + 1) % 3 )) ;;
                    "") exec 3>&-; return 1 ;;
                esac ;;
            k) cur=$(( (cur + 2) % 3 )) ;;
            j) cur=$(( (cur + 1) % 3 )) ;;
            " ") if [ "${on[cur]}" = x ]; then on[cur]=" "; else on[cur]=x; fi ;;
            1|2|3) cur=$((key - 1)); if [ "${on[cur]}" = x ]; then on[cur]=" "; else on[cur]=x; fi ;;
            q|Q) exec 3>&-; return 1 ;;
            "")
                list=""
                for i in 0 1 2; do [ "${on[i]}" = x ] && list="$list,${names[i]}"; done
                [ -n "$list" ] && break
                printf '\a' >&3 ;;
        esac
        printf '\033[3A' >&3
    done
    printf '\n' >&3
    exec 3>&-
    echo "${list#,}"
}

# Check what the install needs, say what is missing and how to fix it. Uses main's agents, build, root, glibc,
# libc and asset.
check_requirements() {
    local a pkgs="" need=256 free dir answer
    echo "== Check requirements"
    if [ "$libc" = musl ]; then
        echo "  OK       riscv64 Linux, musl"
    elif [ "$build" = 0 ] && ! version_ge "$glibc" 2.38; then
        echo "  PROBLEM  glibc $glibc: the prebuilt Box64 needs glibc 2.38 or later"
        if [ "$interactive" = 1 ] && ask "Build Box64 from source instead (about 20 minutes)? [Y/n]" y; then
            build=1
        else
            die "use --build-box64 to build Box64 from source"
        fi
    else
        echo "  OK       riscv64 Linux, glibc $glibc"
    fi
    if [ "$build" = 0 ] && [ "$libc" = musl ]; then
        asset=box64-riscv64-musl.tar.gz
        echo "  OK       musl: prebuilt musl (rv64gc) Box64"
    elif [ "$build" = 0 ]; then
        if answer="$(is_rva23)"; then
            asset=box64-riscv64-rva23.tar.gz
            echo "  OK       RVA23 CPU: prebuilt rva23 Box64"
        else
            asset=box64-riscv64-rv64gc.tar.gz
            echo "  OK       Not an RVA23 CPU (no $answer): prebuilt rv64gc Box64"
        fi
    fi

    # tool:Debian package:Alpine package
    local pm=apt-get col=2 sudo=""
    if [ "$libc" = musl ]; then pm=apk; col=3; fi
    [ "$(id -u)" = 0 ] || sudo="$(command -v sudo || command -v doas || echo sudo)"
    while :; do
        pkgs=""
        for a in curl:curl:curl tar:tar:tar sha256sum:coreutils:coreutils sha512sum:coreutils:coreutils \
                 flock:util-linux:flock setsid:util-linux:util-linux-misc rg:ripgrep:ripgrep cmp:diffutils:diffutils; do
            command -v "${a%%:*}" >/dev/null || pkgs="$pkgs $(echo "$a" | cut -d: -f$col)"
        done
        # The launchers need these options, which BusyBox does not have.
        timeout --foreground 5 true 2>/dev/null || pkgs="$pkgs coreutils"
        setsid -w true 2>/dev/null || pkgs="$pkgs $([ $col = 3 ] && echo util-linux-misc || echo util-linux)"
        command -v jq >/dev/null || command -v python3 >/dev/null || pkgs="$pkgs python3"
        if [ "$build" = 1 ]; then
            for a in git:git:git cmake:cmake:cmake make:make:make gcc:gcc:build-base as:binutils:build-base \
                     python3:python3:python3; do
                command -v "${a%%:*}" >/dev/null || pkgs="$pkgs $(echo "$a" | cut -d: -f$col)"
            done
            if [ "$libc" = musl ]; then
                for a in bash linux-headers argp-standalone musl-fts-dev musl-obstack-dev libucontext-dev \
                         musl-legacy-error; do
                    apk info -e "$a" >/dev/null 2>&1 || pkgs="$pkgs $a"
                done
            fi
        fi
        pkgs="$(echo $pkgs | tr ' ' '\n' | awk '!seen[$0]++' | tr '\n' ' ')"
        pkgs="${pkgs% }"
        if [ -z "$pkgs" ]; then
            echo "  OK       Needed tools are installed"
            break
        fi
        echo "  MISSING  Packages: $pkgs"
        local cmd="$pm install -y"
        [ "$pm" = apk ] && cmd="apk add"
        cmd="${sudo:+$sudo }$cmd $pkgs"
        if ! command -v "$pm" >/dev/null; then
            die "install these packages (Debian names), then run this again: $pkgs"
        fi
        if [ "$interactive" = 0 ] || ! ask "Install them now with '$cmd'? [Y/n]" y; then
            die "install them with '$cmd', then run this again"
        fi
        $cmd </dev/tty || die "$pm failed"
    done

    [ "$build" = 1 ] && need=$((need + 1200))
    for a in claude codex agy; do
        want "$a" "$agents" && [ ! -L "$root/share/$a-box64/current" ] || continue
        case "$a" in claude) need=$((need + 2048)) ;; *) need=$((need + 1024)) ;; esac
    done
    dir="$root"
    while [ ! -d "$dir" ]; do dir="$(dirname "$dir")"; done
    free="$(df -Pk "$dir" | awk 'NR == 2 { print int($4 / 1024) }')"
    if [ "$free" -ge "$need" ]; then
        echo "  OK       Disk: $(mb "$free") free in $(tilde "$dir"), needs about $(mb "$need")"
    else
        echo "  WARNING  Disk: $(mb "$free") free in $(tilde "$dir"), needs about $(mb "$need")"
        if [ "$interactive" = 1 ]; then
            ask "Continue anyway? [y/N]" n || die "cancelled"
        fi
    fi
}

tilde() {   # tilde <path> [home]: show a path under $HOME as ~/..., or as [home]/... when given
    case "$1" in
        "$HOME") echo "${2:-~}" ;;
        "$HOME"/*) echo "${2:-~}/${1#"$HOME"/}" ;;
        *) echo "$1" ;;
    esac
}
version_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }
mb() { if [ "$1" -ge 1024 ]; then awk -v m="$1" 'BEGIN { printf "%.1f GB", m / 1024 }'; else echo "$1 MB"; fi; }

# The RVA23 build needs these extensions of its -march that Linux reports. Prints the missing ones.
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
    [ -z "$missing" ] || { echo "${missing# }"; return 1; }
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
            if [ "$force" != 1 ] && { [ "$interactive" = 0 ] \
                    || ! ask "$dest is not from this installer. Replace it (the old file is kept)? [y/N]" n; }; then
                echo "NOTE: $(tilde "$dest") is not from this installer, so it was not changed. Run again with --force."
                return 0
            fi
            old="$dest.bak.$(date +%Y%m%d%H%M%S)"
            mv "$dest" "$old"
            echo "Moved the old $name to $(tilde "$old")"
        fi
    fi
    install -m 755 "$file" "$bin/.$name.new"
    mv -f "$bin/.$name.new" "$dest"
    echo "Installed $(tilde "$dest")"
}

main "$@"
