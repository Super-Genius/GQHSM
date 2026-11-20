# D-02 — the two ordered msbuild solution targets. Exactly two targets, one
# per solution: msbuild is already incremental, so these are always-run
# add_custom_targets with no stamp files. The order is MANDATORY — the H2D
# projects reference qf4net/bin/<cfg>/qf4Net.dll via HintPath (a file edge
# MSBuild cannot see across solutions), so gqhsm_h2d depends on gqhsm_qf4net.
#
# /p:Deterministic=false (D-05): the tree's AssemblyInfo.cs files declare
# wildcard versions ("1.0.*"), which deterministic builds reject. COMMAND is
# the direct executable argv on every platform, never a shell wrapper —
# native Windows runs build commands via CreateProcess, where a POSIX shell
# invocation cannot work. $<CONFIG> resolves per-generator: Ninja maps
# CMAKE_BUILD_TYPE, the VS generator maps --config at build time.

add_custom_target(gqhsm_qf4net ALL
    COMMAND "${MSBUILD_EXECUTABLE}" qf4Net.sln /nologo /verbosity:minimal
            "/p:Configuration=$<CONFIG>" "/p:Platform=Any CPU" "/p:Deterministic=false"
    WORKING_DIRECTORY "${PROJECT_ROOT}/qf4net"
    COMMENT "Building qf4Net.sln (qf4Net, TestXMLLoader, SampleLighter)"
    USES_TERMINAL VERBATIM
)

add_custom_target(gqhsm_h2d ALL
    COMMAND "${MSBUILD_EXECUTABLE}" H2D.sln /nologo /verbosity:minimal
            "/p:Configuration=$<CONFIG>" "/p:Platform=Any CPU" "/p:Deterministic=false"
    WORKING_DIRECTORY "${PROJECT_ROOT}/StateProto/MurphyPA/Modelling/H2D/src"
    DEPENDS gqhsm_qf4net
    COMMENT "Building H2D.sln (6 projects)"
    USES_TERMINAL VERBATIM
)
