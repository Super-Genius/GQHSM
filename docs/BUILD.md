# Building GQHSM

GQHSM builds through CMake using the cmaketemplate `build/` submodule
(initialize it with `git submodule update --init --recursive`) as the
per-platform configure entry point. The root `cmake/` wiring then drives
dotnet over the three solutions, in order:

1. `qf4net/qf4Net.sln` — qf4Net, TestXMLLoader, SampleLighter (target `gqhsm_qf4net`)
2. `StateProto/MurphyPA/Modelling/H2D/src/H2D.sln` — Interfaces, Implementation, QF4NetExtensions, GdiShim (target `gqhsm_h2d`)
3. `StateProto/MurphyPA/Modelling/H2D/src/editor/H2D.Editor.sln` — SkiaAdapter, Editor, Editor.Uno, Editor.Tests (target `gqhsm_editor`)

The order is defense-in-depth, not load-bearing: the H2D solution's
`MurphyPA.H2D.QF4NetExtensions` project carries a cross-repo
`ProjectReference` to `qf4net/qf4Net.csproj`, which can order the engine
build inside the H2D build by itself — each target still depends on its
predecessor so the solutions can never interleave (D-13). The editor solution
is the only one that restores NuGet packages (D-09); the first two are
BCL-only.

**Never run cmake from the repo root** — it is not a build entry (the root
CMakeLists.txt fails loudly). Always configure through the scripts below.

## Toolchain prerequisites

CMake ≥ 3.28 and git are required everywhere. The macOS/Linux configure
scripts drive the Ninja generator, so Ninja must be installed there too
(`ninja-build` on Linux; `brew install ninja` or CMake's bundled copy on
macOS). The `project(... LANGUAGES C CXX)` in the template entry points also
needs a working native C/C++ toolchain (Apple clang via full Xcode on macOS,
gcc/clang on Linux, MSVC via the VS generator on Windows).

The build engine is the .NET SDK 9 CLI (`dotnet`), pinned to 9.0.321 by the
repo-root `global.json`: dotnet's upward directory walk finds the pin from
any working directory inside the repo (both solution directories included),
and `rollForward: latestPatch` lets a machine with a newer 9.0.3xx patch
satisfy the same pin without editing it. Configure discovers dotnet through
`DOTNET_ROOT`, `~/.dotnet`, and the system install prefixes — dotnet is
user-space and deliberately NOT assumed to be on PATH, and the ctest rows
inject `DOTNET_ROOT` for the same reason.

Configure never downloads a toolchain — when dotnet is missing (or its
version probe fails), configure exits with the per-OS hint below.

> Historical note: Phase 1 built this tree with Mono's msbuild targeting
> .NET Framework 4.8; the 2026-11-23 pivot to Uno + SkiaSharp on .NET 9
> replaced that toolchain. No Mono components are needed or useful anymore.

### macOS and Linux (dotnet SDK)

Install the SDK user-space with `dotnet-install.sh` (the install script
needs no root and keeps everything under one directory you own):

```bash
curl -fL https://dot.net/v1/dotnet-install.sh -o dotnet-install.sh
chmod +x dotnet-install.sh
./dotnet-install.sh --version 9.0.321   # installs under ~/.dotnet by default
export DOTNET_ROOT="$HOME/.dotnet"      # required — dotnet is not assumed on PATH
```

Put the `DOTNET_ROOT` export in your shell profile. When dotnet is missing,
configure fails loudly with exactly:
`install the .NET SDK 9 user-space with dotnet-install.sh and export DOTNET_ROOT=<install-dir> (default ~/.dotnet) — see docs/BUILD.md`

### Windows (dotnet SDK)

```bat
winget install Microsoft.DotNet.SDK.9
```

(or add the .NET SDK 9 component in the Visual Studio installer). When
dotnet is missing, configure fails loudly with exactly:
`winget install Microsoft.DotNet.SDK.9 (or the Visual Studio installer's .NET SDK 9 component) — see docs/BUILD.md`

### Uno desktop runtime (editor, Phase 3)

