# D-03 — MSBuild discovery. GQHSM's only build tool is msbuild: VS2022's
# MSBuild.exe on Windows (found via vswhere — it is never on PATH), Mono's
# msbuild on macOS/Linux. Discovery NEVER downloads anything: when the tool is
# missing, configure fails with the exact per-OS install command instead.

# Single home for the per-OS remediation text (mirrored word-for-word in
# docs/BUILD.md — keep the two in sync when editing).
if(WIN32)
    set(GQHSM_MSBUILD_INSTALL_HINT
        "install Visual Studio 2022 with the .NET 4.8 targeting pack — see docs/BUILD.md")
elseif(APPLE)
    set(GQHSM_MSBUILD_INSTALL_HINT
        "install the Mono 6.12 MDK .pkg from https://download.mono-project.com (Rosetta 2 required on Apple Silicon) — see docs/BUILD.md")
else()
    set(GQHSM_MSBUILD_INSTALL_HINT
        "sudo apt install mono-complete msbuild from the official Mono apt repo (stable-focal) — see docs/BUILD.md")
endif()

if(WIN32)
    # vswhere ships with every VS2017+ install; it is the only reliable way to
    # locate MSBuild.exe without a VS Developer prompt.
    find_program(VSWHERE_EXECUTABLE
        NAMES vswhere.exe
        HINTS "$ENV{ProgramFiles(x86)}/Microsoft Visual Studio/Installer")
    if(VSWHERE_EXECUTABLE)
        execute_process(
            COMMAND "${VSWHERE_EXECUTABLE}" -latest -products * -requires Microsoft.Component.MSBuild -find "MSBuild\\**\\Bin\\MSBuild.exe"
            RESULT_VARIABLE _vswhere_result
            OUTPUT_VARIABLE _vswhere_output
            OUTPUT_STRIP_TRAILING_WHITESPACE)
        if(_vswhere_result EQUAL 0 AND NOT _vswhere_output STREQUAL "")
            # -find can list one path per line; the -latest query's first hit
            # is the instance we want. Strip CR first: vswhere emits CRLF, and
            # OUTPUT_STRIP_TRAILING_WHITESPACE only trims the final line
            # ending, leaving \r glued to every non-final path.
            string(REPLACE "\r" "" _vswhere_output "${_vswhere_output}")
            string(REPLACE "\n" ";" _msbuild_candidates "${_vswhere_output}")
            list(GET _msbuild_candidates 0 MSBUILD_EXECUTABLE)
        endif()
    endif()
else()
    # Mono framework installs put msbuild next to mono, usually not on PATH;
    # /usr/bin covers the Linux apt layout. Homebrew/distro Mono ship NO
    # msbuild — the execution probe below rejects those loudly.
    find_program(MSBUILD_EXECUTABLE
        NAMES msbuild
        HINTS /Library/Frameworks/Mono.framework/Versions/Current/bin /usr/bin)
endif()

set(MSBUILD_EXECUTABLE "${MSBUILD_EXECUTABLE}" CACHE FILEPATH
    "MSBuild executable that builds qf4Net.sln and H2D.sln")

if(NOT MSBUILD_EXECUTABLE)
    message(FATAL_ERROR "MSBuild not found — ${GQHSM_MSBUILD_INSTALL_HINT}")
endif()

# Probe by execution: discovery alone trusts a launcher that may be broken
# (arm64/x86_64 mismatch without Rosetta, partial Mono installs).
execute_process(
    COMMAND "${MSBUILD_EXECUTABLE}" -version
    RESULT_VARIABLE _msbuild_probe_result
    OUTPUT_VARIABLE _msbuild_probe_output
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET)
if(NOT _msbuild_probe_result EQUAL 0)
    message(FATAL_ERROR
        "MSBuild at '${MSBUILD_EXECUTABLE}' failed the -version probe — ${GQHSM_MSBUILD_INSTALL_HINT}")
endif()
# The banner is multi-line; surface just the version line. A launcher that
# prints its banner to stderr only (stderr is discarded above) leaves the
# output empty — an unguarded list(GET ... 0) would then abort with a raw
# CMake stack trace instead of the STATUS line.
if(_msbuild_probe_output STREQUAL "")
    message(STATUS "MSBuild: ${MSBUILD_EXECUTABLE} (version banner on stderr)")
else()
    string(REPLACE "\n" ";" _probe_lines "${_msbuild_probe_output}")
    list(GET _probe_lines 0 _msbuild_version_line)
    message(STATUS "MSBuild: ${MSBUILD_EXECUTABLE} (${_msbuild_version_line})")
endif()
