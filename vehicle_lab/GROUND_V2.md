# Vehicle Lab • Ground v2

Launch `Play-Vehicle-Lab.cmd` in the engine folder. **H** swaps courses and resets the rig and ground. Start in 4WD, hold W on lane 4, and use C to change camera or V for a tyre close-up. On the ridge course the start leads to a 2.45 m packed dirt crest, a muddy hollow, loose sand and the original ford. The hollow starts filled. Key 5 drains it, 6 soaks the ground, 7 bakes existing ruts, G toggles rain and F accelerates drying. Backspace clears wheel deformation. The lab no longer renders ballistic wheel spray, mud clods or impact beads. Streaks, impact rings, tyre coating, wash and wakes remain.

## Reusing DriveOnMud3D

```gdscript
extends DriveOnMud3D

@export var vehicle: Node3D

func sample(x: float, z: float) -> Vector2:
    return Vector2(0.09*x + 0.25*sin(z*0.4), 1 if x<0 else 3)

func _ready():
    var p := get_materials()
    p.loose_sand.dry_sink = 0.17
    set_materials(p)
    configure_ground(sample, Vector2i(7,9), -10000.0)
    stream_ground(vehicle.global_position)

func _physics_process(_dt):
    stream_ground(vehicle.global_position)
```

- Use a unit-scale static body. Coordinates are local metres, Y up. Return a height or a Vector2 of height and material ID. Keep the function deterministic. It runs synchronously when vertices enter the window. Configure before driving. Call stream_ground on the main physics tick, outside the rigid body callback. Weather uses advance_weather(seconds, rain, sunlight) at 5 Hz.
- IDs 0 through 3 are mud, loose_sand, snow and dirt. The surface_profiles property controls dry grip, wet grip loss, drag, dry and saturated sink limits in metres, and yield rate. These are tunable approximations. Snow uses the same deformable soil and coating model. There is no thermal snow simulation.
- Each 3 m chunk has 21 cells per axis. Up to 63 chunks share one vertex lattice. get_grid_size and get_window_center describe it. get_base_heights + get_heights give physical elevation. The RGBA mirror encodes moisture, water mapped to 200 mm, crust and material ID divided by three. Render water above the collision surface. The water level parameter seeds shallow depressions. Set it below the course for no initial pool.
- The window reuses overlapping Jolt owners and copies overlapping soil histories on crossings. Outside the window there is no deformable collision or history. Returning regenerates evicted ground. Provide a visual backdrop for a larger world. The lab bakes only a static strip matching its finite test lane. Water exchange uses four neighbours and the sum of base elevation, displacement and water depth. The edge of the active window is closed to flow.
- Run `--headless --path vehicle_lab --script res://check_ground.gd --fixed-fps 120` with the custom engine for the moving-window and driven checks. check_flow.gd covers cross-rut exchange, rain hits and ford washing.

## Measurements on Intel UHD, Vulkan Mobile, 1280 × 720, VSync off

Development editor 4.7.2. One warmup and three timed runs to Z = −105 m. FPS is the median of run averages. GPU and elapsed frame times use all timed frames, excluding warmup. The hill is a different workload.

| Course | Run FPS | Median FPS | Median GPU ms | p95 frame ms |
|---|---|---:|---:|---:|
| Original flat, repeated | 89.68 / 97.75 / 109.46 | 97.75 | 6.77 | 15.49 |
| Updated flat | 111.26 / 95.88 / 105.57 | 105.57 | 6.93 | 15.61 |
| Ridge | 104.98 / 113.00 / 105.67 | 105.67 | 6.64 | 15.82 |

An earlier archived run measured 111.83 FPS. The initial revision before batching static course markers and filtering soil detail measured 81.69 flat and 100.13 on the ridge. Run variation is substantial. No reliable GPU improvement or 105 FPS floor is established. Raw samples are under `.driveon/ground2` as paired, after2 and hill2 CSV files.

Jolt test at 120 Hz passed 324 slope probes and six stream shifts. Each forward crossing sampled 1,344 new vertices in three recycled chunks. The worst shift in the post-build test took 11.23 ms including visual sync. An idle stream check with a settled weather tick averaged 0.756 µs. In the driven pass no sampled tick on the hill had fewer than two wheel contacts. Depth at the deepest checked seam reached 95.5 mm with 0.0011 mm maximum collision mismatch. The flat cross-rut test conserved 215.43 L of water. Tyre coating dropped from 85.9% to 4.8% through the ford.
