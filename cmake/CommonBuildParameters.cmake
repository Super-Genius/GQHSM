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

include("${PROJECT_ROOT}/cmake/DotnetToolchain.cmake")   # D-03: dotnet discovery + per-OS install FATAL_ERRORs
include("${PROJECT_ROOT}/cmake/DotnetTargets.cmake")     # D-02/D-13: three ordered dotnet solution targets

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

# RUN-01 corpus/harness rows (dotnet wiring): ctest EXECUTES the built console
# drivers, so a stale binary cannot fake a green row — it would not print the
# markers. Six TestXMLLoader rows cover the tracked corpus (the five
# StateMachine-rooted documents print GQHSM-LOADED; LighterFrame is a container
# document whose driver-level shape guard prints GQHSM-CONTAINER), and one
# SampleLighter row runs the headless harness through all five phases (the
# final valve-released marker proves the whole sequence ran; flame ignition is
# deliberately NOT asserted — the timer-vs-poll observation is carried to
# Phase 3). Registered unconditionally for the same reason as gqhsm_artifacts
# above: these are build-output gates, not native tests, so BUILD_TESTING must
# not be able to strip them (the --no-tests=error protocol). DOTNET_ROOT is
# injected on every row — the user-space SDK is deliberately not assumed to be
# on PATH, mirroring the cmake discovery hints. The corpus rows run from the
# TestXMLLoader output directory and SampleLighter from its own (ClassHandler
# resolves XMLStateMachines relative to CWD). Every expansion is quoted so
# each stays one argument.
get_filename_component(GQHSM_DOTNET_DIR "${DOTNET_EXECUTABLE}" DIRECTORY)
set(GQHSM_TESTXMLLOADER_OUT "${PROJECT_ROOT}/qf4net/TestXMLLoader/bin/$<CONFIG>/net9.0")

