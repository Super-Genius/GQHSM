@echo off
REM GQHSM no-fetch configure (Windows) - the documented configure command.
REM Self-locating: safe to run from any directory (%~dp0 is this script's
REM scripts\ dir; the script pushes to the repo root first). %CD% below is
REM that root, quoted so a clone path containing a space stays one argument.
REM
REM The -D flags below plus the committed thirdparty\build stub dirs are the
REM NO-FETCH CONTRACT - never configure GQHSM without them:
REM   -DZKLLVM_BUILD_DIR  is DEFINED but deliberately not populated: a defined
REM                       value suppresses build\CommonCompilerOptions.cmake's
REM                       configure-time zkLLVM curl fetch (GQHSM uses no zkLLVM).
REM   -DTHIRDPARTY_DIR    pins the thirdparty root inside the workspace, and
REM                       the committed empty thirdparty\build\Windows\<Cfg>
REM                       stub dirs satisfy the template's EXISTS probe,
REM                       skipping its thirdparty curl fetch. GQHSM downloads
REM                       no GeniusVentures thirdparty - ever. See
REM                       docs\BUILD.md.
setlocal
set "GQHSM_ROOT=%~dp0.."
pushd "%GQHSM_ROOT%" || exit /b 1
cmake -S build\Windows -B build\Windows\Release -G "Visual Studio 17 2022" -A x64 ^
  -DCMAKE_BUILD_TYPE=Release ^
  -DZKLLVM_BUILD_DIR="%CD%\zkLLVM-unused" ^
  -DTHIRDPARTY_DIR="%CD%\thirdparty"
popd
