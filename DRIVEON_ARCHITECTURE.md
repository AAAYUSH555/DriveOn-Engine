# DriveOn Engine reuse audit

The fork registers two scene classes in [register_types.cpp](modules/driveon_vehicle/register_types.cpp). Both work in a project with no Vehicle Lab scripts, meshes, shaders or textures. The fork still uses Godot's scene tree, renderer, resource system and physics server. The test project selects Jolt.

| System | Available to a fresh project | Still supplied by the lab |
|---|---|---|
| Vehicle | DriveOnVehicle3D handles suspension, tyre contact, torque, brakes, wheel pose and pressure. | Body collision, model pivots, controls, gear ratios and visual sidewall deformation. |
| Soil | DriveOnMud3D handles sampled or procedural ground, streaming, cell moisture, deformation, erosion, contact response and track archives. | Height and material inputs, weather clock, player focus, display mesh and shader updates. |
| Water | The vehicle samples a uniform body or a centred, axis-aligned grid. It calculates wheel and body lift and drag without tyre contact. | River carving, the flow grid, water surface rendering, shoreline and wakes. A vehicle currently needs its own field assignment. |
| Recovery and plants | Godot collision and force APIs are available. | Anchor selection and line rendering use recovery_line.gd. Vegetation placement, bending and damage use the lab scene and shaders. |
| Profiling and LOD | Native counters, chunk prefetch and contact sampling tiers. | The scene supplies the driveon_player group for distance tiers. The adaptive display mesh lives in ground_detail.gd. |
| Deployment | The local build produces a Windows .NET editor with the native module. | Windows and Android export templates containing the module still need build and launch checks. |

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

## Engineering priorities

1. Extend the new saved wheel setup with editor mount and suspension previews. Confirm generated C# wrappers after a full managed build.
2. Give a new project a reusable ground resource and preview, then a shared water field with an explicit world transform. Replace the Valley shader's fixed 161-sample, 220 m assumptions before scaling to other worlds.
3. Separate the winch from the Valley height sampler and make vehicle displacement configurable. Keep route layout and art in the project.
4. Measure optimized builds before changing rendering. Validate a standalone desktop template first, then Android on a device. The editor's headless and GPU results do not prove export support.