The editor solution (`H2D.Editor.sln`) adds one NuGet restore that the other
two solutions do not need. The first build on a machine needs network access
to nuget.org; later builds resolve from the local package cache. The root
`nuget.config` clears every ambient source and allows only nuget.org, and
`global.json` pins the MSBuild SDK (`Uno.Sdk` 6.7.49) and the adapter's
`SkiaSharp` 3.119.2 — the whole transitive closure follows those pins (D-09).

Native requirements per OS, beyond the .NET SDK 9:

- **macOS** — none beyond the dotnet SDK. The Uno macOS native host
  (`libUnoNativeMac`) ships inside the Uno package; the editor launches with
  no Mono, GTK or XQuartz present (proved by the launch row's module audit).
- **Linux** — `libX11.so.6`, fontconfig and freetype. `libGL` is needed only
  if GL-on-X11 is enabled (default off). `ASSUMPTION (verify on the Linux lane)`
  — these are the documented starting assumptions; Phase 6's Linux lane
  confirms or corrects them from a real console log.
- **Windows** — the VC++ 2015-2022 x64 redistributable, which the SkiaSharp
  native DLLs require. `ASSUMPTION (verify on the Windows lane)` — same
  contract: the Windows lane's console log is the evidence that confirms it.

## Configure and build

macOS (the proven lane; Windows and Linux live in their runbooks below):

```bash
scripts/configure.sh osx            # optional 2nd arg Release|Debug (default Release)
cmake --build build/OSX/Release     # runs gqhsm_qf4net, gqhsm_h2d, then gqhsm_editor
ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

Product assemblies land at each project's SDK-style `bin/<Config>/net9.0/`
output path (the Uno app under `net9.0-desktop`; see "Where build outputs
land" below). The `dotnet build` invocations are incremental: after a
reconfigure, make sure the build actually produces outputs newer than the
CMake cache — the `gqhsm_artifacts` row below checks exactly that, so a no-op
rebuild over pre-configure binaries fails the freshness gate by design. The
remedy is to delete the affected `bin`/`obj` output dirs (untracked) and
rebuild, or simply rebuild for real; on a clean clone/CI lane the gate can
never trip.

## Testing

`ctest` with `--no-tests=error` runs seventeen rows in every configured tree:

- `gqhsm_artifacts` — asserts all 11 product assemblies (7 Phase-2 + the
  editor's 4) exist at their `bin/<Config>/net9.0/` paths (the Uno app at
  `net9.0-desktop/`) AND are newer than the tree's CMake cache: stale
  pre-existing binaries can never fake a green build.
- `gqhsm_corpus_{air,flint,fuelmixture,valve,zombieai}` — execute the built
  TestXMLLoader driver over the tracked corpus XMLs (bounded mode, 100
  polls), asserting the `GQHSM-LOADED` marker: a stale binary cannot print
  it (RUN-01).
- `gqhsm_corpus_lighterframe` — the container document loads, the driver's
  document-shape guard fires (`GQHSM-CONTAINER`), and the process exits
  cleanly. The guard is a shape check, not a crash expectation, so the row
  passes identically in Debug (asserts enabled) and Release.
- `gqhsm_samplelighter` — the headless SampleLighter harness runs its full
  five-phase sequence, asserting the final `GQHSM-LIGHTER phase=valve-released`
  marker. Flame ignition is deliberately NOT asserted; the timer-vs-poll
  observation is carried to Phase 3.

Editor rows (Phase 3; quick run: `ctest --test-dir <tree> -R gqhsm_editor --output-on-failure`):

- `gqhsm_editor_load_{air,flint,fuelmixture,lighterframe}` — load one corpus
  document each and assert `GQHSM-DOC-OK file=<leaf>`. The assert is
  file-derived on purpose: `LighterFrame.sm1` ships an empty header name.
- `gqhsm_editor_loadall` — sweeps the tracked sample corpus, asserts
  `GQHSM-DOC-ALL PASS count=8`, plus the truncation guard.
- `gqhsm_editor_interactions` — the 41 labelled gesture checks;
  `GQHSM-INTERACTIONS PASS failures=0`.
- `gqhsm_editor_seam` — `GQHSM-SEAM-COVERAGE 14/14`.
- `gqhsm_editor_render` — renders offscreen and compares against the
  committed golden for this OS; `GQHSM-RENDER-VERIFY PASS` (see below).
- `gqhsm_editor_launch` — starts the real native host once, audits the loaded
  modules and exits; `GQHSM-EDITOR-LAUNCH PASS`. It carries a 120s TIMEOUT so
  a display-less hang becomes a bounded FAIL instead of stalling the suite.
  On a headless Linux box wrap it: `xvfb-run -a ctest --test-dir <tree>
  -R gqhsm_editor_launch --output-on-failure`. Its module audit shells out to
  `lsof` on Unix lanes (macOS ships it; a Linux lane needs the `lsof` package
  present — a missing `lsof` is a bounded FAIL, never a skip; Windows
  enumerates modules in-process). On Windows, Debug direct launches may print
  Uno DevServer connection noise; if observed, run the launch row from a
  Release tree and record it — do not silence the output.

Both configurations are expected green — run the full sequence per config:

```bash
scripts/configure.sh osx Debug   && cmake --build build/OSX/Debug   && ctest --test-dir build/OSX/Debug   --output-on-failure --no-tests=error
scripts/configure.sh osx Release && cmake --build build/OSX/Release && ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

### Editor goldens

The render row compares against `editor/goldens/editor-canvas-<os>.png`
(`macos`, `windows`, `linux` — one committed baseline per OS, D-16). Only the
macOS golden is committed today; on a fresh Windows or Linux machine the row
is RED until that machine generates its golden once:

```bash
StateProto/MurphyPA/Modelling/H2D/src/editor/scripts/regenerate-goldens.sh
```

then commits the PNG. That is intentional: a missing golden is a loud failure,
never a skipped row. An intentional render change regenerates the baseline
with the same script — the comparison tolerance is never widened to make a
diff pass. Because the artifact gate compares mtimes against the CMake cache,
do a real rebuild after a reconfigure before running `gqhsm_artifacts` (an
incremental no-op leaves the assemblies older than the cache and fails by
design).

### Offline proof

`scripts/run-corpus.sh [build-tree]` (default `build/OSX/Debug`) is the
repeatable offline proof: it rebuilds ONLY the two BCL-only solutions
(`--target gqhsm_qf4net gqhsm_h2d`) and runs the corpus/harness rows under a
dead proxy (every proxy variable points at 127.0.0.1:9) with a fresh
`NUGET_PACKAGES` scratch under `build/`, then asserts the scratch stayed empty
(zero package files) and that no egress host patterns appear in the logs. The
editor target is out of scope by target selection: its Uno/SkiaSharp restore
is the single sanctioned network step (D-09) and would correctly fail under a
dead proxy.

## Windows and Linux clean-build runbooks

Each runbook below is a complete clean-machine sequence for its lane. The
command shapes are macOS-proven (2026-11-24): the configure contract, build,
and ctest forms are exactly what the macOS lane proved under a dead proxy;
nothing in the later macOS plans changed a command. The Windows and Linux
executions themselves are PENDING-OWNER — no such machine was reachable —
and a lane counts as done ONLY when its full console log exists as evidence,
never by inference.

Precondition for both lanes: the root branch `gsd/phase-2-tree-conversion`
must be pushed and must carry the submodule gitlink bumps (the phase-2 root
commit that wires cmake to dotnet). Until that commit lands on the remote, a
recursive clone checks out the pre-conversion qf4net/StateProto commits and
the build fails on the old project defects.

### Windows runbook (macOS-proven command set on 2026-11-24)

1. Install the toolchain — CMake ≥ 3.28, git, and the .NET SDK 9 (the
   repo-root global.json pins 9.0.321; winget satisfies it):

   ```bat
   winget install Microsoft.DotNet.SDK.9
   ```

2. Clean recursive clone at the phase branch (CMake and git required):

   ```bat
   git clone --recursive -b gsd/phase-2-tree-conversion https://github.com/klhurley/GQHSM.git
   cd GQHSM
   ```

3. Configure (from the repo root):

   ```bat
   scripts\configure.cmd
   ```

4. Build. Expect the three dotnet invocations in order — `qf4Net.sln` first,
   then `H2D.sln`, then `H2D.Editor.sln` (targets `gqhsm_qf4net`,
   `gqhsm_h2d`, `gqhsm_editor`). The editor build restores its pinned NuGet
   packages from nuget.org on first run:

   ```bat
   cmake --build build\Windows\Release --config Release
   ```

5. Test. Expect seventeen ctest rows — `gqhsm_artifacts` (11 assemblies
   present and newer than the CMake cache), the six `gqhsm_corpus_*` rows,
   `gqhsm_samplelighter`, and the nine `gqhsm_editor*` rows:

   ```bat
   ctest --test-dir build\Windows\Release -C Release --output-on-failure --no-tests=error
   ```

6. No-fetch proof (dead proxy): every proxy variable points at the discard
   port, so any network fetch attempt dies instantly; a configure that gets
   past project setup with zero fetch lines is direct evidence of no egress:

   ```bat
   set HTTPS_PROXY=http://127.0.0.1:9
   set HTTP_PROXY=http://127.0.0.1:9
   set https_proxy=http://127.0.0.1:9
   set http_proxy=http://127.0.0.1:9
   cmake -S build\Windows -B %TEMP%\gqhsm-nofetch-proof -G "Visual Studio 17 2022" -A x64 ^
     -DCMAKE_BUILD_TYPE=Release ^
     -DZKLLVM_BUILD_DIR=%CD%\zkLLVM-unused -DTHIRDPARTY_DIR=%CD%\thirdparty
   ```

Save the full console output of steps 3-6 — it becomes the lane's build
evidence (`evidence/windows-build.log` in the phase evidence directory).

### Linux runbook (macOS-proven command set on 2026-11-24)

1. Install the toolchain — cmake, ninja, a C/C++ compiler, then the .NET
   SDK 9 user-space with dotnet-install.sh:

   ```bash
   sudo apt install -y cmake ninja-build build-essential
   curl -fL https://dot.net/v1/dotnet-install.sh -o dotnet-install.sh
   chmod +x dotnet-install.sh
   ./dotnet-install.sh --version 9.0.321
   export DOTNET_ROOT="$HOME/.dotnet"   # put this in your shell profile
   ```

   (`configure.sh` configures with `-G Ninja` and the template entry runs
   `project(... LANGUAGES C CXX)`, so a clean machine needs all of cmake,
   ninja-build, and build-essential before step 3.)

2. Clean recursive clone at the phase branch:

   ```bash
   git clone --recursive -b gsd/phase-2-tree-conversion https://github.com/klhurley/GQHSM.git
   cd GQHSM
   ```

3. Configure:

   ```bash
   scripts/configure.sh linux
   ```

4. Build. Expect the three dotnet invocations in order — `qf4Net.sln` first,
   then `H2D.sln`, then `H2D.Editor.sln`. The editor build restores its pinned
   NuGet packages from nuget.org on first run:

   ```bash
   cmake --build build/Linux/Release
   ```

5. Test. Expect seventeen ctest rows (`gqhsm_artifacts` + six corpus rows +
   `gqhsm_samplelighter` + nine `gqhsm_editor*` rows; the launch row may need
   `xvfb-run -a` on a headless box — see "Testing"):

   ```bash
   ctest --test-dir build/Linux/Release --output-on-failure --no-tests=error
   ```

6. No-fetch proof (dead proxy — the same four proxy variables, which any
   fetch attempt would have to traverse):

   ```bash
   HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 \
   https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 cmake \
     -S build/Linux -B /tmp/gqhsm-nofetch-proof -G Ninja \
     -DCMAKE_BUILD_TYPE=Release \
     -DZKLLVM_BUILD_DIR="$PWD/zkLLVM-unused" \
     -DTHIRDPARTY_DIR="$PWD/thirdparty"
   ```

Save the full console output of steps 3-6 — it becomes the lane's build
evidence (`evidence/linux-build.log` in the phase evidence directory).

## No downloads, ever

GQHSM needs none of the cmaketemplate's remote dependencies, and configure
fetches nothing — by construction, on every OS and ABI the committed stub
matrix covers: OSX and Windows (Release/Debug) and Linux x86_64 and aarch64
(Release/Debug). Three legs hold this up:

1. **Defined `ZKLLVM_BUILD_DIR`** — the configure scripts pass
   `-DZKLLVM_BUILD_DIR=<root>/zkLLVM-unused`; a defined value (populated or
   not) skips the template's configure-time zkLLVM curl fetch entirely.
2. **`THIRDPARTY_DIR` inside the workspace** — the scripts pass
   `-DTHIRDPARTY_DIR=<root>/thirdparty`, pinning the thirdparty root inside
   the checkout (the template's default walk-up would escape the workspace).
3. **Committed stub dirs** — empty `thirdparty/build/<Platform>/<Cfg>[/<abi>]`
   directories are committed to the repo (Linux carries both an `x86_64` and
   an `aarch64` variant per build type), satisfying the template's EXISTS
   probe so its thirdparty curl fetch never runs on any fresh clone.

A detect-only guard in `cmake/CommonBuildParameters.cmake` fails configure if
the first or third leg is missing (a hand-typed `cmake ..` that somehow got
past the fetch code), or if the probed stub dir is not the committed empty
stub (a lone `.gitkeep`) — the template's own fetch extracts into the
workspace `thirdparty/`, so a directory it created can never satisfy the
guard. Never configure without the scripts' `-D` flags.

The dotnet side is narrower than "zero packages everywhere", and the
difference is deliberate: `qf4Net.sln` and `H2D.sln` reference only BCL
assemblies, so their restore resolves zero packages and never contacts a feed
(`scripts/run-corpus.sh` re-proves this on demand with a dead proxy and a
fresh empty `NUGET_PACKAGES`). The editor solution (`H2D.Editor.sln`) is the
one sanctioned network step (D-09): its pinned nuget.org restore for Uno.Sdk
and SkiaSharp happens once per machine and every later build uses the local
cache. GeniusVentures/thirdparty/cmake downloads remain zero on every lane,
always.

The dead-proxy proof contract below holds for every lane in that matrix,
including Linux aarch64 hosts (Docker on Apple Silicon, Graviton): the
committed `aarch64` stubs satisfy the EXISTS probe exactly as `x86_64` does.

Proof command (any network fetch attempt dies instantly against the dead
proxy; a green configure is direct evidence of zero egress):

```bash
HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 cmake \
  -S build/OSX -B /tmp/gqhsm-nofetch-proof -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DZKLLVM_BUILD_DIR="$PWD/zkLLVM-unused" \
  -DTHIRDPARTY_DIR="$PWD/thirdparty"
```

## Where build outputs land

- CMake build trees live under `build/<Platform>/<Cfg>/` — inside the
  submodule's working tree but ignored by its own `.gitignore`.
- Product assemblies stay at their natural SDK-style project output paths
  (never redirected):
  - `qf4net/bin/<Cfg>/net9.0/qf4Net.dll`
  - `qf4net/SampleLighter/bin/<Cfg>/net9.0/SampleLighter.dll`
  - `qf4net/TestXMLLoader/bin/<Cfg>/net9.0/TestXMLLoader.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/MurphyPA.H2D.Interfaces/bin/<Cfg>/net9.0/MurphyPA.H2D.Interfaces.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/MurphyPA.H2D.Implementation/bin/<Cfg>/net9.0/MurphyPA.H2D.Implementation.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/MurphyPA.H2D.QF4NetExtensions/bin/<Cfg>/net9.0/MurphyPA.H2D.QF4NetExtensions.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/MurphyPA.H2D.GdiShim/bin/<Cfg>/net9.0/MurphyPA.H2D.GdiShim.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/editor/MurphyPA.H2D.SkiaAdapter/bin/<Cfg>/net9.0/MurphyPA.H2D.SkiaAdapter.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/editor/MurphyPA.H2D.Editor/bin/<Cfg>/net9.0/MurphyPA.H2D.Editor.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/editor/MurphyPA.H2D.Editor.Tests/bin/<Cfg>/net9.0/MurphyPA.H2D.Editor.Tests.dll`
  - `StateProto/MurphyPA/Modelling/H2D/src/editor/MurphyPA.H2D.Editor.Uno/bin/<Cfg>/net9.0-desktop/MurphyPA.H2D.Editor.Uno.dll`
