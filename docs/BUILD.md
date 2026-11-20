# Building GQHSM

GQHSM builds through CMake using the cmaketemplate `build/` submodule
(initialize it with `git submodule update --init --recursive`) as the
per-platform configure entry point. The root `cmake/` wiring then drives
msbuild over the two solutions, in order:

1. `qf4net/qf4Net.sln` — qf4Net, TestXMLLoader, SampleLighter (target `gqhsm_qf4net`)
2. `StateProto/MurphyPA/Modelling/H2D/src/H2D.sln` — 6 projects (target `gqhsm_h2d`)

The order is mandatory: the H2D projects reference `qf4net/bin/<Cfg>/qf4Net.dll`
via HintPath, a file edge MSBuild cannot see across solutions — `gqhsm_h2d`
depends on `gqhsm_qf4net`.

**Never run cmake from the repo root** — it is not a build entry (the root
CMakeLists.txt fails loudly). Always configure through the scripts below.

## Toolchain prerequisites

CMake ≥ 3.22 and git are required everywhere. The macOS/Linux configure
scripts drive the Ninja generator, so Ninja must be installed there too
(`ninja-build` on Linux; `brew install ninja` or CMake's bundled copy on
macOS). The `project(... LANGUAGES C CXX)` in the template entry points also
needs a working native C/C++ toolchain (Apple clang via full Xcode on macOS,
gcc/clang on Linux, MSVC via the VS generator on Windows).

### macOS (build toolchain)

Mono 6.12 MDK (msbuild 16.10.1) is the build engine. On Apple Silicon it is an
x86_64 package — Rosetta 2 is required before install:

```bash
softwareupdate --install-rosetta --agree-to-license
curl -fL -o MonoFramework-MDK-6.12.0.206.macos10.xamarin.universal.pkg \
  https://download.mono-project.com/archive/6.12.0/macos-10-universal/MonoFramework-MDK-6.12.0.206.macos10.xamarin.universal.pkg
sudo installer -pkg MonoFramework-MDK-6.12.0.206.macos10.xamarin.universal.pkg -target /
# verify:
/Library/Frameworks/Mono.framework/Versions/Current/bin/msbuild -version
```

### macOS (runtime — for launching the built editor)

The 6.12 MDK is x86_64-only. For day-to-day running use the arm64 Homebrew
Mono plus its GUI stack (WinForms needs libgdiplus and an X server):

```bash
brew install mono mono-libgdiplus
brew install --cask xquartz
```

Windows and Linux toolchain installs are step 1 of their clean-build
runbooks below. Configure fails loudly (naming the per-OS install command)
if msbuild is missing — configure never downloads a toolchain.

## Configure and build

macOS (the proven lane; Windows and Linux live in their runbooks below):

```bash
scripts/configure.sh osx            # optional 2nd arg Release|Debug (default Release)
cmake --build build/OSX/Release     # runs gqhsm_qf4net, then gqhsm_h2d
ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

The `gqhsm_artifacts` ctest row asserts all 12 expected outputs exist at their
natural OutputPaths and are newer than the CMake cache — stale pre-existing
binaries can never fake a green build.

## Windows and Linux clean-build runbooks

Each runbook below is a complete clean-machine sequence for its lane. The
command shapes are macOS-proven (2026-11-20): the configure contract, build,
and ctest forms are exactly what the macOS lane proved under a dead proxy
during Phase 1; nothing in the later macOS plans changed a command. The
Windows and Linux executions themselves are PENDING-OWNER — no such machine
was reachable overnight — and a lane counts as done ONLY when its full
console log exists as evidence, never by inference.

Precondition for both lanes: the root branch `gsd/phase-1-build-enablement`
must be pushed and must carry the submodule gitlink bumps (the plan 01-06
integration commit). Until that commit lands, a recursive clone checks out
the pre-fix qf4net/StateProto commits and the build fails on the old
project defects.

### Windows runbook (macOS-proven command set on 2026-11-20)

1. Install the toolchain — Visual Studio 2022 (or the Build Tools sku) with
   MSBuild and the .NET Framework 4.8 targeting pack, from the official
   Microsoft installer. Configure discovers MSBuild via vswhere:

   ```bat
   vs_buildtools.exe --quiet --wait --norestart ^
     --add Microsoft.VisualStudio.Workload.ManagedDesktopBuildTools ^
     --add Microsoft.Component.MSBuild ^
     --add Microsoft.Net.Component.4.8.TargetingPack
   ```

2. Clean recursive clone at the phase branch (CMake >= 3.22 and git
   required):

   ```bat
   git clone --recursive -b gsd/phase-1-build-enablement https://github.com/klhurley/GQHSM.git
   cd GQHSM
   ```

3. Configure (from the repo root):

   ```bat
   scripts\configure.cmd
   ```

4. Build. Expect the two msbuild invocations in order — `qf4Net.sln` first,
   then `H2D.sln` (target `gqhsm_qf4net`, then `gqhsm_h2d`):

   ```bat
   cmake --build build\Windows\Release --config Release
   ```

5. Test. Expect exactly one ctest row, `gqhsm_artifacts` (12 artifacts
   present and newer than the CMake cache):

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

### Linux runbook (macOS-proven command set on 2026-11-20)

1. Install the toolchain — cmake, ninja, a C/C++ compiler, then Mono from the
   official Mono apt repo (`stable-focal`; Ubuntu's distro Mono ships no
   usable msbuild for this tree):

   ```bash
   sudo apt install -y cmake ninja-build build-essential
   sudo apt install -y gnupg ca-certificates curl
   curl -fsSL https://download.mono-project.com/repo/xamarin.gpg | sudo gpg --dearmor -o /usr/share/keyrings/mono.gpg
   echo "deb [signed-by=/usr/share/keyrings/mono.gpg] https://download.mono-project.com/repo/ubuntu stable-focal main" \
     | sudo tee /etc/apt/sources.list.d/mono-official-stable.list
   sudo apt update
   sudo apt install -y mono-complete msbuild libgdiplus \
     libx11-6 libxext6 libxrender1 libfontconfig1
   ```

   (`configure.sh` configures with `-G Ninja` and the template entry runs
   `project(... LANGUAGES C CXX)`, so a clean machine needs all of cmake,
   ninja-build, and build-essential before step 3.)

2. Clean recursive clone at the phase branch:

   ```bash
   git clone --recursive -b gsd/phase-1-build-enablement https://github.com/klhurley/GQHSM.git
   cd GQHSM
   ```

3. Configure:

   ```bash
   scripts/configure.sh linux
   ```

4. Build. Expect the two msbuild invocations in order — `qf4Net.sln` first,
   then `H2D.sln`:

   ```bash
   cmake --build build/Linux/Release
   ```

5. Test. Expect exactly one ctest row, `gqhsm_artifacts`:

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
- Product assemblies stay at their natural csproj OutputPaths (never
  redirected):
  - `qf4net/bin/<Cfg>/qf4Net.dll`
  - `qf4net/SampleLighter/bin/<Cfg>/SampleLighter.exe(+.exe.config)`
  - `qf4net/TestXMLLoader/bin/<Cfg>/TestXMLLoader.exe(+.exe.config)`
  - `StateProto/bin/<Cfg>/StateProto.exe(+.exe.config)` and the five H2D DLLs
    (`MurphyPA.H2D.{Interfaces,Implementation,StateInteraction,TestApp}.dll`,
    `MurphaPA.H2D.QF4NetExtensions.dll` — the `MurphaPA` spelling is the real
    AssemblyName, not a typo)
