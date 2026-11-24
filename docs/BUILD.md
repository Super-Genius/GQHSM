# Building GQHSM

GQHSM builds through CMake using the cmaketemplate `build/` submodule
(initialize it with `git submodule update --init --recursive`) as the
per-platform configure entry point. The root `cmake/` wiring then drives
dotnet over the two solutions, in order:

1. `qf4net/qf4Net.sln` — qf4Net, TestXMLLoader, SampleLighter (target `gqhsm_qf4net`)
2. `StateProto/MurphyPA/Modelling/H2D/src/H2D.sln` — Interfaces, Implementation, QF4NetExtensions, GdiShim (target `gqhsm_h2d`)

The order is defense-in-depth, not load-bearing: the H2D solution's
`MurphyPA.H2D.QF4NetExtensions` project carries a cross-repo
`ProjectReference` to `qf4net/qf4Net.csproj`, which can order the engine
build inside the H2D build by itself — `gqhsm_h2d` still depends on
`gqhsm_qf4net` so the two solutions can never interleave (D-13).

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

## Configure and build

macOS (the proven lane; Windows and Linux live in their runbooks below):

```bash
scripts/configure.sh osx            # optional 2nd arg Release|Debug (default Release)
cmake --build build/OSX/Release     # runs gqhsm_qf4net, then gqhsm_h2d
ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

Product assemblies land at each project's SDK-style `bin/<Config>/net9.0/`
output path (see "Where build outputs land" below). The two `dotnet build`
invocations are incremental: after a reconfigure, make sure the build
actually produces outputs newer than the CMake cache — the `gqhsm_artifacts`
row below checks exactly that, so a no-op rebuild over pre-configure binaries
fails the freshness gate by design.

## Testing

`ctest` with `--no-tests=error` runs eight rows in every configured tree:

- `gqhsm_artifacts` — asserts all 7 product assemblies exist at their
  `bin/<Config>/net9.0/` paths AND are newer than the tree's CMake cache:
  stale pre-existing binaries can never fake a green build (the tracked
  pre-2010 binaries on disk are exactly the spoof this gate rejects).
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

Both configurations are expected green — run the full sequence per config:

```bash
scripts/configure.sh osx Debug   && cmake --build build/OSX/Debug   && ctest --test-dir build/OSX/Debug   --output-on-failure --no-tests=error
scripts/configure.sh osx Release && cmake --build build/OSX/Release && ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

### Offline proof

`scripts/run-corpus.sh [build-tree]` (default `build/OSX/Debug`) is the
repeatable offline proof: it rebuilds the tree and runs the corpus/harness
rows under a dead proxy (every proxy variable points at 127.0.0.1:9) with a
fresh `NUGET_PACKAGES` scratch under `build/`, then asserts the scratch
stayed empty (zero package files) and that no egress host patterns appear in
the logs. The net9 tree references only BCL assemblies — zero packages are
restored, ever, so the offline property holds by construction and this
script re-proves it on demand.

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

4. Build. Expect the two dotnet invocations in order — `qf4Net.sln` first,
   then `H2D.sln` (target `gqhsm_qf4net`, then `gqhsm_h2d`):

   ```bat
   cmake --build build\Windows\Release --config Release
   ```

5. Test. Expect eight ctest rows — `gqhsm_artifacts` (7 assemblies present
   and newer than the CMake cache), the six `gqhsm_corpus_*` rows, and
   `gqhsm_samplelighter`:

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

4. Build. Expect the two dotnet invocations in order — `qf4Net.sln` first,
   then `H2D.sln`:

   ```bash
   cmake --build build/Linux/Release
   ```

5. Test. Expect eight ctest rows (`gqhsm_artifacts` + six corpus rows +
   `gqhsm_samplelighter`):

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

The dotnet side is offline by the same construction: the converted projects
reference only BCL assemblies, so restore resolves zero packages and never
contacts a feed. `scripts/run-corpus.sh` re-proves this on demand (dead
proxy + fresh empty `NUGET_PACKAGES`).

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
