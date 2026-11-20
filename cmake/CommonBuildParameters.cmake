# GQHSM build wiring — the single home of all GQHSM-specific configuration.
#
# Included via build/<Platform>/CMakeLists.txt -> build/CommonBuildParameters.cmake
# forwarder, i.e. AFTER build/CommonCompilerOptions.cmake has already run (see
# phase-1 research, Pattern 1). The no-fetch guarantee itself therefore CANNOT
# live here: it is encoded in the documented configure command
# (scripts/configure.sh | scripts/configure.cmd, which pass -DZKLLVM_BUILD_DIR
# and -DTHIRDPARTY_DIR) plus the committed thirdparty/build stub dirs. The
# guard below only DETECTS a configure that bypassed that contract.

# Submodules are REQUIRED, not optional: a tree missing them is a non-recursive
# clone or a broken init. Fail now with the fix command — before anything else
# this file does — so the actionable message is the one a broken clone sees
# first. PROJECT_ROOT is set by the platform entry point's get_default_root().
if(NOT EXISTS "${PROJECT_ROOT}/qf4net/qf4Net.sln")
    message(FATAL_ERROR "qf4net submodule not initialized — run: git submodule update --init --recursive")
endif()
if(NOT EXISTS "${PROJECT_ROOT}/StateProto/MurphyPA/Modelling/H2D/src/H2D.sln")
    message(FATAL_ERROR "StateProto submodule not initialized — run: git submodule update --init --recursive")
endif()

# No-fetch guard (detect-only belt; see header). Both levers of
# CommonCompilerOptions.cmake's suppression must be in effect: a defined
# ZKLLVM_BUILD_DIR (skips the zkLLVM curl) and an existing committed stub dir
# (skips the thirdparty curl). ABI_SUBFOLDER_NAME is empty on OSX/Windows and
# /x86_64 or /aarch64 on Linux — identical to how the template itself
# evaluates the probe. The stub dir must additionally BE the committed empty
# stub (a lone .gitkeep, no other entries): the template's thirdparty curl
# extracts into this same thirdparty/ tree, so a directory it created holds
# release payloads and must fail the guard loudly, not satisfy it.
set(GQHSM_STUB_DIR "${THIRDPARTY_DIR}/build/${BUILD_PLATFORM_NAME}/${CMAKE_BUILD_TYPE}${ABI_SUBFOLDER_NAME}")
file(GLOB GQHSM_STUB_ENTRIES "${GQHSM_STUB_DIR}/*")
list(FILTER GQHSM_STUB_ENTRIES EXCLUDE REGEX "\\.gitkeep$")
if(NOT DEFINED ZKLLVM_BUILD_DIR
   OR NOT EXISTS "${GQHSM_STUB_DIR}/.gitkeep"
   OR NOT GQHSM_STUB_ENTRIES STREQUAL "")
    message(FATAL_ERROR
        "GQHSM configures with NO GeniusVentures downloads, but the no-fetch "
        "cache is not in effect (ZKLLVM_BUILD_DIR undefined, or the thirdparty "
        "stub dir ${GQHSM_STUB_DIR} is missing or is not the committed empty "
        "stub). Use the documented configure command instead of a hand-typed "
        "cmake invocation:\n"
        "  macOS/Linux: scripts/configure.sh {osx|linux} [Release|Debug]\n"
        "  Windows:     scripts\\configure.cmd\n"
        "(they pass -DZKLLVM_BUILD_DIR and -DTHIRDPARTY_DIR; the committed "
        "thirdparty/build stub dirs — a lone .gitkeep each — supply the "
        "EXISTS probe; see docs/BUILD.md)")
endif()

include("${PROJECT_ROOT}/cmake/DotnetToolchain.cmake")   # D-03: msbuild discovery + per-OS install FATAL_ERRORs
include("${PROJECT_ROOT}/cmake/DotnetTargets.cmake")     # D-02: two ordered msbuild solution targets

# ctest must exist even though GQHSM has no native test framework in Phase 1:
# Phase-4 CI runs `ctest --no-tests=error`, and the gqhsm_artifacts row below
# (BUILD-01's existence + freshness gate) is its first entry. Unconditional by
# design — a configure without ctest would silently break that protocol.
enable_testing()

# BUILD-01/BUILD-04 gate: after a build, every expected assembly must
# exist at its natural OutputPath AND be newer than the CMake cache —
# stale pre-2010 binaries can never fake a green build (CI-04 seed).
# Runs in script mode; see cmake/AssertArtifacts.cmake for the list.
# Registered unconditionally: this row is a build-output gate, not a native
# test, so BUILD_TESTING (a published cache knob for native C++ tests, of
# which GQHSM has none) must not be able to remove it — with the gate, a
# -DBUILD_TESTING=OFF configure would yield zero tests and fail Phase-4's
# `ctest --no-tests=error` with "no tests were found".
# Every expansion below is quoted (as "-DCONFIG=..." already is) so each
# flag stays one argument even if the path ever contains a semicolon.
add_test(NAME gqhsm_artifacts
    COMMAND ${CMAKE_COMMAND}
        "-DWORKSPACE_ROOT=${PROJECT_ROOT}"
        "-DCONFIG=$<CONFIG>"
        "-DCMAKE_CACHE_FILE=${CMAKE_BINARY_DIR}/CMakeCache.txt"
        -P "${PROJECT_ROOT}/cmake/AssertArtifacts.cmake")
