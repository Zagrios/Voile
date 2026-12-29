#!/bin/bash
# Run build.sh first for llvm-mingw, patched Proton and Valve's DLLs.
# Mach9 signs wine.app. Its SDK builds the bridge outside that bundle.
set -euo pipefail
RUNTIME="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$RUNTIME/build"
DOWNLOADS="$WORK/downloads"
MACH9="$WORK/mach9"
STAGE="$MACH9/stage"
MINGW="$WORK/toolchain/llvm-mingw/bin"
export MACOSX_DEPLOYMENT_TARGET=27.0
source "$RUNTIME/scripts/download.sh"

fail() {
    echo "$*" >&2
    exit 1
}

[[ -x "$MINGW/clang" && -f "$WORK/stamps/proton-sources" && -f "$WORK/steam-windows/steamclient64.dll" ]] ||
    fail "Build the macOS engine first: ./scripts/build.sh"
archive="$(fetch mach9)"
sdk="$(fetch mach9-dev)"
[[ "${archive%.tar.xz}-dev.tar.xz" == "$sdk" ]] || fail "The Mach9 SDK and runtime versions differ"

echo "==> Mach9 and its Steam bridge"
rm -rf "$MACH9/obj" "$MACH9/sdk" "$MACH9/runtime"
mkdir -p "$MACH9/obj" "$MACH9/sdk" "$MACH9/runtime"
tar -xf "$archive" -C "$MACH9/runtime"
tar -xf "$sdk" -C "$MACH9/sdk"
wine="$MACH9/runtime/wine"
# The links bin, lib and share lead into wine.app. Leave all four untouched.
codesign --verify --strict "$wine/wine.app"
mkdir -p "$wine/bridge"/{aarch64-unix,aarch64-windows,i386-windows}
PATH="$MACH9/sdk/wine/bin:$MINGW:$PATH" make -s -C "$MACH9/obj" -f "$RUNTIME/scripts/mach9.mk" \
    -j"$(sysctl -n hw.ncpu)" SDK="$MACH9/sdk/wine" PROTON="$WORK/src-proton" \
    WINE="$RUNTIME/wine" BRIDGE="$wine/bridge"
# As on the Linux engine, the release shares Valve's two Windows libraries.
ln -s ../steam "$wine/steam"
rm -rf "$STAGE"
mv "$wine" "$STAGE"
touch "$STAGE/eos-overlay-v1"
echo "Mach9 runtime: $STAGE"
