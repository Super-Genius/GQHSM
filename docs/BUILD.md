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

CMake ≥ 3.22 and git are required everywhere. The `project(... LANGUAGES C CXX)`
in the template entry points also needs a working native C/C++ toolchain
(Apple clang via full Xcode on macOS, gcc/clang on Linux, MSVC via the VS
generator on Windows).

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

### Linux (build + runtime)

Official Mono apt repo (`stable-focal`) — Ubuntu's distro Mono has no usable
msbuild for this tree:

```bash
sudo apt install -y gnupg ca-certificates curl
curl -fsSL https://download.mono-project.com/repo/xamarin.gpg | sudo gpg --dearmor -o /usr/share/keyrings/mono.gpg
echo "deb [signed-by=/usr/share/keyrings/mono.gpg] https://download.mono-project.com/repo/ubuntu stable-focal main" \
  | sudo tee /etc/apt/sources.list.d/mono-official-stable.list
sudo apt update
sudo apt install -y mono-complete msbuild libgdiplus \
  libx11-6 libxext6 libxrender1 libfontconfig1
```

### Windows

Visual Studio 2022 with the .NET 4.8 targeting pack (MSBuild is discovered
via vswhere at configure time):

```bat
vs_buildtools.exe --quiet --wait --norestart ^
  --add Microsoft.VisualStudio.Workload.ManagedDesktopBuildTools ^
  --add Microsoft.Component.MSBuild ^
  --add Microsoft.Net.Component.4.8.TargetingPack
```

Configure fails with the per-OS install command above if msbuild is missing —
configure never downloads a toolchain.

## Configure and build

macOS/Linux:

```bash
scripts/configure.sh osx            # or: linux; optional 2nd arg Release|Debug (default Release)
cmake --build build/OSX/Release     # runs gqhsm_qf4net, then gqhsm_h2d
ctest --test-dir build/OSX/Release --output-on-failure --no-tests=error
```

Windows (from the repo root):

```bat
scripts\configure.cmd
cmake --build build\Windows\Release --config Release
ctest --test-dir build\Windows\Release -C Release --output-on-failure --no-tests=error
```

The `gqhsm_artifacts` ctest row asserts all 12 expected outputs exist at their
natural OutputPaths and are newer than the CMake cache — stale pre-existing
binaries can never fake a green build.

## No downloads, ever

GQHSM needs none of the cmaketemplate's remote dependencies, and configure
fetches nothing — by construction, on every OS. Three legs hold this up:

1. **Defined `ZKLLVM_BUILD_DIR`** — the configure scripts pass
   `-DZKLLVM_BUILD_DIR=<root>/zkLLVM-unused`; a defined value (populated or
   not) skips the template's configure-time zkLLVM curl fetch entirely.
2. **`THIRDPARTY_DIR` inside the workspace** — the scripts pass
   `-DTHIRDPARTY_DIR=<root>/thirdparty`, pinning the thirdparty root inside
   the checkout (the template's default walk-up would escape the workspace).
3. **Committed stub dirs** — empty `thirdparty/build/<Platform>/<Cfg>[/<abi>]`
   directories are committed to the repo, satisfying the template's EXISTS
   probe so its thirdparty curl fetch never runs on any fresh clone.

A detect-only guard in `cmake/CommonBuildParameters.cmake` fails configure if
the first or third leg is missing (a hand-typed `cmake ..` that somehow got
past the fetch code). Never configure without the scripts' `-D` flags.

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
