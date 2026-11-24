# D-02/D-13 — the two ordered dotnet solution targets. Exactly two targets,
# one per solution: dotnet build is already incremental, so these are
# always-run add_custom_targets with no stamp files. The order is
# defense-in-depth, not load-bearing: MurphyPA.H2D.QF4NetExtensions carries a
# cross-repo ProjectReference to qf4net/qf4Net.csproj, which can order the
# engine build inside the H2D.sln build by itself — gqhsm_h2d still DEPENDS on
# gqhsm_qf4net so the two solutions can never interleave.
#
# Deterministic=false lives in the csprojs that keep their AssemblyInfo.cs
# wildcard versions — no property flags on the command line. The repo-root
# global.json pin applies to both invocations via the SDK's upward walk from
# each WORKING_DIRECTORY. COMMAND is the direct executable argv on every
# platform, never a shell wrapper — native Windows runs build commands via
# CreateProcess, where a POSIX shell invocation cannot work. $<CONFIG>
# resolves per-generator: Ninja maps CMAKE_BUILD_TYPE, the VS generator maps
# --config at build time.

add_custom_target(gqhsm_qf4net ALL
    COMMAND "${DOTNET_EXECUTABLE}" build qf4Net.sln --nologo -v:m -c "$<CONFIG>"
    WORKING_DIRECTORY "${PROJECT_ROOT}/qf4net"
    COMMENT "Building qf4Net.sln (qf4Net, TestXMLLoader, SampleLighter)"
    USES_TERMINAL VERBATIM
)

add_custom_target(gqhsm_h2d ALL
    COMMAND "${DOTNET_EXECUTABLE}" build H2D.sln --nologo -v:m -c "$<CONFIG>"
    WORKING_DIRECTORY "${PROJECT_ROOT}/StateProto/MurphyPA/Modelling/H2D/src"
    DEPENDS gqhsm_qf4net
    COMMENT "Building H2D.sln (Interfaces, Implementation, QF4NetExtensions, GdiShim)"
    USES_TERMINAL VERBATIM
)
