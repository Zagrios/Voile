#!/bin/bash
# Run against a packaged or development Rosetta runtime. No game required.
set -euo pipefail
runtime="$(cd "${1:?pass the runtime directory}" && pwd)"
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
unset WINE_OBELISK_PROCESSES WINE_OBELISK_AGILITY WINE_OBELISK_EPIC_APP WINE_OBELISK_EPIC_SIGNAL WINE_OBELISK_EPIC_UPDATER
export WINEPREFIX="$work/prefix" WINEDEBUG=-all WINEMSYNC=1
trap '"$runtime/bin/wineserver" -k 2>/dev/null || true; rm -rf "$work"' EXIT
export WINEDLLOVERRIDES='mscoree,mshtml=;winemenubuilder.exe=d'
export WINEDLLPATH_PREPEND="$runtime/lib/d3dmetal:$runtime/lib/dxmt"
export CX_ACTIVE_GRAPHICS_BACKEND=d3dmetal
export CX_APPLEGPTK_LIBD3DSHARED_PATH="$runtime/lib/external/libd3dshared.dylib"
export D3DMETAL_FRAMEWORK_PATH="$runtime/lib/external/D3DMetal.framework/D3DMetal"
cd "$work"
mkdir "Some Vendor" Other Other/D3D12-REDIST
"$root/build/toolchain/llvm-mingw/bin/x86_64-w64-mingw32-gcc" -Wall -Werror \
    "$root/tests/process-rules.c" -o "Some Vendor/Launcher.exe"
cp "Some Vendor/Launcher.exe" Other/Launcher.exe
cp Other/Launcher.exe Other/DirectX.exe
cp Other/Launcher.exe Other/Game.exe
cp Other/Launcher.exe Other/Render.exe
echo '__declspec(dllexport) int fixture_marker = 1;' > core.c
"$root/build/toolchain/llvm-mingw/bin/x86_64-w64-mingw32-gcc" -shared core.c -o Other/D3D12-REDIST/D3D12Core.dll
wine="$runtime/bin/wine"
"$wine" wineboot --init
"$wine" "$PWD/Some Vendor/Launcher.exe" metal
export WINE_OBELISK_PROCESSES=$'\\Render.exe\t\t-driver=default'
"$wine" "$PWD/Other/Render.exe" metal default
"$wine" "$PWD/Other/Render.exe" metal default -driver-extra=other
"$wine" "$PWD/Other/Render.exe" metal custom -DRIVER=other
"$wine" "$PWD/Other/Render.exe" metal custom "-driver=two words"
"$wine" "$PWD/Other/Launcher.exe" metal
export WINE_OBELISK_PROCESSES=$'\\some vendor\\LAUNCHER.EXE\twined3d\t-existing --added\n\\DirectX.exe\tdxmt\t'
"$wine" "$PWD/Other/Game.exe" metal
export WINE_OBELISK_AGILITY="Z:${PWD//\//\\}\\Other\\Game.exe"
"$wine" "$PWD/Other/Game.exe" metal sdk
"$wine" "$PWD/Other/Launcher.exe" metal
"$wine" "$PWD/Other/DirectX.exe" dxmt
"$wine" "$PWD/Some Vendor/Launcher.exe" wine --type=renderer
status=0
"$wine" "$runtime/lib/obelisk/process-v1/EpicGamesLauncher.exe" \
    "Z:${PWD//\//\\}\\Some Vendor\\Launcher.exe" wine "two words" -existing || status=$?
if [[ "$status" != 19 ]]; then
    echo "Expected the child's status 19, got $status" >&2
    exit 1
fi
parent="$runtime/lib/obelisk/process-v1/EpicGamesLauncher.exe"
export WINE_OBELISK_EPIC_APP=TestTitle WINE_OBELISK_EPIC_UPDATER='\Other\Launcher.exe'
export WINE_OBELISK_EPIC_SIGNAL='C:\requested'
program="Z:${PWD//\//\\}\\Other\\Game.exe"
"$wine" "$parent" "$program" update other
test ! -f "$WINEPREFIX/drive_c/requested"
"$wine" "$parent" "$program" update same
test -f "$WINEPREFIX/drive_c/requested"
scheme='HKLM\Software\Classes\com.epicgames.launcher'
if "$wine" reg query "$scheme" &>/dev/null; then exit 1; fi
user_scheme='HKCU\Software\Classes\com.epicgames.launcher'
"$wine" reg add "$user_scheme" /ve /d personal /f
"$wine" "$parent" "$program" user-handler
"$wine" reg query "$user_scheme" | grep -q personal
"$wine" reg delete "$user_scheme" /f
"$wine" reg add "$scheme" /ve /d existing /f
"$wine" "$parent" "$program" metal sdk
"$wine" reg query "$scheme" | grep -q existing
echo "Process rules passed"
