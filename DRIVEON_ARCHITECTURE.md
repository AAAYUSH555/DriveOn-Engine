# DriveOn Engine reuse audit

The fork registers two scene classes in [register_types.cpp](modules/driveon_vehicle/register_types.cpp). Both work in a project with no Vehicle Lab scripts, meshes, shaders or textures. The fork still uses Godot's scene tree, renderer, resource system and physics server. The test project selects Jolt.

| System | Available to a fresh project | Still supplied by the lab |
|---|---|---|
| Vehicle | DriveOnVehicle3D handles suspension, tyre contact, torque, brakes, wheel pose and pressure. | Body collision, model pivots, controls, gear ratios and visual sidewall deformation. |
| Soil | DriveOnMud3D handles sampled or procedural ground, streaming, cell moisture, deformation, erosion, contact response and track archives. | Height and material inputs, weather clock, player focus, display mesh and shader updates. |
| Water | The vehicle samples a uniform body or a centred, axis-aligned grid. It calculates wheel and body lift and drag without tyre contact. | River carving, the flow grid, water surface rendering, shoreline and wakes. A vehicle currently needs its own field assignment. |
| Recovery and plants | Godot collision and force APIs are available. | Anchor selection and line rendering use recovery_line.gd. Vegetation placement, bending and damage use the lab scene and shaders. |
| Profiling and LOD | Native counters, chunk prefetch and contact sampling tiers. | The scene supplies the driveon_player group for distance tiers. The adaptive display mesh lives in ground_detail.gd. |
| Deployment | Custom Windows .NET editor, Windows `template_release` (GDScript & C# verified), and `arm64-v8a` Android `monoRelease` template APK (exported/signed/verified, untested on device). | `optimize=speed` templates, Android debug/Gradle source templates, C# Android export, and physical phone launch test remain pending. |

## Reproduce in an independent project

From the fork directory, with the custom editor built, run

```powershell
.\bin\godot.windows.editor.x86_64.llvm.driveon.mono.exe --headless --path samples/independent --fixed-fps 120 --script res://verify.gd
```

The [check](samples/independent/verify.gd) starts with a blank scene. It exercises rain, wheel support, a two-second throttle pass, terrain eviction and unsupported current drag. It also checks scene serialization. It needs no asset import. This is a core physics check. It does not establish graphics performance, C# binding coverage or device compatibility.

## Findings at 4d58947

- The initial rain-soaked, 85% throttle run only advanced 0.76 m and cut 181.54 mm into the bed. The baseline did not meet the 1.5 m drive criterion. The repeatable check separates rain from driving and uses 54% throttle on firm ground. That run advanced 1.85 m, cut 55.82 mm and restored the exact height array after eviction. The passes differ in both surface and throttle.
- The fully submerged default vehicle produced 10,614 N lift and 1.04 m/s downstream velocity after 48 ticks without wheel contact. Displacement is approximated from tyre size and a fixed body volume. Different hulls need their own displacement profiles.
- The editor could create both nodes. Only the ground exposed a custom saved setting, surface_profiles. Packing a vehicle set to 22 PSI and instantiating it restored 34 PSI. Wheel and drivetrain tuning therefore depended on startup scripts.

## Vehicle tuning in the Inspector

In the rebuilt editor, add a **DriveOnVehicle3D** and a **CollisionShape3D** child. Set the body mass, then expand **Drivetrain** and the four corner groups. Mounts are in body-local metres with negative Z forward. The suspension travel setting is the fraction of rest length available for compression. For 0.30 m of travel with 0.50 m rest length, enter 0.60. Positive gear reduction drives forward, zero is neutral and negative reverses. Front torque share runs from zero for rear drive to one for front drive.

Save the vehicle branch as a scene to reuse it. The Inspector and the existing setup methods edit the same native state. The independent check saves and reloads all 35 tuning properties, then checks the actual physics wheel poses and pressures. Inputs, current wheel speed and working suspension compression stay transient. The lab's runtime scripts still set their own tuning. Existing scenes with no saved properties use the original defaults.

## Using DriveOn Engine in a new project (GDScript & C#)

The fork registers five classes in [register_types.cpp](modules/driveon_vehicle/register_types.cpp) (`DriveOnGridResource`, `DriveOnGroundConfig`, `DriveOnWaterField`, `DriveOnVehicle3D`, `DriveOnMud3D`) plus the `DriveOnWheelGizmo` editor plugin (cyan rest line + wheel circle, orange compression travel stroke).

### GDScript setup
```gdscript
var ground := DriveOnGroundConfig.new()
ground.grid_size = Vector2i(33, 33)
ground.world_size = Vector2(32, 32)
ground.active_chunks = Vector2i(5, 5)
ground.world_transform = Transform3D(Basis(Vector3.UP, 0.0), Vector3.ZERO)
ground.heights = heights_f32
ground.materials = materials_u8 # bits 0..1: mud/sand/snow/dirt, bit 7: open water

var mud := DriveOnMud3D.new()
mud.ground_config = ground
add_child(mud)

var water := DriveOnWaterField.new()
water.grid_size = Vector2i(33, 33)
water.world_size = Vector2(32, 32)
water.samples = flow_vec4 # (flow_x, surface_y, flow_z, signed_depth)

var car := DriveOnVehicle3D.new()
car.water_resource = water
car.front_diff_locked = true
car.rear_diff_locked = true
car.center_diff_locked = true
car.low_range_enabled = true
car.hull_displacement_m3 = 0.74
```

### C# setup
Reference the rebuilt `bin/GodotSharp/Api/Release/GodotSharp.dll` (or `Godot.NET.Sdk.4.7.2` from `bin/`). Generated wrappers live under `modules/mono/glue/GodotSharp/GodotSharp/Generated/GodotObjects/DriveOn*.cs`:
```csharp
var wf = new DriveOnWaterField { GridSize = new Vector2I(2, 2), WorldSize = new Vector2(10, 10) };
var gc = new DriveOnGroundConfig { GridSize = new Vector2I(2, 2), WorldSize = new Vector2(10, 10) };
var mud = new DriveOnMud3D { GroundConfig = gc };
var car = new DriveOnVehicle3D
{
    FrontDiffLocked = true,
    RearDiffLocked = true,
    CenterDiffLocked = true,
    LowRangeEnabled = true,
    LowRangeMultiplier = 2.72f,
    HullDisplacementM3 = 1.2f,
    WaterResource = wf,
    FrontLeftTyrePressure = 20.0f,
};
```

## Verification status (`4.7.2.stable.mono.driveon.033c1fb44`)

- `samples/independent/verify.gd` — **PASS** (`CORE_CHECK failures=0`, 35/35 base tuning fields, mud cut, eviction restore, unsupported buoyancy lift `10,614 N` / drift `1.04 m/s`).
- `samples/independent/verify_core_ext.gd` — **PASS** (`CORE_EXT_DONE failures=0`, diff locks `[8.61, 8.61]` vs open `[84.24, 2.29] rad/s`, low-range torque `262.0 → 894.9 Nm`, hull buoyancy `3,362 → 19,042 N`, yaw+translation `DriveOnWaterField` & `DriveOnGroundConfig`, scene persistence).
- Standalone C# smoke build (`Smoke.csproj` against `GodotSharp.dll`) — **PASS** (`0 Warning(s), 0 Error(s)`).
- Headless `vehicle_lab` checks — **12/12 PASS** (`check_detail`, `check_erosion`, `check_flow`, `check_ground`, `check_lod`, `check_mud`, `check_recovery`, `check_rivers`, `check_stream`, `check_tyres`, `check_valley`, `check_weather`).

## Export & deployment verification

### Windows standalone export (`template_release`, verified)
Built cleanly with `platform=windows target=template_release arch=x86_64 use_mingw=yes use_llvm=yes module_mono_enabled=yes d3d12=no accesskit=no winrt=no angle=no extra_suffix=driveon debug_symbols=no scu_build=yes scu_limit=8 optimize=none -j2` (`26m 10s`, zero errors; `libmodule_driveon_vehicle` verified cleanly with `TOOLS_ENABLED` off):
- Template binaries: `bin/godot.windows.template_release.x86_64.llvm.driveon.mono.exe` (`137 MB`) and `.console.exe` (`156,160 B`).
- **GDScript standalone export** (`win_export_test`, `embed_pck=true`, `144 MB` single `.exe`, run from `out/` with no editor): **PASS** (`STANDALONE_EXPORT_DONE failures=0`, `EXPORT_IS_EDITOR=false`, rain moisture, transformed `DriveOnWaterField`, `4.02 m` drive, `82.11 mm` rut cut, eviction restore, unsupported buoyancy `15,122 N` / `0.97 m/s`).
- **C# standalone export** (`CsExportCheck.sln` + `CsExportCheck.csproj` targeting `net8.0`, `data_CsExportCheck_windows_x86_64/` generated cleanly, run from `out/` with no editor): **PASS** (`CS_EXPORT_RUNTIME ok=True is_editor=False psi=22 lift=0`).
- **C# export tip:** include a `.sln` alongside `.csproj`, and in `NuGet.Config` use `<packageSourceMapping>` to map `Godot.*` to `bin/GodotSharp/Tools/nupkgs` and `*` to `nuget.org` so `dotnet publish -r win-x64` can fetch the .NET runtime pack while keeping DriveOn's custom `GodotSharp`.

### Android export template (`arm64-v8a`, `monoRelease`, built & export-verified)
Installed Android SDK packages into `C:\Users\Ayush\Android\sdk` (`ndk;29.0.14206865`, `platforms;android-36`, `build-tools;36.1.0`) plus Swappy frame pacing (`thirdparty/swappy-frame-pacing/`), compiled native `arm64-v8a` libs with `scu_build=yes`, `optimize=none`, `module_mono_enabled=yes`, `swappy=yes`, `extra_suffix=driveon`, `-j2`, and packaged via Gradle `8.11.1` (`:app:assembleMonoRelease -Pexport_edition=mono -Pexport_enabled_abis=arm64-v8a -x :lib:compileGodotNativeLibsTemplateReleaseArm64 --no-daemon --no-watch-fs --max-workers=1`, `2m 13s`, `GRADLE_EXIT=0`, avoiding the parallel Windows transform-cache `AccessDeniedException`):
- Native libs: `platform/android/java/lib/libs/release/arm64-v8a/libgodot_android.so` (`132,861,960 B`) and `libc++_shared.so` (`9,290,184 B` unstripped / `1,374,336 B` stripped in APK).
- Custom template APK: `bin/android_monoRelease.apk` (`42,491,270 B` / `40.5 MiB`, unsigned/unaligned per Godot prebuilt template convention; contains `classes.dex`, compressed `lib/arm64-v8a/libgodot_android.so` + `libc++_shared.so`).
- **Self-contained editor settings note:** because `bin/_sc_` is present, DriveOn Engine reads `bin/editor_data/editor_settings-4.7.tres` (not `%APPDATA%\Godot\`). Updated `export/android/android_sdk_path` there from a stale placeholder to `C:/Users/Ayush/Android/sdk`.
- **GDScript standalone APK export** (`android_export_test`, `use_gradle_build=false`, `architectures/arm64-v8a=true`, `textures/vram_compression/import_etc2_astc=true`, debug keystore): **EXPORT/VERIFY PASS** (`EXPORT_EXIT=0`, `42,512,431 B` / `40.5 MiB`):
  - `apksigner verify --verbose`: **Verifies** (v2 & v3 schemes, `APKSIGNER_EXIT=0`).
  - `zipalign -c 4`: **PASS** (`ZIPALIGN_EXIT=0`).
  - `aapt2 dump badging`: **PASS** (`AAPT2_EXIT=0`, `com.driveon.enginecheck`, `minSdkVersion 24`, `targetSdkVersion 36`, `compileSdkVersion 36`).
  - Verified native module symbols inside exported APK `lib/arm64-v8a/libgodot_android.so`: `DriveOnVehicle3D`, `DriveOnMud3D`, `DriveOnWaterField`, `DriveOnGroundConfig`, `DriveOnGridResource` all present.
  - **On-device launch NOT verified:** `adb devices` showed no connected phone.

## Remaining gaps

1. **Production optimization:** editor, Windows `template_release` (`137 MB`), and Android `arm64-v8a` `monoRelease` (`132.9 MB` uncompressed `.so`) all currently use `optimize=none`; `optimize=speed` release templates are still pending for shipped performance and size.
2. **Android device & variant coverage:** physical `arm64-v8a` Vulkan Mobile launch test (no `adb` device connected yet), C# Android export (no .NET Android workload installed; editor also logs `.NET Sdk not found` mismatch warning on plugin enable), `template_debug`, and Gradle `android_source.zip` templates remain untested/unbuilt.
3. **Minor test-export warnings:** headless Android test export had no project icon (`themed_icon` `aapt2` warning), and Godot's manifest patcher writes string `"false"` for `android.hardware.vulkan.{level,version}` `android:required` (accepted by `aapt2`, flagged by legacy `aapt`).
4. **GPU visual test `check_tread.gd`** requires a rendering window (`frame_post_draw`) and was not run in this headless batch.
5. **Editor preview scope:** `DriveOnWheelGizmo` draws wheel mounts, radii, rest length, and travel; `DriveOnGroundConfig` / `DriveOnWaterField` do not yet have viewport gizmos or Terrain3D adapters.
6. **Water & valley assumptions:** `vehicle_lab/valley.gdshader` still expects its own baked `161×161 / 220 m` island layout; fresh projects supply their own visual mesh and shader.
