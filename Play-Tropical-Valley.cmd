@echo off
setlocal
set "ENGINE=%~dp0bin\godot.windows.editor.x86_64.llvm.driveon.mono.exe"
if not exist "%ENGINE%" (
    echo DriveOn Engine binary not found: %ENGINE%
    exit /b 1
)
if exist "%LOCALAPPDATA%\Microsoft\dotnet\dotnet.exe" (
    set "DOTNET_ROOT=%LOCALAPPDATA%\Microsoft\dotnet"
    set "PATH=%LOCALAPPDATA%\Microsoft\dotnet;%PATH%"
)
start "" "%ENGINE%" --path "%~dp0vehicle_lab" --rendering-driver vulkan --rendering-method mobile "res://valley.tscn"
