#!/bin/bash
# Exercise the extracted runtime with an empty prefix, never a player's.
set -euo pipefail
RUNTIME="$(cd "$(dirname "$0")/.." && pwd)"
arm="$1/arm64"
prefix="$2"
tools="$RUNTIME/build/toolchain/llvm-mingw/bin"
codesign --verify --strict "$arm/wine.app"
[[ -s "$arm/share/licenses/SOURCES.md" && -x "$arm/bin/wineserver" && -s "$arm/bridge/aarch64-unix/lsteamclient.so" ]]
for file in "$arm/bridge/aarch64-windows/"{lsteamclient.dll,steam.exe}; do
    "$tools/llvm-readobj" --file-headers "$file" | grep 'Format: COFF-ARM64X'
done
export WINEPREFIX="$prefix" WINEDLLPATH="$arm/bridge" USER=crossover WINEMSYNC=1 WINEDEBUG=-all
export WINEDLLOVERRIDES='mscoree,mshtml=;winemenubuilder.exe=d'
"$arm/bin/wine" wineboot --init
"$arm/bin/wineserver" -w
cp "$arm"/bridge/aarch64-windows/{steam.exe,lsteamclient.dll} "$prefix/drive_c/windows/system32/"
cp "$arm"/bridge/i386-windows/{steam.exe,lsteamclient.dll} "$prefix/drive_c/windows/syswow64/"
mkdir -p "$prefix/drive_c/test"
cp "$arm"/steam/steamclient{,64}.dll "$prefix/drive_c/test/"
result="$prefix/drive_c/mach9-bridge.ok"
for arch in x86_64 i686; do
    "$tools/$arch-w64-mingw32-clang" "$RUNTIME/tests/mach9-steam.c" -o "$prefix/drive_c/test/$arch.exe"
    "$arm/bin/wine" 'C:\windows\system32\steam.exe' "$prefix/drive_c/test/$arch.exe"
    "$arm/bin/wineserver" -w
    expected=steamclient.dll
    if [[ "$arch" == x86_64 ]]; then expected=steamclient64.dll; fi
    [[ -f "$result" && "$(<"$result")" == "$expected" ]] || {
        echo "Mach9's $arch Steam probe did not load the bridge" >&2
        exit 1
    }
    rm "$result"
    echo "Mach9: $expected reached lsteamclient through steam.exe"
done
