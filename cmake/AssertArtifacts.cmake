# ctest gate for BUILD-01/BUILD-04, run in script mode (cmake -P) via the
# gqhsm_artifacts test registered in cmake/CommonBuildParameters.cmake.
# Asserts every expected product assembly exists at its natural OutputPath and
# is NEWER than the configuring tree's CMake cache — the tracked pre-2010
# binaries preserved on disk can never fake a green build (CI-04 freshness
# seed). Any miss exits non-zero via FATAL_ERROR.
#
# Inputs (passed as -D on the command line):
#   WORKSPACE_ROOT    GQHSM repo root
#   CONFIG            build configuration being tested (Debug/Release)
#   CMAKE_CACHE_FILE  CMakeCache.txt of the configuring tree (freshness base)
#
# "MurphaPA.H2D.QF4NetExtensions.dll" is not a typo — the AssemblyName in
# MurphyPA.H2D.QF4NetExtensions.csproj really is misspelled; assert as-built.

if(NOT DEFINED WORKSPACE_ROOT OR NOT DEFINED CONFIG OR NOT DEFINED CMAKE_CACHE_FILE)
    message(FATAL_ERROR
        "AssertArtifacts.cmake requires -DWORKSPACE_ROOT=... -DCONFIG=... -DCMAKE_CACHE_FILE=... "
        "(set by the gqhsm_artifacts test registration)")
endif()

if(NOT EXISTS "${CMAKE_CACHE_FILE}")
    message(FATAL_ERROR "CMake cache not found: ${CMAKE_CACHE_FILE}")
endif()

# The 12 expected outputs (9 product assemblies + 3 .exe.config), at the
# csproj-declared OutputPaths: qf4net projects emit under their own bin/,
# the six H2D projects share StateProto/bin/.
set(GQHSM_EXPECTED_ARTIFACTS
    "qf4net/bin/${CONFIG}/qf4Net.dll"
    "qf4net/SampleLighter/bin/${CONFIG}/SampleLighter.exe"
    "qf4net/SampleLighter/bin/${CONFIG}/SampleLighter.exe.config"
    "qf4net/TestXMLLoader/bin/${CONFIG}/TestXMLLoader.exe"
    "qf4net/TestXMLLoader/bin/${CONFIG}/TestXMLLoader.exe.config"
    "StateProto/bin/${CONFIG}/StateProto.exe"
    "StateProto/bin/${CONFIG}/StateProto.exe.config"
    "StateProto/bin/${CONFIG}/MurphyPA.H2D.Interfaces.dll"
    "StateProto/bin/${CONFIG}/MurphyPA.H2D.Implementation.dll"
    "StateProto/bin/${CONFIG}/MurphyPA.H2D.StateInteraction.dll"
    "StateProto/bin/${CONFIG}/MurphyPA.H2D.TestApp.dll"
    "StateProto/bin/${CONFIG}/MurphaPA.H2D.QF4NetExtensions.dll"
)

file(TIMESTAMP "${CMAKE_CACHE_FILE}" GQHSM_CACHE_MTIME "%Y-%m-%dT%H:%M:%S" UTC)

foreach(_artifact IN LISTS GQHSM_EXPECTED_ARTIFACTS)
    set(_path "${WORKSPACE_ROOT}/${_artifact}")
    if(NOT EXISTS "${_path}")
        message(FATAL_ERROR
            "expected assembly missing: ${_path}\n"
            "BUILD-01 requires all product assemblies; run the build first: "
            "cmake --build <build-dir> (targets gqhsm_qf4net, gqhsm_h2d)")
    endif()
    file(TIMESTAMP "${_path}" _artifact_mtime "%Y-%m-%dT%H:%M:%S" UTC)
    if(_artifact_mtime STRLESS GQHSM_CACHE_MTIME)
        message(FATAL_ERROR
            "stale assembly: ${_path}\n"
            "mtime ${_artifact_mtime} is older than the CMake cache "
            "(${GQHSM_CACHE_MTIME}) — a pre-existing binary is standing in "
            "for a real build output. Rebuild and re-run ctest.")
    endif()
endforeach()

list(LENGTH GQHSM_EXPECTED_ARTIFACTS GQHSM_ARTIFACT_COUNT)
message(STATUS
    "gqhsm_artifacts: PASS — ${GQHSM_ARTIFACT_COUNT}/${GQHSM_ARTIFACT_COUNT} expected "
    "${CONFIG} assemblies present and newer than the CMake cache")
