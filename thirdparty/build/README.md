# thirdparty/build stubs — do not delete

GQHSM downloads nothing from GeniusVentures at configure time. The empty
`.gitkeep` directories under `build/<Platform>/<Release|Debug>[/<abi>]` exist
only to satisfy the cmaketemplate `CommonCompilerOptions.cmake` EXISTS probe
(`${PROJECT_SUPER_ROOT}/thirdparty/build/${BUILD_PLATFORM_NAME}/${CMAKE_BUILD_TYPE}${ABI_SUBFOLDER_NAME}`),
which skips its configure-time curl fetch of GeniusVentures/thirdparty release
archives when that path exists. The stubs are committed so a fresh clone is
no-fetch by construction — see docs/BUILD.md ("No downloads, ever") and the
no-fetch guard in cmake/CommonBuildParameters.cmake.
