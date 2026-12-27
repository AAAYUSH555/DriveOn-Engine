# Run from PowerShell after Build-DriveOn.cmd dev. No DriveOn game files required.
$ErrorActionPreference = 'Stop'
$editor = Join-Path $PSScriptRoot 'bin\godot.windows.editor.x86_64.llvm.driveon.mono.exe'
$feed = Join-Path $PSScriptRoot 'bin\GodotSharp\Tools\nupkgs'
$probe = Join-Path $PSScriptRoot '.driveon\physics-check'
if (!(Test-Path $editor) -or !(Test-Path "$feed\Godot.NET.Sdk.4.7.2.nupkg")) {
    throw 'Complete the native editor and .NET build first.'
}
New-Item -ItemType Directory -Force -Path $probe | Out-Null
$localSdk = Join-Path $env:LOCALAPPDATA 'Microsoft\dotnet'
if (Test-Path "$localSdk\dotnet.exe") {
    $env:DOTNET_ROOT = $localSdk
    $env:PATH = "$localSdk;$env:PATH"
}
# Resolve the engine's SDK and assemblies from this build only.
$env:DOTNET_CLI_HOME = "$probe\.cli"
$env:DOTNET_NOLOGO = '1'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
# Rebuilt GodotSharp packages can have the same upstream version but different types.
$id = (Get-FileHash "$feed\GodotSharp.4.7.2.nupkg").Hash.Substring(0,16)
$env:NUGET_PACKAGES = "$probe\.packages\$id"
$env:APPDATA = "$probe\.appdata"
$env:LOCALAPPDATA = "$probe\.local"
$feedXml = [Security.SecurityElement]::Escape($feed)
@"
<configuration><packageSources>
  <clear />
  <add key="DriveOn" value="$feedXml" />
</packageSources></configuration>
"@ | Set-Content "$probe\NuGet.Config" -Encoding ascii
@'
<Project Sdk="Godot.NET.Sdk/4.7.2">
  <PropertyGroup>
    <TargetFramework>net9.0</TargetFramework>
    <EnableDynamicLoading>true</EnableDynamicLoading>
  </PropertyGroup>
</Project>
'@ | Set-Content "$probe\PhysicsCheck.csproj" -Encoding ascii
@'
config_version=5
[application]
config/name="DriveOn Engine Physics Check"
run/main_scene="res://Check.tscn"
config/features=PackedStringArray("4.7", "C#", "Mobile")
[dotnet]
project/assembly_name="PhysicsCheck"
[physics]
common/physics_ticks_per_second=120
3d/physics_engine="Jolt Physics"
[rendering]
renderer/rendering_method="mobile"
'@ | Set-Content "$probe\project.godot" -Encoding ascii
@'
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://Check.cs" id="1"]

[node name="Check" type="Node3D"]
script = ExtResource("1")
'@ | Set-Content "$probe\Check.tscn" -Encoding ascii
@'
using Godot;

public partial class Check : Node3D
{
    private RigidBody3D body;
    private int ticks;
    private bool fell;
    private bool nativeModule;
    public override void _Ready()
    {
        var rig = new DriveOnVehicle3D();
        rig.SetDrivetrain(360, 14.2f, 0.5f);
        rig.ResetWheels();
        nativeModule = rig.GetEngineRpm() == 850 && rig.GetWheelPose(2).Origin.Z > 0;
        rig.SetTyrePressure(0, 18.0f);
        nativeModule &= rig.GetWheelState(0)["pressure_psi"].AsSingle() == 18.0f;
        rig.Free();
        GD.Print($"DriveOnVehicle3D={nativeModule}");
        var bed = new DriveOnMud3D();
        nativeModule &= bed.GetHeights().Length == 64 * 379 && bed.GetRevision() == 0;
        bed.Free();
        GD.Print($"DriveOnMud3D initialized={nativeModule}");
        var floor = new StaticBody3D { Position = new Vector3(0, -0.5f, 0) };
        floor.AddChild(new CollisionShape3D { Shape = new BoxShape3D { Size = new Vector3(10, 1, 10) } });
        AddChild(floor);
        body = new RigidBody3D { Position = new Vector3(0, 3, 0), Mass = 40 };
        body.AddChild(new CollisionShape3D { Shape = new SphereShape3D { Radius = 0.4f } });
        AddChild(body);
    }
    public override void _PhysicsProcess(double delta)
    {
        fell |= body.LinearVelocity.Y < -1.0f;
        if (++ticks != 240) return;
        var build = Engine.GetVersionInfo()["build"].AsString();
        var physics = ProjectSettings.GetSetting("physics/3d/physics_engine").AsString();
        var y = body.GlobalPosition.Y;
        GD.Print($"Build={build} Physics={physics} Hz={Engine.PhysicsTicksPerSecond} Y={y} V={body.LinearVelocity.Y}");
        var ok = nativeModule && build == "driveon" && physics == "Jolt Physics" && Engine.PhysicsTicksPerSecond == 120
            && fell && Mathf.Abs(y - 0.4f) < 0.03f && body.LinearVelocity.Length() < 0.1f;
        GD.Print(ok ? "DRIVEON_PHYSICS_OK" : "DRIVEON_PHYSICS_FAILED");
        GetTree().Quit(ok ? 0 : 1);
    }
}
'@ | Set-Content "$probe\Check.cs" -Encoding ascii
Push-Location $probe
try {
    & dotnet build PhysicsCheck.csproj -m:1 /nodeReuse:false -p:UseSharedCompilation=false --verbosity minimal
    if ($LASTEXITCODE -ne 0) { throw 'C# compilation failed.' }
    $log = Join-Path $probe 'run.log'
    $err = Join-Path $probe 'errors.log'
    $p = Start-Process -FilePath $editor -ArgumentList '--headless --path . --quit-after 600' -WorkingDirectory $probe -WindowStyle Hidden -PassThru -RedirectStandardOutput $log -RedirectStandardError $err
    if (!$p.WaitForExit(90000)) { $p.Kill(); throw 'Physics check timed out.' }
    Get-Content $log
    Get-Content $err
    if ($p.ExitCode -ne 0 -or !(Select-String -Path $log -SimpleMatch 'DRIVEON_PHYSICS_OK') -or (Select-String -Path $err -Pattern 'ERROR:|Unhandled exception')) {
        throw 'Engine verification failed. See .driveon\physics-check logs.'
    }
} finally {
    Pop-Location
}
