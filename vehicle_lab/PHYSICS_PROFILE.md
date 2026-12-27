# DriveOn Engine • Adaptive vehicle physics

## Setup

This is a Windows lab result from the separate Godot 4.7.2 Mono fork, LLVM development editor with optimization disabled. Rendering used Intel UHD, Vulkan Forward Mobile at 960 × 540. The results do not predict Android performance or the frame rate of the full game.

- Each vehicle starts on a fresh 9 × 54 m bed at z = 21 m, travelling at 5 m/s with 50% throttle. Vehicles start 16 m apart. The first vehicle is the focus. Jolt and the wheel solver run at 120 Hz.
- For each case the archived instrumented build ran immediately before the revised build. The benchmark discards an entire warmup run, recreates the world each run, then discards 24 settling ticks and records 450 ticks five times. Numbers pool all 2,250 samples with linearly interpolated p95. No outliers were filtered.
- Rendering was measured separately with shadows, rig meshes and mud surfaces. The same fixed simulation advances four physics ticks per rendered frame, VSync off, without real-time pacing. Three measured runs of 112 draws follow a warmup run and 72 settling ticks per run. Wall time measures successive post-draw events including simulation. CPU and GPU use root viewport timers and can overlap. These values cannot be added to headless physics timings.
- The physics total spans the main physics iteration. Tyres exclude nested soil work. Soil combines per-tick contact queries, deformation and publishing dirty height maps. Jolt measures the server step. Other engine work and scripts remain in the total. Times are milliseconds, median / p95.

## Results

| Measurement | 4 before | 4 adaptive | 12 before | 12 adaptive |
|---|---:|---:|---:|---:|
| Physics tick | 2.282/26.899 | 2.285/9.894 | 6.139/77.531 | 3.624/11.213 |
| Tyre solver | 1.445/2.331 | 1.421/2.140 | 4.725/6.129 | 2.524/3.700 |
| Soil combined | 0.094/24.301 | 0.098/6.160 | 0.298/70.726 | 0.148/6.258 |
| Soil queries and stamps | 0.086/0.146 | 0.086/0.148 | 0.275/0.409 | 0.134/0.217 |
| Soil collision updates | 0.000/24.216 | 0.000/6.065 | 0.000/70.428 | 0.000/6.114 |
| Jolt step | 0.428/0.945 | 0.454/2.021 | 0.512/1.549 | 0.486/1.938 |
| Ticks above 8.33 ms | 25.7% | 12.8% | 26.7% | 21.6% |
| Rendered frame interval | 17.357/24.761 | 14.842/19.656 | 46.628/66.083 | 22.873/25.986 |
| Viewport CPU | 1.460/2.296 | 1.644/2.627 | 3.073/4.105 | 2.986/4.152 |
| Viewport GPU | 3.943/6.845 | 4.408/7.334 | 5.558/6.888 | 5.514/8.036 |

| All-full control on revised build | 4 vehicles | 12 vehicles |
|---|---:|---:|
| total | 2.537/12.441 | 6.666/35.396 |
| tyres | 1.641/2.538 | 5.137/7.422 |
| soil | 0.117/8.302 | 0.339/24.494 |
| Jolt | 0.457/2.405 | 0.493/5.942 |
| Ticks above 8.33 ms | 25.1% | 31.0% |

### Interpretation

- Mud collision rebuilds accounted for most of the long ticks. Physics p95 fell 63% with four cars and 86% with twelve. Four-car median was flat. Jolt and GPU p95 rose in both cases. Viewport CPU p95 also rose. Shorter frame intervals came with lower simulation costs, with no demonstrated rendering speedup.
- Four vehicles used 3 full, 1 mid and 0 far, reducing rays per tick from 48 to 40. Twelve used 3 full, 5 mid and 4 far, reducing rays from 144 to 60. The full-detail controls on the revised build show that smaller tiles alone improved the long ticks but raised median cost. With all 12 at full detail, more ticks exceeded the 120 Hz budget than before.
- On the headless strip the last adaptive vehicle finished 1.5 cm farther along than its baseline counterpart. In the longer rendered run it finished about 11 cm short. The focus vehicle's final longitudinal position changed by less than 0.1 mm. Matching one pass does not establish identical handling.
- Absolute timing varied between sessions. Earlier baseline p95 was 14.13 and 49.76 ms for 4 and 12 vehicles. The tables use the final paired reruns throughout. Four-car timings varied more across windows. The large reduction in spikes held across all paired windows. Small changes in median time should be treated cautiously.
- The next performance question is how much Jolt spends maintaining the 54-shape compound on a dirty bed. A separate experiment could measure grouping updates per body and staggering collision work across active beds.

