# thirdparty/build stubs — do not delete

GQHSM downloads nothing from GeniusVentures at configure time. The empty
`.gitkeep` directories under `build/<Platform>/<Release|Debug>[/<abi>]` exist
only to satisfy the cmaketemplate `CommonCompilerOptions.cmake` EXISTS probe
(`${PROJECT_SUPER_ROOT}/thirdparty/build/${BUILD_PLATFORM_NAME}/${CMAKE_BUILD_TYPE}${ABI_SUBFOLDER_NAME}`),
which skips its configure-time curl fetch of GeniusVentures/thirdparty release
archives when that path exists. The committed stub matrix covers every
supported lane: OSX and Windows (Debug/Release) and Linux x86_64 and aarch64
(Debug/Release) — the stubs are committed so a fresh clone is no-fetch by
construction on exactly that matrix. The no-fetch guard in
cmake/CommonBuildParameters.cmake additionally requires each probed stub dir
to be this committed empty stub (a lone `.gitkeep`), so a directory created
by the template's own fetch can never satisfy it — see docs/BUILD.md
("No downloads, ever").
