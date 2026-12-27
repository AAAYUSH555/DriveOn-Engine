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

## Development build and isolated check

Run these from the fork directory in PowerShell. On an 8 GB machine use one
or two compiler jobs. Keep the build directory to reuse completed objects.

```powershell
$env:DRIVEON_JOBS = '2'
.\Build-DriveOn.cmd dev
if ($LASTEXITCODE -eq 0) { pwsh -NoProfile -File .\Verify-DriveOn.ps1 }
```

The dev profile batches up to eight includes per compilation unit and disables
optimization. Use the default build profile for performance measurements.
The engine C# solutions restore from NuGet.org independently of locally
installed editor packages. Build outputs and the test live outside the game.

The test runs in `.driveon/physics-check` with a local package source, a separate
NuGet cache and a disposable user profile. It loads a C# scene with Jolt set
to 120 Hz, drops a sphere onto a static floor and checks the build name, fall,
resting height and velocity after 240 ticks. A pass prints `DRIVEON_PHYSICS_OK`.
This checks native/managed integration. It does not benchmark the renderer,
load DriveOn, or build Android export templates.

## Native vehicle lab

Build the fork, then double-click Play-Vehicle-Lab.cmd. This is a small,
standalone test project under vehicle_lab. It requires the fork.
The launcher starts the rig in first gear, facing the mud bed.

- 1 loads the alternating ramps, 2 the jump, 3 the loose lane and 4 the mud.
- W applies throttle, S brakes, A and D steer, Space applies the rear brake.
- Q and E shift through reverse, neutral and four forward gears.
- T changes the front torque share between 50%, 0% and 100%.
- C cycles views, R resets in the current lane, Escape exits.

For a repeatable physics check, run from the engine directory in PowerShell.

```powershell
& .\bin\godot.windows.editor.x86_64.llvm.driveon.mono.console.exe --headless --path vehicle_lab --script res://check.gd --quit-after 1500 --fixed-fps 120
```

Look for `VEHICLE_CHECK_DONE failures=0`. A timeout alone does not count as a pass.

### Integration contract

DriveOnVehicle3D is a RigidBody3D. Supply a chassis collision shape and use
local -Z as forward, +Y as up. The four indices are front left, front right,
rear left, rear right. No VehicleWheel3D nodes are needed. Avoid double
application of forces by using only this solver on the test body.

- setup_wheel takes the mount in chassis space, radius in m, inertia in kg m²,
  rest length and compression travel in m, spring rate in N/m and damping in N s/m.
- set_drivetrain takes peak engine torque in N m, signed overall gear reduction
  including final drive, and a front axle fraction from zero to one.
- set_inputs takes throttle, service brake, signed steering (+1 left) and
  rear brake. All pedals run from 0 to 1.
- get_wheel_pose returns a chassis-local hub transform including tyre rotation.
  get_wheel_state returns contact in world space, compression, normal load, wheel
  speed, longitudinal slip speed, drive torque and friction. Poll only when needed.
- Set tyre_grip metadata on the ground body to scale combined traction. The
  default coefficient is 1. The solver respects the vehicle collision mask.

The prototype uses three ray samples per wheel, independent springs, an
approximate torque curve, a fixed axle split and open left/right differential
behavior. The links are visual indicators. There are no unsprung rigid bodies,
mechanical link constraints, fluid simulation or an automatic
gearbox in this module. The loose lane reduces friction on a solid surface.

### Deformable test lane

The vehicle lab starts in lane 4. Drive the length of the mud, press R and
drive back over the same tracks. Backspace restores the bed. Ruts persist
while the lab is open. Keys 1 through 3 retain the original test lanes.

DriveOnMud3D is a 9 by 54 metre static body with six shared-edge collision
tiles. Place at unit scale, with no fixed slab underneath. The native
DriveOnVehicle3D contact solver writes a directional contact patch whose
depth depends on wheel load, size, forward speed, slip and moisture. Loose
material accumulates along the shoulders. The same elevation grid feeds
the render shader and the Jolt height maps. Only touched tiles update,
at most 30 times per second. Other physics bodies can rest on the
deformed bed but only DriveOn wheels deform it.

This is an empirical surface model with a firm bottom. It does not simulate
fluid flow, individual grains or erosion. It has no disk
persistence or connection to the Wildridge save format.

Run the isolated mud regression in PowerShell from the engine folder.

```powershell
& .\bin\godot.windows.editor.x86_64.llvm.driveon.mono.console.exe --headless --path vehicle_lab --script res://check_mud.gd --quit-after 4000 --fixed-fps 120
```

Expect `MUD_CHECK_DONE failures=0`. The check removes each rig before
sampling the road with independent Jolt rays.

### Pressure and rut tests

Use minus or plus to change all four tyres in 2 PSI increments. B alternates
between the 1,800 kg test rig and the same rig with 600 kg of centred ballast.
V switches to a close-up of the left rear tyre. Reset the bed with Backspace
and restart the lane with R before comparing pressures on untouched ground.

The native set_tyre_pressure(index, psi) API can vary each tyre independently
from 10 to 55 PSI. The tyre and spring share displacement. get_wheel_state
reports pressure_psi, deflection_m, loaded_radius_m, patch_length_m,
patch_width_m and contact_normal. The solver uses the compressed radius in
wheel torque and slip calculations. The shared tyre mesh deforms on the GPU.
The mud bed tracks local packing in addition to elevation. Rolling firms
the surface, while sliding and wheelspin churn it. Removing a rig preserves
both fields, and reset_soil clears both.

These are empirical estimates for this lab. The contact patch derives from
a compliant radius and width, without a bead model or finite-element tyre.
The low-pressure settings are simulation controls only.

```powershell
& .\bin\godot.windows.editor.x86_64.llvm.driveon.mono.console.exe --headless --path vehicle_lab --script res://check_tyres.gd --quit-after 3300 --fixed-fps 120
```

Expect `TYRE_CHECK_DONE failures=0`. The rut check averages both troughs
across 41 cross sections after a separate fresh-bed run at each pressure.
