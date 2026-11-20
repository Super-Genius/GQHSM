#!/usr/bin/env bash
# GQHSM no-fetch configure (macOS/Linux) — the documented configure command.
#
# Usage: scripts/configure.sh {osx|linux} [Release|Debug]
#   (build type defaults to Release)
#
# The -D flags below plus the committed thirdparty/build stub dirs are the
# NO-FETCH CONTRACT — never configure GQHSM without them:
#   -DZKLLVM_BUILD_DIR  is DEFINED but deliberately not populated: a defined
#                       value suppresses build/CommonCompilerOptions.cmake's
#                       configure-time zkLLVM curl fetch (GQHSM uses no zkLLVM;
#                       revisit if crypto3 is ever linked).
#   -DTHIRDPARTY_DIR    pins the thirdparty root inside the workspace, and the
#                       committed empty thirdparty/build/<Platform>/<Cfg>[/<abi>]
#                       stub dirs satisfy the template's EXISTS probe, skipping
#                       its thirdparty curl fetch. GQHSM downloads no
#                       GeniusVentures thirdparty — ever. See docs/BUILD.md.
set -euo pipefail

GQHSM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
    echo "usage: scripts/configure.sh {osx|linux} [Release|Debug]" >&2
    exit 1
fi
PLATFORM="$1"
BUILD_TYPE="${2:-Release}"

case "${PLATFORM}" in
    osx)   CMAKE_PLATFORM_DIR="OSX" ;;
    linux) CMAKE_PLATFORM_DIR="Linux" ;;
    *)
        echo "error: unknown platform '${PLATFORM}' (expected: osx or linux)" >&2
        exit 1
        ;;
esac

case "${BUILD_TYPE}" in
    Release|Debug) ;;
    *)
        echo "error: unsupported build type '${BUILD_TYPE}' (expected: Release or Debug —" \
             "only those have committed thirdparty/build stub dirs)" >&2
        exit 1
        ;;
esac

exec cmake \
    -S "${GQHSM_ROOT}/build/${CMAKE_PLATFORM_DIR}" \
    -B "${GQHSM_ROOT}/build/${CMAKE_PLATFORM_DIR}/${BUILD_TYPE}" \
    -G Ninja \
    -DCMAKE_BUILD_TYPE="${BUILD_TYPE}" \
    -DZKLLVM_BUILD_DIR="${GQHSM_ROOT}/zkLLVM-unused" \
    -DTHIRDPARTY_DIR="${GQHSM_ROOT}/thirdparty"
