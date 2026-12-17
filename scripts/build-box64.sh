#!/bin/bash
# build-box64.sh [--src DIR] [--no-fetch] [--rva23] [--package FILE]: get the patched Box64 source and build it.
#   --src DIR       source folder (default: ~/.cache/riscv-agents/box64-src); the result is DIR/build/box64
#   --no-fetch      build the source in DIR as it is
#   --rva23         build for RVA23 machines into DIR/build-rva23 (needs GCC 15)
#   --package FILE  also write a release archive FILE (.tar.gz) and FILE.sha256
# Env: BOX64_REPO, BOX64_BRANCH, JOBS
set -eu
repo="${BOX64_REPO:-https://github.com/kito-cheng/box64.git}"
branch="${BOX64_BRANCH:-kito-dev}"
src="${XDG_CACHE_HOME:-$HOME/.cache}/riscv-agents/box64-src"
jobs="${JOBS:-$(nproc)}"
march=rv64gc
build=build
fetch=1
package=""

# RVA23U64 (GCC 15 does not know the profile name yet).
RVA23_MARCH=rv64imafdcbv_zicsr_zicntr_zihpm_ziccif_ziccrse_ziccamoa_zicclsm_za64rs_zihintpause_zic64b
RVA23_MARCH=${RVA23_MARCH}_zicbom_zicbop_zicboz_zfhmin_zkt_zvfhmin_zvbb_zvkt_zihintntl_zicond_zimop_zcmop_zcb_zfa_zawrs

die() { echo "build-box64: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
    case "$1" in
        --src) [ $# -ge 2 ] || die "--src needs a folder"; src="$2"; shift ;;
        --no-fetch) fetch=0 ;;
        --rva23) march="$RVA23_MARCH"; build=build-rva23 ;;
        --package) [ $# -ge 2 ] || die "--package needs a file"; package="$2"; shift ;;
        -h|--help) sed -n 2,7p "$0" | cut -c3-; exit 0 ;;
        *) die "unknown option: $1" ;;
    esac
    shift
done

# BusyBox realpath has no -m.
case "$package" in ""|/*) ;; *) package="$PWD/$package" ;; esac

for t in git cmake cc make python3 ld.bfd; do
    command -v "$t" >/dev/null || die "missing tool: $t (see README.md)"
done

if [ "$fetch" = 0 ]; then
    [ -e "$src/.git" ] || die "no source in $src"
elif [ ! -e "$src/.git" ]; then
    mkdir -p "$(dirname "$src")"
    git clone --depth 1 --branch "$branch" "$repo" "$src"
else
    [ -z "$(git -C "$src" status --porcelain --untracked-files=no)" ] || die "$src has local changes"
    git -C "$src" fetch --depth 1 "$repo" "$branch"
    git -C "$src" checkout -q --detach FETCH_HEAD
fi
commit="$(git -C "$src" rev-parse HEAD)"

# Box64 makes src/git_head.h only when it is missing, so it can name an older commit.
rm -f "$src/src/git_head.h"
# Box32 does not build with musl.
extra=()
case "$(cc -dumpmachine)" in *musl*) extra+=(-DBOX32=OFF) ;; esac
# Box64 does not link with lld, so use ld.bfd.
cmake -S "$src" -B "$src/$build" -DRV64=1 -DRV64_DYNAREC=ON -DRV64_MARCH="$march" \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_EXE_LINKER_FLAGS=-fuse-ld=bfd "${extra[@]}"
cmake --build "$src/$build" -j "$jobs" --target box64
echo "Built $src/$build/box64 (${commit:0:12}, -march=$march)"

# The ELF arch attribute merges every linked object, including crt files and libgcc. A toolchain built for a
# larger ISA (such as Bianbu's, with zvl256b) makes the result claim more than RVA23, so refuse it.
attr="$(readelf -A "$src/$build/box64" | sed -n 's/.*Tag_RISCV_arch: "\(.*\)"/\1/p')"
if [ "$build" = build-rva23 ]; then
    case "_${attr}_" in
        *_zvl256b*|*_zvl512b*|*_zvl1024b*)
            die "the result needs more than VLEN 128 ($attr); use a toolchain built for rva23u64, such as Ubuntu's" ;;
    esac
fi

if [ -n "$package" ]; then
    stage="$(mktemp -d)"
    trap 'rm -rf "$stage"' EXIT
    mkdir "$stage/box64"
    strip --strip-debug -o "$stage/box64/box64" "$src/$build/box64"
    cp "$src/LICENSE" "$stage/box64/LICENSE"
    cat > "$stage/box64/BUILDINFO" <<EOF
repo:     $repo
branch:   $branch
commit:   $commit
march:    $march
arch:     $attr
compiler: $(cc --version | head -1)
libc:     $(ldd --version 2>&1 | head -1)
EOF
    tar -czf "$package" -C "$stage" box64
    (cd "$(dirname "$package")" && sha256sum "$(basename "$package")" > "$(basename "$package").sha256")
    echo "Wrote $package and $package.sha256"
fi
