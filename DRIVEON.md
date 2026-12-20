# DriveOn Engine

A separate Windows x86-64 .NET editor fork based on Godot 4.7.2-stable (ed1daf0bf).
The editor and project manager have distinct window titles. Engine identifiers,
C# names and project formats stay compatible with the upstream base.
The self-contained marker keeps editor preferences under bin/editor_data.

## Build

Use Windows x64, Python 3.11 and the .NET 8 and 9 SDKs. From the engine root
in PowerShell, prepare the portable tools once.

```powershell
python -m venv .driveon\venv
.\.driveon\venv\Scripts\python.exe -m pip install SCons==4.11.1
$zip='.driveon\llvm.zip'
curl.exe -fLsS --retry 2 https://github.com/mstorsjo/llvm-mingw/releases/download/20261215/llvm-mingw-20261215-ucrt-x86_64.zip -o $zip
if ((Get-FileHash $zip).Hash -ne '3a8a99a53ba23f48e8f9c41214e3170a97aeb1b0b7d9dd2eb4e2c514669a2797'){throw 'Compiler checksum mismatch'}
tar.exe -xf $zip -C .driveon
& .\.driveon\llvm-mingw-20261215-ucrt-x86_64\bin\clang++.exe --version
```

Run `.\Build-DriveOn.cmd check` for a dry run or `.\Build-DriveOn.cmd` to
build the editor, generate C# bindings and compile the managed tools.
The default is one job. Set DRIVEON_JOBS to change it.
This profile targets Vulkan and OpenGL. D3D12, WinRT, ANGLE and AccessKit are disabled
because their external SDKs are not bundled. Export templates are separate builds.

Launch the driveon editor binary under bin. Use a disposable project for initial
experiments. Keep game files, assets, credentials and local builds outside this public fork.
See LICENSE.txt for the upstream license.
