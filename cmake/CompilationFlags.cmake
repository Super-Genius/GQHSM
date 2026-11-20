# GQHSM compiles no C/C++ targets — every product assembly is built by msbuild
# from the two solutions (see cmake/DotnetTargets.cmake). This file exists only
# because build/CompilationFlags.cmake (cmaketemplate submodule) forwards to it
# unconditionally; the template's add_flag() machinery configures C++ toolchain
# warning flags and is therefore intentionally unused here.