### Individual runs in order

Each pair is median/p95 in ms for the complete tick or rendered frame interval.

- reference-12  6.157/77.242 · 6.412/78.152 · 6.133/77.345 · 6.045/77.907 · 6.009/76.522
- reference-12r  46.641/67.040 · 46.689/65.028 · 46.014/65.715
- reference-4  2.353/26.578 · 2.308/32.608 · 2.200/26.603 · 2.256/26.444 · 2.288/26.699
- reference-4r  17.560/25.253 · 17.542/24.833 · 17.248/23.851
- final-12  3.502/10.731 · 3.684/11.268 · 4.014/12.133 · 3.373/10.283 · 3.615/11.265
- final-12f  6.503/34.085 · 6.447/32.117 · 6.526/34.577 · 7.021/37.020 · 7.168/36.461
- final-12r  22.986/26.015 · 22.706/25.483 · 22.873/27.049
- final-4  2.534/10.910 · 2.450/10.599 · 2.224/9.430 · 2.084/9.034 · 2.164/9.264
- final-4f  2.663/14.395 · 2.668/12.637 · 2.497/12.193 · 2.482/12.280 · 2.333/11.759
- final-4r  13.619/16.345 · 15.297/19.945 · 16.073/20.983

## What changed

Add one Node3D to the `driveon_player` group to enable distance tiers. Without a focus, vehicles keep full fidelity. Wheel state exposes `lod` as 0, 1 or 2. The lab marks its player automatically.

- Full through 45 m uses three contact rays per wheel and writes ruts. Mid uses one ray per wheel per tick. Beyond 120 m the far solver refreshes one wheel per tick on steady static surfaces. Cached support is reprojected each tick for up to three ticks. Missing, moving or unsuitable ground triggers fresh queries. Re-entry thresholds of 40 and 110 m limit switching.
- All tiers integrate suspension, tyre flex, rotation and forces every tick. Mid and far read existing soil and approximate compaction resistance. They leave no persistent ruts. Reduced ray coverage can miss small ledges. The resistance fit uses the lab gradient, with no independent validation on other soil types.
- Each bed shares its original 64 × 379 samples across 54 smaller collision tiles. Only changed tiles and their shared edges publish, at most 30 times per simulated second. Idle beds disable their own internal physics processing and texture polling. They still occupy memory and participate in collision and rendering.

## Reproduce locally

From PowerShell in the engine folder, run the following with a fresh label. The archived build and lab are local artifacts in `.driveon\step1\baseline`.

```powershell
$archive = "$pwd\.driveon\step1\baseline"
foreach ($case in '4','12','4r','12r') {
    & .\vehicle_lab\Profile.ps1 -Label rerunBefore -Cases $case -Editor "$archive\godot.windows.editor.x86_64.llvm.driveon.mono.exe" -Lab "$archive\vehicle_lab"
    & .\vehicle_lab\Profile.ps1 -Label rerunAfter -Cases $case
}
& .\vehicle_lab\Profile.ps1 -Label rerunAfter -Cases '4f','12f'
.\.driveon\venv\Scripts\python.exe vehicle_lab/profile_results.py rerunBefore rerunAfter
```

The profiler is opt-in via the `DRIVEON_PROFILE` output path. This is a single physics-thread capture with a 32,768 tick cap. The runner sets the variable only for the run. Raw samples and window boundaries are in `.driveon\profiles`, with labels `reference` and `final`. The suffix `r` denotes a rendered case and `f` forces all vehicles to full detail. Earlier `before` and `after` files are exploratory runs before fitting the distant resistance term.

Verification covered the vehicle, tyre, mud and LOD checks, including shared corner hits, idle texture sync and removing cached ground. The separate flat beds isolate the solver. They do not test vehicle collisions in traffic, a streaming world or a dense pack on one bed.
