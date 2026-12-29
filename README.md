# Voile

**The Windows runtime of [Obelisk](https://github.com/Zagrios/obelisk).** Voile runs Windows games on Apple silicon Macs, as Proton runs them for Steam on Linux.

This repository holds the recipe that builds the runtime from its pinned sources, and publishes it as releases. Obelisk downloads the release it pins with the first Windows game: players never need anything from here.

## Contents

- [What is inside](#what-is-inside)
- [Building](#building)
- [Using a development build](#using-a-development-build)
- [Wine macOS ARM](#wine-macos-arm)
- [The Linux engine](#the-linux-engine)
- [How Obelisk runs a game](#how-obelisk-runs-a-game)
- [Releases](#releases)
- [Sources and pinning](#sources-and-pinning)
- [D3DMetal](#d3dmetal)
- [Graphics backends](#graphics-backends)
- [Tests](#tests)
- [License](#license)
- [Related repositories](#related-repositories)

## What is inside

One release carries all three engines. The two built from voile-wine share the same source tree.

| | macOS engine | Linux engine | Wine macOS ARM |
|---|---|---| --- |
| **Runs** | Every Windows game by default | Games whose anti-cheat supports Linux, such as Easy Anti-Cheat in Rocket League and ELDEN RING | Selected per game on macOS 27 or later |
| **Wine** | [voile-wine](https://github.com/Zagrios/voile-wine) built for macOS x86_64, under Rosetta | voile-wine built for Linux x86-64, run by [voile-lkd](https://github.com/Zagrios/voile-lkd) in native arm64 processes, with no virtual machine; its i386 PE modules run 32-bit programs through new WoW64, on the same x86-64 unix side | [Mach9](https://github.com/athei/mach9) built for macOS arm64, with FEX for x86 code |
| **Direct3D** | Apple's D3DMetal (11, 12) for 64-bit games, or DXMT (10, 11), which also renders 32-bit games | [Neptune](https://github.com/Zagrios/neptune), rendering with DXMT (11) or D3DMetal (11, 12), for 64-bit games only: its DLLs are 64-bit, so 32-bit programs have no Direct3D yet | DXMT with optional MetalFX upscaling |
| **Steam** | Proton's `lsteamclient` and `steam.exe`, with Valve's `steamclient` libraries | The same, with Valve's Linux `steamclient.so` | Proton’s ARM64X and i386 bridge with Valve’s Windows libraries |
| **Xbox** | voile-wine's `xgameruntime.dll`, the runtime Xbox PC games reach Xbox through | The same | Unavailable |
| **Built by** | `scripts/build.sh` | `scripts/build-linux.sh` | `scripts/build-mach9.sh` |

The macOS engine also ships FreeType and GnuTLS, which backs Windows HTTPS, built for x86_64 beside Wine's unix libraries, and Wine Mono for .NET games. It ships GStreamer too, with the plugins CrossOver ships, so games play their videos and sounds through Media Foundation, DirectShow and WMReader: macOS decodes them with VideoToolbox (H.264, HEVC, MPEG-2) and AudioToolbox (AAC, MP3). Like CrossOver, it has no FFmpeg, so WMV and WMA do not play. The two voile-wine builds share `obelisk-input`, voile-lkd's gamepad service, which voile-wine's `winebus.sys` reads.

## Building

You need a Mac with Apple silicon, Rosetta and Xcode.

```sh
git clone --recursive https://github.com/Zagrios/voile.git
cd voile
brew install bison cmake meson ninja pkgconf
brew install llvm@15 zstd            # for DXMT, in the Linux engine
python3 -m pip install mako pyyaml packaging   # for Neptune, in the Linux engine
./scripts/build.sh                   # the macOS engine, in build/stage
```

The build downloads the llvm-mingw cross compiler itself. Wine is built for x86_64 and runs under Rosetta, since it executes the game's x86 code in its own process. DXMT's unix library links LLVM 15, which the build compiles for x86_64 from LLVM's release sources, as DXMT's own CI does: that step takes cmake from your `PATH`. Its Metal shaders need Xcode's Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`). Each step reruns only when its inputs change.

## Using a development build

Run a program against a development prefix in `build/prefix`:

```sh
./scripts/wine-dev.sh winecfg
OBELISK_GRAPHICS=dxmt ./scripts/wine-dev.sh game.exe   # or d3dmetal; Wine's own wined3d otherwise
```

To launch Windows games from a development build of Obelisk, install the runtime where Obelisk looks for it, then run Obelisk from its own checkout:

```sh
./scripts/install-dev.sh             # into Obelisk's <library>/Voile/current
```

`Voile/current` takes precedence over the release Obelisk pins. A `winedebug` file at the root of an installed runtime replaces Obelisk's default Wine debug channels, for example `err+all,+steamclient`. Obelisk writes Wine's output to `~/Library/Logs/Obelisk/<store>/`, such as `Steam/wine-<appid>.log`, after a first line that names the engine, the graphics backend, D3DMetal's ray tracing where it applies, the Voile release (`development` for `Voile/current` without a `runtime.json`) and the launch arguments the player added, for example:

```
obelisk: engine=wine-macos graphics=d3dmetal ray_tracing=on voile=v26.3.0-15 arguments=-dx11
```

## Wine macOS ARM

The experimental third engine is [Mach9](https://github.com/athei/mach9). On macOS 27 or later its Wine runs natively and FEX translates the Windows program's x86 code. Obelisk offers DXMT, MetalFX upscaling and a frame cap. Xbox games use the other engines for their `xgameruntime.dll`.

Run `./scripts/build.sh`, then `./scripts/build-mach9.sh`. The latter reuses llvm-mingw and the same patched Proton sources, and checks both Mach9 downloads against the SHA-256 values in `sources.json`. Update `mach9` and `mach9-dev` together. Only the runtime goes into the release. The SDK supplies the tools, headers and import libraries used to build the bridge.

The **Check for Mach9 updates** workflow runs daily and on demand. It opens a draft pull request for each new stable release with both archive checksums. Review and test it before merging. Closing the pull request skips that version.

A release or `./scripts/install-dev.sh` puts `build/mach9/stage` in `arm64/` beside `linux/`. Preserve these paths when copying a release.

- `wine.app` is Mach9's signed bundle. Keep its `bin`, `lib` and `share` links and launch through `arm64/bin/wine`. The licences and sources remain in `arm64/share/licenses/`.
- `bridge/` holds Proton's `steam.exe` and `lsteamclient.dll` for ARM64X and i386, and `aarch64-unix/lsteamclient.so`. Obelisk sets `WINEDLLPATH` to this folder and copies the Windows files into a Steam game's prefix.
- `steam` links to the release's `../steam` for Valve's Windows libraries.

## The Linux engine

Games whose anti-cheat supports Linux run through voile-wine built for x86-64 **Linux**, which voile-lkd runs in native macOS arm64 processes: FEXCore translates the x86-64 code and LKD serves the Linux system calls, with no virtual machine. The anti-cheat loads its Linux module. Obelisk picks this engine for the games it knows need it.

### Building it

```sh
./scripts/build.sh                   # first: its Wine tools and llvm-mingw build the Linux Wine
./scripts/build-linux.sh             # result in build/linux/stage
```

voile-lkd, Neptune and DXMT build from their submodules like Wine, in their own checkouts, and lose their debug information on the way into the stage. DXMT links LLVM 15 from Homebrew's `llvm@15`, with zstd and libunwind, statically: its library needs only macOS, and the build stops if it links anything else. Its Metal shaders need Xcode's Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`). `package.sh` lays the Linux engine in the release's `linux` folder, so one download holds both engines. `install-dev.sh` installs a development build in `<library>/Voile/current/linux` when it is built.

### What it holds

| Folder | Contents |
|---|---|
| `wine/` | voile-wine (the `wine` submodule) cross-built for Linux by `build-linux.sh`, with zig and llvm-mingw. Its PE modules are built for x86-64 and i386: new WoW64 runs 32-bit programs in 64-bit processes with the i386 ones, and its unix side, in `lib/wine/x86_64-unix`, is x86-64 only. Its Linux-only drivers talk to wsd: `wineobelisk.drv` (display, input), `wineobeliskaudio.drv` (audio), `nptunix` (Direct3D frames). Proton's `lsteamclient` (`lsteamclient.dll` and `lsteamclient.so`) and `steam.exe` are built into it like the macOS runtime's. Its `winegstreamer`, built against the root's GStreamer with the headers of Debian's `-dev` packages, plays the videos and sounds games play through Media Foundation, DirectShow and WMReader, with the GStreamer plugins of the root's `lock-media.json`. On this engine FFmpeg decodes them, through gst-libav (H.264, AAC, WMV, WMA...), where the macOS engine uses Apple's decoders. |
| `engine/` | `fexdarwin-run`, `wsd`, `wsdctl`, `obelisk-input` and `run-with-timeout.sh` from the `voile-lkd` submodule, built by `build-linux.sh`. |
| `graphics/` | Neptune's render server (`virgl_test_server`, `virgl_render_server`) for arm64, built from the `neptune` submodule, and DXMT's `dxmt-native.framework`, built from the `dxmt` submodule. |
| `graphics/x86_64/` | The same render server for x86_64, which runs under Rosetta, and UTM's [d3dmetal-native](https://github.com/utmapp/d3dmetal-native) (`lib/libd3dmetal-native.dylib`, MIT, the pinned `d3dmetal-native` source with `patches/d3dmetal-native`), which hosts Apple's D3DMetal in it. D3DMetal is x86_64 only. The backend loads the runtime's own `lib/external/D3DMetal.framework`, unmodified: the Linux engine has no copy. |
| `steam/` | Valve's Linux `steamclient.so` and `crashhandler.so` in `linux64/`, from the `steam-linux` package of Valve's client CDN (`bins_sdk_ubuntu12`, the build of Obelisk's macOS `steamclient.dylib`), unmodified. `steamclient.dll` and `steamclient64.dll` are links to the release's `steam/` folder. |
| `guest/` | `steam-hostpid.so`, from voile-lkd, built with zig. Preloaded in the guest, it makes Valve's `steamclient.so` report the macOS pid of its process, which Obelisk's Steam host checks. |
| `windows/` | Neptune's 64-bit `d3d11.dll`, `dxgi.dll` and `d3d12.dll`, built from the `neptune` submodule, which a launch copies into the prefix (`WINEDLLOVERRIDES=d3d11,dxgi,d3d12=n`). |
| `root/` | The Debian trixie amd64 root the guest runs on, the `debian-root` archive (`linux/root`, `import-debian-root.sh`), plus `/etc/ld.so.preload`, which names `/opt/obelisk/steam-hostpid.so`. |

### How a launch assembles it

In what follows, `RUNTIME` is the Linux engine's runtime, the release's `linux` folder.

A launch starts wsd and the render server under a supervisor, with `RENDER_SERVER_EXEC_PATH=graphics/libexec/virgl_render_server`, `NPT_BACKEND=dxmt` and the DXMT library paths. It then starts `engine/fexdarwin-run` with `FEXDARWIN_LKD=1`, `FEXDARWIN_ROOT=root` read-only, and binds for `/opt/wine`, the home with the prefix, the game and `/run/obelisk` (wsd's socket folder). voile-lkd's `tools/dev/eac-run.py` and `docs/V1.md` describe a whole session.

**Direct3D 12** needs the D3DMetal backend, since DXMT has no Direct3D 12. The launch then starts `RUNTIME/graphics/x86_64/bin/virgl_test_server` with the same arguments instead of the arm64 one, and with:

```sh
RENDER_SERVER_EXEC_PATH="$RUNTIME/graphics/x86_64/libexec/virgl_render_server"
NPT_BACKEND=d3dmetal
NPT_D3D11_LIBRARY_PATH="$RUNTIME/graphics/x86_64/lib/libd3dmetal-native.dylib"   # and NPT_DXGI_, NPT_D3D12_
D3DMETAL_FRAMEWORK_PATH="$RUNTIME/../lib/external/D3DMetal.framework"
```

**Steam games** reach Obelisk's Steam host the way the macOS engine's do, through `steam.exe` and lsteamclient, whose Linux side loads `$HOME/.steam/sdk64/steamclient.so` in the guest.

- The launch binds `RUNTIME/steam` read-only (for example at `/opt/steam`) and points the guest home's `.steam/sdk64` at its `linux64` folder.
- The prefix gets `RUNTIME/steam/steamclient.dll` and `steamclient64.dll` in `C:\Program Files (x86)\Steam`, where the runtime's ntdll redirects them to lsteamclient.
- The launch binds `RUNTIME/guest` read-only at `/opt/obelisk`, or the host drops the game's connection. The root's `/etc/ld.so.preload` has glibc's loader preload `/opt/obelisk/steam-hostpid.so` in every guest process, even in a game that Easy Anti-Cheat starts without the launch's `LD_PRELOAD`. A launch without that bind still runs: the loader writes one `cannot be preloaded ... ignored` line for each process and goes on.

## How Obelisk runs a game

Each Windows installation has a prefix per engine under `<library>/Prefixes`. Mach9 prefixes start with `arm64-`. Obelisk creates it on the first launch and copies Valve's `steamclient.dll` and `steamclient64.dll` into `C:\Program Files (x86)\Steam`.

A Steam game starts behind Proton's `steam.exe`, and lsteamclient connects it to Obelisk's Steam host. The prefix's user folders stay inside it instead of linking to the Mac home, and Steam Auto-Cloud maps its Windows roots, such as `%WinAppDataLocalLow%`, into the prefix's `crossover` profile. Files a game writes through the SDK's RemoteStorage never enter the prefix: lsteamclient hands them to the macOS Steam engine, whose storage Obelisk syncs as for a macOS game.

Obelisk's Steam host runs Valve's client without its controller service, so Steam Input finds no controller there. A game profile can set `OBELISK_STEAM_INPUT=1`: lsteamclient then serves XInput's gamepads through SteamInput005 to 007 as Xbox controllers, with the actions of the game's action manifest and its Xbox layout, and rumble back through XInput (`patches/lsteamclient/0003-steam-input-from-xinput.patch`). With the variable set and no manifest, Steam Input reports no controller.

**Xbox PC games** load `xgameruntime.dll`, which Windows gets from Gaming Services. voile-wine builds its own from [xodus-gaming/xgameruntime](https://github.com/xodus-gaming/xgameruntime). It signs the player in to Xbox with the Microsoft account tickets it asks of Obelisk's Game session, over the Unix socket `WINE_OBELISK_XBOX_SOCKET` names, in [xodus-service](https://github.com/xodus-gaming/xodus)'s protocol; without that variable it looks for xodus-service itself. An Xbox package keeps its programs sealed on disk: once the store granted the licence, Obelisk writes their plaintext into a folder that lasts as long as the Game session, and Wine opens it wherever a program names a sealed file of the installation (`WINE_OBELISK_SEALED` names the installation, `WINE_OBELISK_UNSEALED` that folder). A game's save files stay in its prefix, under `%LOCALAPPDATA%\XGameSaveFiles`: syncing them with Xbox is not supported yet, and most of the runtime's other services still answer that they are not implemented.

## Releases

A release is a tag `v<CrossOver version>-<revision>`, such as `v26.3.0-1`. The revision counts the releases built on one CrossOver version.

```sh
brew install xz                      # package.sh compresses with it, on every core
./scripts/package.sh v26.3.0-1       # build/release/voile-v26.3.0-1.tar.xz and its .sha256
./scripts/publish.sh v26.3.0-1       # the GitHub release, tagged on the packaged commit
```

`package.sh` refuses uncommitted changes, builds all three engines on macOS 27 and strips the two voile-wine builds. It extracts the archive and runs the 64-bit and 32-bit `cmd.exe` with both voile-wine builds. On Mach9 it verifies the signature and loads the Steam bridge from 64-bit and 32-bit test programs in a fresh prefix. A Linux-engine run fails if it lasts more than 10 minutes or ends on a signal, even when `cmd.exe` printed its version. The archive holds one folder with:

- the runtime, with Valve's steamclient libraries in `steam/` and Wine Mono in `share/wine/mono`,
- the graphics backends: D3DMetal's DLLs in `lib/d3dmetal` and its framework in `lib/external`, laid in after stripping so they stay unmodified, with Apple's notices in `licenses/d3dmetal`, and DXMT's in `lib/dxmt`,
- the Linux engine in `linux/`, with its licenses in `licenses/linux`,
- Mach9 in `arm64/`, including its own licences,
- an empty `eos-overlay-v1` file in each engine's directory (the root, `linux/` and `arm64/`) indicating support for Epic's optional social overlay,
- the other components’ licences in `licenses/`,
- `runtime.json`, which names its contract with Obelisk, its CrossOver and Mach9 versions, its voile, voile-wine, Proton and DXMT commits, and in `linux` the Linux engine's parts.

A `-dev` suffix, such as `v26.3.0-13-dev`, packages a local build to try before a release; `publish.sh` refuses it. `publish.sh` needs the packaged commit pushed. It creates the tag when it is missing and refuses one on another commit. With `--draft`, the release stays a draft, and GitHub creates the tag when it is published.

The Release workflow does both on GitHub, from a clean checkout of `main` on an Apple silicon runner with macOS 27. Start it from the Actions tab with **Run workflow** and the version. It refuses a version that isn't `v<CrossOver version>-<revision>` or that already has a release, moves the submodules to their `main` and commits that to `main`, runs `package.sh`, and drafts the release with `publish.sh --draft`. Its notes name the components, then GitHub's generated notes since the previous runtime release follow. Check the draft, then publish it.

Publishing a release offers it to Obelisk. The Feed workflow writes its entry into `voile-feed.json` on `main`: the archive's URL, size and SHA-256, the contract `CONTRACT` names at its commit, and the release's notes. A pre-release, published with GitHub's pre-release box ticked, goes in the feed's `prereleases` list instead, which only players who turn on beta versions in Obelisk take, and an older Obelisk never reads; turning it into a release moves its entry. The workflow then signs the file with the `VOILE_FEED_KEY` secret into `voile-feed.json.sig`. Each time a Windows game launches, Obelisk reads the feed and offers the newest release of its own contract to the player, with the notes of each release newer than theirs: they take it before the game starts, or skip it for this launch, unless the game needs it. Run the Feed workflow from the Actions tab with a version to write its entry again, such as after editing its notes, or with a reason to withdraw the release: Obelisk then leaves it for the newest one left. Running it with an empty reason puts the release back.

Pre-releases are betas, `v<CrossOver version>-<revision>.beta<n>` such as `v26.3.0-26.beta1`, which come after `v26.3.0-25` and before `v26.3.0-26`. The Beta workflow makes them: every two hours, when `main` or the `main` of a submodule changed since the newest version published, release or beta (Markdown, `voile-feed.json` and `.github` aside, as `scripts/beta.sh` says), it builds the next beta with the Release workflow and publishes it at once, with the commits since as notes, then runs Feed, since a release the workflow's own token makes starts no workflow. The next beta continues the newest beta's revision, else takes the revision after the newest release, and a new CrossOver version in `sources.json` starts again at revision 1. A deleted beta's number is never used again, since its tag stays. A beta that failed is built again only once something changed, or when Beta is run by hand. The feed keeps no beta older than the newest release, unless it is withdrawn, and betas are never posted on Discord.

`CONTRACT` counts the changes to what Obelisk relies on in a runtime: its paths, the variables its Wine reads, the Linux engine's launch, the Steam bridge's files. Raise it, and Obelisk's along with it, whenever one of them changes; a fix inside the runtime keeps it. Obelisk's [docs/CONTRACT.md](https://github.com/Zagrios/Obelisk/blob/main/docs/CONTRACT.md) lists what it covers. `scripts/feed-key.sh` made the signing key; a new one needs a new Obelisk.

## Sources and pinning

- **Submodules**, following the `main` branch named in `.gitmodules`, for the components that are git repositories and build from source. The Release workflow moves each to the latest commit of its `main` and commits that move before it builds, so a release's commit names the commits it built. Locally, `git submodule update --remote` does the same move; a checkout without it builds the commits Voile last recorded.
  - `wine` is [voile-wine](https://github.com/Zagrios/voile-wine): CrossOver's open-source Wine on its `crossover` branch, Obelisk's changes as commits on `main`. Wine builds straight from this checkout, so a local edit rebuilds it. Its changes are commits there, never patches here.
  - `voile-lkd` is [voile-lkd](https://github.com/Zagrios/voile-lkd), the Linux engine's host programs, with FEX as its own submodule.
  - `neptune` is [Neptune](https://github.com/Zagrios/neptune), the Direct3D driver of the Linux engine and its render server.
  - `dxmt` is [Zagrios/dxmt](https://github.com/Zagrios/dxmt), Direct3D 10 and 11 on Metal: upstream DXMT, the commits of UTM's native backend it needs, and a Windows-layout `WCHAR`. `build.sh` builds its Wine DLLs, 32- and 64-bit, and `build-linux.sh` its native library for the render server.
- **Archives**, pinned by URL and SHA-256 in `sources.json`: the CrossOver tarball for FreeType, GnuTLS and GMP, Nettle, Proton, Valve's steamclient libraries for Windows and Linux, Wine Mono and its license, D3DMetal, LLVM's sources for DXMT, d3dmetal-native and llvm-mingw, and the Linux engine's zig, Debian root and Debian headers. A mismatch stops the build.
- **Patches**, `patches/<component>/NNNN-name.patch`, applied in order onto the sources of an archived component, today Proton's `lsteamclient` and UTM's `d3dmetal-native`. A patch that no longer applies stops the build.

Proton's `lsteamclient` and `steam_helper` keep their own licenses. They are downloaded at build time and never copied into this repository.

The `debian-root` archive, which this repository does not build, is imported like D3DMetal: its import script packs it into `build/downloads` and prints the release to publish and the checksum for `sources.json`.

## D3DMetal

D3DMetal translates Direct3D 10, 11 and 12 to Metal, for 64-bit games. The Game Porting Toolkit's license lets anyone distribute its Redistributables, the toolkit's `redist` folder, on their own: unmodified, for non-commercial purposes and with Apple's notices. Obelisk is free, so the runtime ships them that way.

Downloading the toolkit takes an Apple developer account, so this repository publishes the Redistributables as they are in a `d3dmetal-<version>` release, which `sources.json` pins. A new toolkit version becomes a new release:

```sh
./scripts/import-d3dmetal.sh ~/Downloads/Game_Porting_Toolkit_4.0_beta_2.dmg
```

The script packs `build/downloads/d3dmetal-4.0-beta2.tar.xz` and prints the command that publishes it, with the checksum `sources.json` then needs.

The build extracts D3DMetal into `build/d3dmetal`, apart from `build/stage`, which stays Wine's own. To run it locally:

```sh
OBELISK_GRAPHICS=d3dmetal ./scripts/wine-dev.sh game.exe
```

## Graphics backends

The macOS engine has two backends for Direct3D 10 to 12, each in its own folder beside Wine's `lib/wine`, never over it:

| Folder | Backend | Renders |
|---|---|---|
| `lib/d3dmetal` | Apple's D3DMetal (`x86_64-windows`, `x86_64-unix`), with its framework in `lib/external`, and Wine's own 64-bit `d3d10core.dll` | Direct3D 11 and 12, 64-bit programs only |
| `lib/dxmt` | DXMT (`i386-windows`, `x86_64-windows`, and `x86_64-unix/winemetal.so` for both) | Direct3D 10 and 11, 32- and 64-bit programs |

Without either, a game gets Wine's own wined3d, which stops at Direct3D 11's feature level 10_1 on macOS. dxgi is one per process, so a game has one backend: on DXMT it has no Direct3D 12.

voile-wine searches the folders `WINEDLLPATH_PREPEND` names, in order, before its own `lib/wine`, as CrossOver puts a bottle's backend ahead of Wine's DLLs. Obelisk names the backend a game's launch settings pick:

- D3DMetal: `lib/d3dmetal:lib/dxmt`. 64-bit programs find D3DMetal's DLLs; 32-bit ones, which D3DMetal has none for, find DXMT's. D3DMetal has no `d3d10core.dll`, and DXMT's asks d3d11 for `D3D11CoreCreateDevice`, which D3DMetal's lacks: Wine's own sits in `lib/d3dmetal`, so 64-bit programs never find DXMT's, and D3DMetal refuses their Direct3D 10 devices with an error instead.
- DXMT: `lib/dxmt`.

Wine loads one of these DLLs only through its placeholder in the prefix, the file `wineboot` copies into `system32` and `syswow64` for each DLL of the folders it searches. Obelisk runs `wineboot` with every backend's folder, and updates a prefix once when its runtime brings a new backend. Obelisk also sets:

- `CX_APPLEGPTK_LIBD3DSHARED_PATH`, which makes CrossOver's Wine preload `libd3dshared.dylib`, which D3DMetal's unix libraries need.
- `D3DMETAL_FRAMEWORK_PATH`, the framework's binary, `lib/external/D3DMetal.framework/D3DMetal`. Outside the layout of Apple's toolkit, D3DMetal's unix libraries do not find their framework by themselves.
- `CX_ACTIVE_GRAPHICS_BACKEND`, `d3dmetal` or `dxmt`. voile-wine reports the hardware scheduling Direct3D 12 expects for D3DMetal alone.
- D3DMetal's options. With ray tracing off, `D3DM_SUPPORT_DXR=0`: D3DMetal 4.0 offers ray tracing tier 1.1 by default.

DLSS runs on MetalFX through D3DMetal's `nvngx-on-metalfx`, which the package also carries as `nvngx.dll` and `nvngx.so`, the names a game's NGX and Wine's loader look for. A game finds `nvngx.dll` through the folder `HKLM\SOFTWARE\NVIDIA Corporation\Global\NGXCore` names. With `D3DM_ENABLE_METALFX=1`, D3DMetal's DXGI factory sets that value to the prefix's `system32` and presents an NVIDIA adapter, but only while the prefix's `nvapi64.dll` is Wine's placeholder: over a copy of D3DMetal's own `nvapi64.dll`, which wineboot leaves there when D3DMetal's folder is first in the DLL search, or over none, it erases the value. So a launcher copies `nvngx.dll` into `system32` and makes `nvapi64.dll` there a placeholder; Wine still loads D3DMetal's `nvapi64` from the runtime.

## Tests

- `tests/process-rules.sh <runtime>` uses an isolated prefix to check renderer selection, argument defaults, the bundled Direct3D 12 core and the Epic launcher handoff. A process keeps its explicit `-key=value` when a profile suggests a different value. Its children select their own rules by executable path.
- `tests/d3d11-smoke.c` presents 120 frames and prints the adapter and feature level it got. wined3d stops at 10_1; D3DMetal reports "AMD Compatibility Mode" at 11_0, and DXMT the Mac's GPU at 11_0, built 32-bit as well as 64-bit.
- `tests/d3d12-features.c` prints what a Direct3D 12 game learns before it picks its features: the adapter and its vendor and device ids, the ray tracing tier, and whether DLSS answers through `nvngx.dll`, found as NVIDIA's loader finds it.
- `tests/mf-video-smoke.c` plays a movie through Media Foundation's source reader, as games do, and prints the formats it found and what it decoded. Given the colour of the movie's first frame, it also checks the pixels.
- `tests/mf-h264-decoder.c` decodes an H.264 byte stream through Media Foundation's H.264 decoder transform, as engines that read the movie file themselves do. Given the luma of the first frame's centre, it also checks the pixels. On macOS the decoder offers no NV12, which CrossOver's Wine leaves out there.
- voile-wine keeps the tests of its own additions in its `voile/tests`. Its `run.sh` runs those that need no Wine: the wire of the Xbox runtime's host service against a host the test plays, and which file stands for a sealed one. Given `WINE`, it also runs the Xbox runtime's task queues and asynchronous calls as a title uses them, and a game whose program and library are sealed.
- `tests/wow64-force-exec.c` is a 32-bit program that forces exec permission, as Wine's loader does for a module without NX_COMPAT, then makes a few syscalls and exits 0. A runtime that loses the syscall dispatcher page at that point dies with "stack overflow" instead.

## License

Everything in this repository is licensed under the GNU General Public License v3.0 (see `LICENSE`), except the patches in `patches/`, which keep the license of the code they patch. D3DMetal, which the runtime downloads and ships unmodified, keeps Apple's license. Every other component keeps its own license, shipped in the release's `licenses/` folder.

## Related repositories

| Repository | Role |
|---|---|
| [Obelisk](https://github.com/Zagrios/obelisk) | The Mac app: Steam, Epic Games and GOG libraries, downloads and launches |
| **Voile** | The Windows runtime Obelisk installs |
| [voile-wine](https://github.com/Zagrios/voile-wine) | The Wine for Rosetta and Linux |
| [Mach9](https://github.com/athei/mach9) | The signed ARM64 Wine and its SDK |
| [voile-lkd](https://github.com/Zagrios/voile-lkd) | The Linux engine: x86-64 Linux programs in native macOS processes |
| [Neptune](https://github.com/Zagrios/neptune) | Direct3D for the Linux engine |
| [FEX](https://github.com/Zagrios/FEX) | FEX-Emu with its macOS port, which voile-lkd translates x86-64 code with |
| [dxmt](https://github.com/Zagrios/dxmt) | DXMT, Direct3D 10 and 11 on Metal, for the macOS engine and Neptune's render server |
