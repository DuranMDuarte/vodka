#!/usr/bin/env bash
# Cross-build the Windows CLI and shader replacements from a Linux checkout.
# Based on XiRIseven's #204 and LarpCity's Linux scripts.
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

case ${1:-} in
    ''|--check-deps) ;;
    -h|--help) echo 'Usage: bash linux/build.sh [--check-deps]'; exit 0 ;;
    *) echo 'Usage: bash linux/build.sh [--check-deps]' >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || { echo 'Pass only one build option.' >&2; exit 2; }
target=x86_64-pc-windows-msvc
channel=${RUSTUP_TOOLCHAIN:-$(sed -n 's/^channel = "\([^"]*\)".*/\1/p' rust-toolchain.toml)}
export RUSTUP_AUTO_INSTALL=0 RUSTUP_TOOLCHAIN="$channel"
for tool in rustup cargo cargo-xwin clang-cl llvm-lib lld-link "${DXC:-dxc}"; do
    if ! type -P "$tool" >/dev/null; then
        echo "Missing $tool. See the source build instructions in linux/README.md." >&2
        exit 1
    fi
done
# A compiler on PATH can still fail to load on an older distribution.
export DXC
DXC=$(realpath -- "$(type -P "${DXC:-dxc}")")
if ! "$DXC" --version >/dev/null; then
    echo 'Cannot run DXC. Choose a Linux build compatible with your glibc and set DXC to its executable.' >&2
    exit 1
fi
if ! rustup target list --installed --toolchain "$channel" | grep -Fx "$target" >/dev/null; then
    echo "Install the Rust target with: rustup toolchain install $channel --profile minimal --target $target" >&2
    exit 1
fi
if [[ ${1:-} == --check-deps ]]; then
    echo "Build tools found for Rust $channel ($target)."
    if [[ -n ${LARP_FFX_DIR:-} ]]; then
        echo "FidelityFX SDK files (FSR 3.1 frame generation fixes): read from LARP_FFX_DIR ($LARP_FFX_DIR)."
    elif bash linux/fetch-ffx.sh --check; then
        echo 'FidelityFX SDK files (FSR 3.1 frame generation fixes): present.'
    else
        echo 'FidelityFX SDK files (FSR 3.1 frame generation fixes): missing; the build fetches them (needs network).'
    fi
    exit 0
fi

# The FSR 3.1 frame generation fixes are built from FidelityFX SDK files the
# build never fetches itself. Without them vodka.exe is built without the fixes.
if [[ -z ${LARP_FFX_DIR:-} ]] && ! bash linux/fetch-ffx.sh --check; then
    echo 'Fetching the FidelityFX SDK v2.4.0 files for the FSR 3.1 frame generation fixes...'
    if ! bash linux/fetch-ffx.sh; then
        echo 'warning: the FidelityFX SDK files could not be fetched: vodka.exe is built without the FSR 3.1 frame generation fixes. Run ./linux/fetch-ffx.sh when online and build again, or name an SDK checkout in LARP_FFX_DIR (patches/README.md).' >&2
    fi
fi

export RUSTFLAGS=${RUSTFLAGS:--C target-cpu=x86-64-v3}
cargo xwin build --locked --release --target "$target" -p larp
printf 'Built %s/%s/release/vodka.exe and target/shader-replace/\n' "${CARGO_TARGET_DIR:-target}" "$target"
