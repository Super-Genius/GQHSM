# This file is intentionally NOT a configure entry.
#
# The build enters through build/<Platform>/<BuildType>/ -> the platform
# CMakeLists.txt (cmaketemplate submodule) -> cmake/CommonBuildParameters.cmake,
# which owns ALL GQHSM wiring (submodule guards, the no-fetch guard, msbuild
# discovery, the two ordered solution targets, the artifact ctest). Configuring
# from the root also bypasses the no-fetch -D flags, so it is forbidden twice
# over. Fail loudly and point at the documented entry (docs/BUILD.md).
cmake_minimum_required(VERSION 3.22)

message(FATAL_ERROR
    "Do not configure from the repo root — it is not a build entry. "
    "Use the documented no-fetch configure scripts:\n"
    "  macOS/Linux:  scripts/configure.sh {osx|linux} [build-type]\n"
    "  Windows:      scripts\\configure.cmd\n"
    "(they pass -DZKLLVM_BUILD_DIR and -DTHIRDPARTY_DIR so configure "
    "fetches nothing — see docs/BUILD.md)")
