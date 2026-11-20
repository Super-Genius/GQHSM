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
# /x86_64 on Linux — identical to how the template itself evaluates the probe.
if(NOT DEFINED ZKLLVM_BUILD_DIR OR NOT EXISTS "${THIRDPARTY_DIR}/build/${BUILD_PLATFORM_NAME}/${CMAKE_BUILD_TYPE}${ABI_SUBFOLDER_NAME}")
    message(FATAL_ERROR
        "GQHSM configures with NO GeniusVentures downloads, but the no-fetch "
        "cache is not in effect. Use the documented configure command instead "
        "of a hand-typed cmake invocation:\n"
        "  macOS/Linux: scripts/configure.sh {osx|linux} [Release|Debug]\n"
        "  Windows:     scripts\\configure.cmd\n"
        "(they pass -DZKLLVM_BUILD_DIR and -DTHIRDPARTY_DIR; the committed "
        "thirdparty/build stub dirs supply the EXISTS probe — see docs/BUILD.md)")
endif()

include(${PROJECT_ROOT}/cmake/DotnetToolchain.cmake)   # D-03: msbuild discovery + per-OS install FATAL_ERRORs
include(${PROJECT_ROOT}/cmake/DotnetTargets.cmake)     # D-02: two ordered msbuild solution targets

# ctest must exist even though GQHSM has no native test framework in Phase 1:
# Phase-4 CI runs `ctest --no-tests=error`, and the gqhsm_artifacts row below
# (BUILD-01's existence + freshness gate) is its first entry. Unconditional by
# design — a configure without ctest would silently break that protocol.
enable_testing()

if(NOT DEFINED BUILD_TESTING OR BUILD_TESTING)
    # BUILD-01/BUILD-04 gate: after a build, every expected assembly must
    # exist at its natural OutputPath AND be newer than the CMake cache —
    # stale pre-2010 binaries can never fake a green build (CI-04 seed).
    # Runs in script mode; see cmake/AssertArtifacts.cmake for the list.
    add_test(NAME gqhsm_artifacts
        COMMAND ${CMAKE_COMMAND}
            -DWORKSPACE_ROOT=${PROJECT_ROOT}
            "-DCONFIG=$<CONFIG>"
            -DCMAKE_CACHE_FILE=${CMAKE_BINARY_DIR}/CMakeCache.txt
            -P ${PROJECT_ROOT}/cmake/AssertArtifacts.cmake)
endif()
