@echo off
setlocal
cd /d "%~dp0"
set "EDITOR=%CD%\bin\godot.windows.editor.x86_64.llvm.driveon.mono.exe"
if not exist "%EDITOR%" (
    echo Build DriveOn Engine first with Build-DriveOn.cmd dev.
    pause
    exit /b 1
)
if exist "%LOCALAPPDATA%\Microsoft\dotnet\dotnet.exe" (
    set "DOTNET_ROOT=%LOCALAPPDATA%\Microsoft\dotnet"
    set "PATH=%LOCALAPPDATA%\Microsoft\dotnet;%PATH%"
)
start "" "%EDITOR%" --path "%CD%\vehicle_lab"
