@echo off
setlocal
cd /d "%~dp0"
set "TOOLS=%CD%\.driveon"
set "PY=%TOOLS%\venv\Scripts\python.exe"
set "MINGW_PREFIX=%TOOLS%\llvm-mingw-20261215-ucrt-x86_64"
if exist "%LOCALAPPDATA%\Microsoft\dotnet\sdk" set "DOTNET_ROOT=%LOCALAPPDATA%\Microsoft\dotnet"
set "PATH=%MINGW_PREFIX%\bin;%TOOLS%\venv\Scripts;%DOTNET_ROOT%;%PATH%"
set "BUILD_NAME=driveon"
set "NUGET_PACKAGES=%TOOLS%\packages"
set "DOTNET_CLI_HOME=%TOOLS%\dotnet"
if not defined DRIVEON_JOBS set "DRIVEON_JOBS=1"
if not exist "%PY%" exit /b 2
if not exist "%MINGW_PREFIX%\bin\clang++.exe" exit /b 3
set "OPTIONS=platform=windows target=editor arch=x86_64 use_mingw=yes use_llvm=yes module_mono_enabled=yes d3d12=no accesskit=no winrt=no angle=no extra_suffix=driveon debug_symbols=no"
if /i "%~1"=="dev" set "OPTIONS=%OPTIONS% scu_build=yes scu_limit=8 optimize=none"
if /i "%~1"=="check" (
    "%PY%" -m SCons %OPTIONS% -n -j%DRIVEON_JOBS%
    if errorlevel 1 exit /b 1
    exit /b 0
)
"%PY%" -m SCons %OPTIONS% -j%DRIVEON_JOBS% || exit /b 1
set "EDITOR="
for /f "delims=" %%F in ('dir /b bin\godot.windows.editor.x86_64*driveon*.exe ^| findstr /v /i /c:".console.exe"') do set "EDITOR=bin\%%F"
if not defined EDITOR exit /b 4
if not exist bin\_sc_ type nul > bin\_sc_
"%EDITOR%" --headless --generate-mono-glue modules\mono\glue || exit /b 1
"%PY%" modules\mono\build_scripts\build_assemblies.py --godot-output-dir=bin --godot-platform=windows || exit /b 1
"%EDITOR%" --headless --version || exit /b 1
echo Ready: %EDITOR%
