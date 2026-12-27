# Vehicle Lab • Water exchange and wheel feedback

This pass stays inside the DriveOn Engine fork. All measurements below are from the separate Vehicle Lab.

## What to try

Start Play-Vehicle-Lab.cmd and select lane 4. Carve a track in dry soil first. Press 6 to saturate it, steer across the tracks and use P to look closely. G stops or resumes rain. F starts accelerated drying. Key 7 immediately bakes existing ruts. Backspace restores the bed. The test rig can bury itself if held at full throttle from rest in saturated soil. Enter the ford with some momentum.

## Method

The native soil update runs at 5 Hz. Each active patch checks adjacent cells, including faces on tile boundaries. Flow uses the signed difference in bed elevation plus standing water. Each transfer is bounded by available water and by the head difference. Moving water wakes both patches. Weather and transferred water use the same grid that supplies wheel drag and the rendered surface.

In check_flow.gd a dry longitudinal pass is filled, then a second vehicle pass cuts two perpendicular furrows. Rain and evaporation are held at zero during the isolated redistribution experiment. Heights were unchanged. The figures below are local probes with the largest losses near the original channels and largest gains in the central cross-channel, not averages. Water can arrive from multiple neighbours.

| Probe | Bed relative to grade | Initial depth | Settled depth |
|---|---:|---:|---:|
| Upper (18.786, −33.857) | −25.04 mm | 24.04 mm | 0.00 mm |
| Lower (18.214, −34.143) | −99.25 mm | 0.00 mm | 63.51 mm |

The equal-area grid total changed from 215.498310 to 215.498310 L when rounded to six decimals. This is a sum over the 9 × 54 m grid, independent of rendering. The last tile slept after 4,940 accelerated solver updates, equivalent to 988 s at 5 Hz. This is the long tail of small transfers. The endpoint screenshot is a time advance, not an instantaneous result.

## Contact checks

The native tyre solver exposes contact direction, rolling speed, slip, immersion, soil moisture and mud load. The wheel's pre-traction rim speed equals patch speed plus signed slip. The test uses 180 physics ticks per throttle step, on a fresh wet bed each time. Counts are launches, not the number visible in any one frame. The tyre-coating scalar persists across vehicle repositioning.

| Condition | Mean absolute slip | Mud launches |
|---|---:|---:|
| Dry, stationary or coasting at 0.52 m/s | — | 0 |
| Wet, 32% throttle | 0.32 m/s | 0 |
| Wet, 65% throttle | 9.73 m/s | 516 |
| Wet, 100% throttle | 14.84 m/s | 853 |

The rendered run measured 533 rain strikes on puddles. Coating dropped from 87.1% to 4.6% across the ford. The live run counted 643 wheel-water launches through the approach, 352 forward launches during the brake window and zero over the subsequent stopped sample. These are simulation counters. The brake check verifies forward velocity during braking, without a matched unbraked control. Counts can vary by a few ticks with capture timing.

The controlled wash starts with a reposition to the dry ford approach at 12 m/s after the wheelspin test. The same wheels then drive through the water. Performance runs instead drive through the lab continuously. The earlier moisture, braking, hardening and Jolt checks also passed.

## Performance

Three passes per case after one warm-up. Each pass uses the same start, W input and finish at z = −105 m, with no screenshot readbacks. FPS uses elapsed draw intervals. GPU ms uses the viewport timer. Arithmetic means across runs are shown. Archive logs are refDry and refRain, final logs are finalDry and rain. The final dry run was repeated separately after refining splash geometry. System load and clock rates were uncontrolled. The timings measure the full route, not a sustained bogged-down wheelspin stress test.

| Case | FPS per run | Mean FPS | GPU ms per run | Mean GPU ms |
|---|---|---:|---|---:|
| Before dry | 111.38, 109.51, 95.78 | 105.56 | 6.34, 6.10, 6.53 | 6.32 |
| After dry | 92.08, 98.49, 94.18 | 94.92 | 6.93, 6.49, 6.79 | 6.74 |
| Before rain | 109.11, 102.21, 101.44 | 104.26 | 6.21, 6.54, 6.60 | 6.45 |
| After rain | 105.10, 107.14, 99.85 | 104.03 | 6.57, 6.34, 6.74 | 6.55 |

The empty-bed idle test recorded no collision updates. Median CPU time per 5 Hz call including texture submission was 0.792 ms during wetting, 0.905 ms during drying and 0.012 ms once settled. Rain drawing, moving water and wheel rendering are outside this microbenchmark.

## Limits

- The 1/7 m cells exchange with four neighbours in scan order. This is a damped height relaxation with a 0.12 mm threshold, no fluid momentum, and no flow through elevated ground. It can have directional bias. Rain supplies local water up to 64 mm below grade, with deeper collection possible from neighbours. Drying, infiltration and shear coefficients are tuned lab values.
- The renderer uploads an RGBA8 wetness, depth and crust map when it changes. Water is quantized to about 0.78 mm visually. The tyre samples its nearest cell, while rut depth is triangle-interpolated. Very thin edges can differ slightly. Edge shading, clay cracks and sky reflections are visual only. Cracks do not break the collider.
- Coating is one scalar per tyre modulated by a tread-space texture. It does not add vehicle mass or change tyre grip separately. The native solver already applies soil grip, rut resistance and puddle drag. Spray thresholds, ejection angles and droplet sizes are empirical. The lab vehicle and wind are the only tested configuration.
- The two GPU pools hold 704 drops or clods and 192 expanding spray sheets. They reuse the oldest slots. Flight uses gravity and linear drag with sampled ground or a fixed ford height and a 1.65 s lifetime. Sheets are camera-facing parcels, not connected liquid surfaces. Fragments do not collide with the car or redeposit mass. There is no secondary splash simulation. Small clods can still look faceted.
- Rain uses a repeating distribution in a camera-local volume with constant terminal fall speed and horizontal wind. Camera velocity, including vehicle motion in chase view, sets streak direction. The same trajectories produce impacts over ponded mud. Only eight recent ripple impulses are shaded. Rain does not account for roof occlusion. The lagoon retains its existing ambient waves.
- Measurements are uncapped Windows development-editor runs on Intel UHD, Vulkan Mobile, 1280 × 720. Android and full-game performance remain unknown. The lab has no C# game assembly. Verbose startup logged a missing project assembly and a Vulkan layer warning. The first Vulkan launch timed out. Subsequent rendered passes and gameplay checks completed.

The archived build, original lab, logs, captures and raw frame CSVs are under .driveon/flow. Run the new editor with --path vehicle_lab --headless --fixed-fps 120 --script res://check_flow.gd for the automated checks. For images, set LAB_CAPTURE to an absolute file prefix and run windowed with --fixed-fps 60 --script res://check_flow.gd -- pics.
