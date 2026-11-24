# D-03 — dotnet discovery. GQHSM's only build tool is the dotnet CLI from the
# .NET SDK 9, pinned to 9.0.321 by the repo-root global.json (found by the
# SDK's upward directory walk from any working directory inside the repo).
# Discovery NEVER downloads anything: when the tool is missing, configure
# fails with the exact per-OS install command instead.

# Single home for the per-OS remediation text (mirrored word-for-word in
# docs/BUILD.md — keep the two in sync when editing).
if(WIN32)
    set(GQHSM_DOTNET_INSTALL_HINT
        "winget install Microsoft.DotNet.SDK.9 (or the Visual Studio installer's .NET SDK 9 component) — see docs/BUILD.md")
else()
    set(GQHSM_DOTNET_INSTALL_HINT
        "install the .NET SDK 9 user-space with dotnet-install.sh and export DOTNET_ROOT=<install-dir> (default ~/.dotnet) — see docs/BUILD.md")
endif()

# dotnet is user-space and NOT on this machine's default PATH: probe the
# DOTNET_ROOT convention first, then the user-space default (~/.dotnet), then
# the system install prefixes. Windows installs put dotnet.exe on the system
# PATH (Program Files\dotnet), which find_program's default search resolves.
find_program(DOTNET_EXECUTABLE
    NAMES dotnet
    HINTS "$ENV{DOTNET_ROOT}" "$ENV{HOME}/.dotnet"
          /usr/local/share/dotnet /usr/share/dotnet /usr/lib/dotnet)

set(DOTNET_EXECUTABLE "${DOTNET_EXECUTABLE}" CACHE FILEPATH
    "dotnet executable (SDK 9, pinned 9.0.321 by the root global.json) that builds qf4Net.sln and H2D.sln")

if(NOT DOTNET_EXECUTABLE)
    message(FATAL_ERROR "dotnet not found — ${GQHSM_DOTNET_INSTALL_HINT}")
endif()

# Probe by execution, from the build tree so the SDK's upward walk applies the
# repo-root global.json pin: discovery alone trusts a launcher that may be
# broken (partial installs, wrong architecture). The pin itself (9.0.321 +
# rollForward latestPatch) is enforced by the SDK muxer at EVERY invocation
# from anywhere in the repo; this probe guards major/minor drift and broken
# installs without rejecting a legitimately patch-rolled machine — an equality
# check here would wrongly reject 9.0.322-onward patch installs (RUN-02).
execute_process(
    COMMAND "${DOTNET_EXECUTABLE}" --version
    WORKING_DIRECTORY "${CMAKE_BINARY_DIR}"
    RESULT_VARIABLE _dotnet_probe_result
    OUTPUT_VARIABLE _dotnet_probe_output
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET)
if(NOT _dotnet_probe_result EQUAL 0)
    message(FATAL_ERROR
        "dotnet at '${DOTNET_EXECUTABLE}' failed the --version probe (root global.json pins SDK 9.0.321, rollForward latestPatch) — ${GQHSM_DOTNET_INSTALL_HINT}")
endif()
# Unlike the old multi-line version banner, dotnet --version prints exactly
# one line to stdout; a launcher that still leaves the output empty is a
# broken install — fail with the hint instead of a raw CMake stack trace
# (WR-02 guard).
if(_dotnet_probe_output STREQUAL "")
    message(FATAL_ERROR
        "dotnet at '${DOTNET_EXECUTABLE}' printed no version — ${GQHSM_DOTNET_INSTALL_HINT}")
elseif(NOT _dotnet_probe_output MATCHES "^9\\.0\\.")
    message(FATAL_ERROR
        "dotnet at '${DOTNET_EXECUTABLE}' reports SDK ${_dotnet_probe_output}, but GQHSM builds on the 9.0 feature band (root global.json pins 9.0.321, rollForward latestPatch) — ${GQHSM_DOTNET_INSTALL_HINT}")
else()
    message(STATUS "dotnet: ${DOTNET_EXECUTABLE} (SDK ${_dotnet_probe_output})")
endif()