add_test(NAME gqhsm_corpus_air
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/Air.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_air PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LOADED")

add_test(NAME gqhsm_corpus_flint
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/Flint.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_flint PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LOADED")

add_test(NAME gqhsm_corpus_fuelmixture
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/FuelMixture.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_fuelmixture PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LOADED")

add_test(NAME gqhsm_corpus_valve
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/Valve.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_valve PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LOADED")

add_test(NAME gqhsm_corpus_zombieai
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/ZombieAI.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_zombieai PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LOADED")

add_test(NAME gqhsm_corpus_lighterframe
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_TESTXMLLOADER_OUT}/TestXMLLoader.dll"
            "${PROJECT_ROOT}/qf4net/TestXMLLoader/LighterFrame.xml" "100"
    WORKING_DIRECTORY "${GQHSM_TESTXMLLOADER_OUT}")
set_tests_properties(gqhsm_corpus_lighterframe PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-CONTAINER")

add_test(NAME gqhsm_samplelighter
    COMMAND "${DOTNET_EXECUTABLE}"
            "${PROJECT_ROOT}/qf4net/SampleLighter/bin/$<CONFIG>/net9.0/SampleLighter.dll"
    WORKING_DIRECTORY "${PROJECT_ROOT}/qf4net/SampleLighter/bin/$<CONFIG>/net9.0")
set_tests_properties(gqhsm_samplelighter PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-LIGHTER phase=valve-released")

# Phase-3 editor rows (D-14/D-15a/D-16/D-17): the built console/editor drivers
# are EXECUTED, so a stale binary cannot fake a green row — it would not print
# the content-derived markers. The four load rows assert `file=<leaf>` and never
# `name=`: LighterFrame.sm1 ships an EMPTY StateMachine header Name, so its
# marker reads `GQHSM-DOC-OK file=LighterFrame name= glyphs=<n>`. The golden
# path is selected per OS and always editor-tree-anchored (ctest runs from the
# build tree, where a bare `goldens/...` relative path would not resolve); a
# missing golden FAILs loudly by design (BUILD.md: generate it first).
# Registered unconditionally for the same reason as the Phase-2 rows above:
# these are build-output gates, not native tests, so BUILD_TESTING must not be
# able to strip them (the --no-tests=error protocol). DOTNET_ROOT is injected
# on every row for the same reason as above.
set(GQHSM_EDITOR_OUT "${PROJECT_ROOT}/StateProto/MurphyPA/Modelling/H2D/src/editor")
set(GQHSM_EDITOR_TESTS_DLL "${GQHSM_EDITOR_OUT}/MurphyPA.H2D.Editor.Tests/bin/$<CONFIG>/net9.0/MurphyPA.H2D.Editor.Tests.dll")
set(GQHSM_EDITOR_APP_DLL "${GQHSM_EDITOR_OUT}/MurphyPA.H2D.Editor.Uno/bin/$<CONFIG>/net9.0-desktop/MurphyPA.H2D.Editor.Uno.dll")

if(APPLE)
    set(GQHSM_EDITOR_GOLDEN "${GQHSM_EDITOR_OUT}/goldens/editor-canvas-macos.png")
elseif(WIN32)
    set(GQHSM_EDITOR_GOLDEN "${GQHSM_EDITOR_OUT}/goldens/editor-canvas-windows.png")
else()
    set(GQHSM_EDITOR_GOLDEN "${GQHSM_EDITOR_OUT}/goldens/editor-canvas-linux.png")
endif()

add_test(NAME gqhsm_editor_load_air
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}"
            --load "${PROJECT_ROOT}/qf4net/SampleLighter/sm/Air.sm1")
set_tests_properties(gqhsm_editor_load_air PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-DOC-OK file=Air")

add_test(NAME gqhsm_editor_load_flint
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}"
            --load "${PROJECT_ROOT}/qf4net/SampleLighter/sm/Flint.sm1")
set_tests_properties(gqhsm_editor_load_flint PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-DOC-OK file=Flint")

add_test(NAME gqhsm_editor_load_fuelmixture
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}"
            --load "${PROJECT_ROOT}/qf4net/SampleLighter/sm/FuelMixture.sm1")
set_tests_properties(gqhsm_editor_load_fuelmixture PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-DOC-OK file=FuelMixture")

add_test(NAME gqhsm_editor_load_lighterframe
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}"
            --load "${PROJECT_ROOT}/qf4net/SampleLighter/sm/LighterFrame.sm1")
set_tests_properties(gqhsm_editor_load_lighterframe PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-DOC-OK file=LighterFrame")

add_test(NAME gqhsm_editor_loadall
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}"
            --load-all "${PROJECT_ROOT}/StateProto/MurphyPA/Modelling/H2D/doc/Hsm/Samples")
set_tests_properties(gqhsm_editor_loadall PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-DOC-ALL PASS count=8")

add_test(NAME gqhsm_editor_interactions
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}" --interactions)
set_tests_properties(gqhsm_editor_interactions PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-INTERACTIONS PASS")

add_test(NAME gqhsm_editor_seam
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_TESTS_DLL}" --seam)
set_tests_properties(gqhsm_editor_seam PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-SEAM-COVERAGE 14/14")

add_test(NAME gqhsm_editor_render
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_APP_DLL}"
            --render "${CMAKE_BINARY_DIR}/editor-canvas-actual.png"
            --compare "${GQHSM_EDITOR_GOLDEN}")
set_tests_properties(gqhsm_editor_render PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-RENDER-VERIFY PASS")

# The launch row starts the real native windowed host; on a display-less host
# that launch can hang. TIMEOUT 120 makes it a bounded FAIL — ctest kills it at
# two minutes instead of stalling the whole suite (gates, not promises).
add_test(NAME gqhsm_editor_launch
    COMMAND "${DOTNET_EXECUTABLE}" "${GQHSM_EDITOR_APP_DLL}" --launch-verify)
set_tests_properties(gqhsm_editor_launch PROPERTIES
    ENVIRONMENT "DOTNET_ROOT=${GQHSM_DOTNET_DIR}"
    PASS_REGULAR_EXPRESSION "GQHSM-EDITOR-LAUNCH PASS"
    TIMEOUT 120)
