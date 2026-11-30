#!/usr/bin/env bash
# GQHSM corpus run gate + offline proof (permanent phase-gate script).
#
# Rebuilds the configured CMake tree and runs the corpus/harness ctest rows
# with every network path dead (dead proxy) and a FRESH NuGet package cache.
# The rebuild is scoped to the two BCL-only solutions — qf4Net.sln and H2D.sln,
# zero packages by construction — so a green run whose package scratch stayed
# EMPTY and whose logs show no egress host patterns is the repeatable proof
# that those builds are offline by construction (zero packages restored).
#
# The editor target (gqhsm_editor) is deliberately EXCLUDED: its Uno/SkiaSharp
# restore is the single sanctioned network step (D-09) and would correctly fail
# under the dead proxy. Target selection keeps the proof meaningful without
# weakening any assert below.
#
# Usage: scripts/run-corpus.sh [configured-build-tree]   (default build/OSX/Debug)
#
# bash is available on all three CI lanes (Windows uses Git Bash).
set -uo pipefail

GQHSM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_TREE="${1:-${GQHSM_ROOT}/build/OSX/Debug}"

if [ ! -f "${BUILD_TREE}/CMakeCache.txt" ]; then
    echo "error: '${BUILD_TREE}' is not a configured CMake tree — run scripts/configure.sh first" >&2
    exit 1
fi

# dotnet is user-space and not assumed to be on PATH: resolve it the same way
# cmake discovery does (DOTNET_ROOT convention, then the known install roots),
# then export DOTNET_ROOT so every child dotnet process resolves the runtime.
DOTNET_BIN="${DOTNET_EXECUTABLE:-}"
if [ -z "$DOTNET_BIN" ]; then
    for _candidate in "${DOTNET_ROOT:-}" "$HOME/.dotnet" /usr/local/share/dotnet /usr/share/dotnet /usr/lib/dotnet; do
        if [ -n "$_candidate" ] && [ -x "$_candidate/dotnet" ]; then
            DOTNET_BIN="$_candidate/dotnet"
            break
        fi
    done
fi
if [ -z "$DOTNET_BIN" ] || [ ! -x "$DOTNET_BIN" ]; then
    echo "error: dotnet not found — set DOTNET_ROOT (or DOTNET_EXECUTABLE); see docs/BUILD.md" >&2
    exit 1
fi
export DOTNET_ROOT="$(cd "$(dirname "$DOTNET_BIN")" && pwd)"
export PATH="$DOTNET_ROOT:$PATH"

# Dead proxy: every egress attempt fails fast against the discard port.
export HTTP_PROXY="http://127.0.0.1:9"
export HTTPS_PROXY="http://127.0.0.1:9"
export ALL_PROXY="http://127.0.0.1:9"
export http_proxy="$HTTP_PROXY" https_proxy="$HTTPS_PROXY" all_proxy="$ALL_PROXY"
export NO_PROXY=""

# Fresh package cache under build/: if anything beyond the SDK were needed,
# the restore would have to place it here — an empty directory after a green
# build is the zero-package claim made checkable.
LOG_DIR="${GQHSM_ROOT}/build/run-corpus-logs"
NUGET_PACKAGES="${GQHSM_ROOT}/build/run-corpus-nupkg"
rm -rf "$LOG_DIR" "$NUGET_PACKAGES"
mkdir -p "$LOG_DIR" "$NUGET_PACKAGES"
export NUGET_PACKAGES

echo "== rebuild (offline, fresh package cache: ${NUGET_PACKAGES}) =="
cmake --build "$BUILD_TREE" --target gqhsm_qf4net gqhsm_h2d 2>&1 | tee "$LOG_DIR/build.log"
BUILD_EXIT=${PIPESTATUS[0]}
if [ "$BUILD_EXIT" -ne 0 ]; then
    echo "FAIL: cmake --build exited ${BUILD_EXIT}" >&2
    exit 1
fi

echo "== ctest corpus/harness rows (offline) =="
ctest --test-dir "$BUILD_TREE" -R "gqhsm_corpus|gqhsm_samplelighter" --output-on-failure 2>&1 | tee "$LOG_DIR/ctest.log"
CTEST_EXIT=${PIPESTATUS[0]}
if [ "$CTEST_EXIT" -ne 0 ]; then
    echo "FAIL: ctest exited ${CTEST_EXIT}" >&2
    exit 1
fi

FAIL=0

# Assert 1: the fresh package scratch contains zero package files.
PACKAGE_COUNT=$(find "$NUGET_PACKAGES" -type f | wc -l | tr -d '[:space:]')
echo "== package cache: ${PACKAGE_COUNT} file(s) under ${NUGET_PACKAGES} =="
if [ "$PACKAGE_COUNT" -ne 0 ]; then
    echo "FAIL: expected an empty NUGET_PACKAGES scratch — packages were restored" >&2
    FAIL=1
fi

# Assert 2: no egress host patterns in any captured log.
EGRESS_HITS=$(grep -ilE 'nuget\.org|api\.nuget|dotnet\.microsoft\.com|index\.json' "$LOG_DIR"/*.log)
if [ -n "$EGRESS_HITS" ]; then
    echo "FAIL: egress patterns found in: ${EGRESS_HITS}" >&2
    FAIL=1
else
    echo "no egress patterns in any log"
fi

if [ "$FAIL" -ne 0 ]; then
    exit 1
fi

echo "== run-corpus PASS: corpus rows green offline, package cache empty, no egress =="
