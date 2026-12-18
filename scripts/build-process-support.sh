#!/bin/bash
# Keep the Epic parent outside the game and its prefix. Its directory versions
# the optional per-process contract with Obelisk.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
dest="${1:?missing runtime directory}/lib/obelisk/process-v1"
mkdir -p "$dest"
"$root/build/toolchain/llvm-mingw/bin/x86_64-w64-mingw32-gcc" \
    -Os -Wall -Wextra -Wno-unused-parameter -Werror -municode -mwindows -s \
    "$root/helpers/epic-parent.c" -o "$dest/EpicGamesLauncher.exe"
