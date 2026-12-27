# Vehicle Lab • Rain, ruts and drying

Start Play-Vehicle-Lab.cmd and press 4. Drive down the bed with W, then press 4 again to return to the start without erasing tracks. Press P to inspect a deep rut. G starts or stops rainfall. F stops rain and toggles 12× sun time. Keys 5, 6 and 7 set dry, saturated with continuing rain and baked conditions respectively. Backspace restores the bed. The dry preset holds at 18% until weather resumes. Changes last for the session only.

## Controlled tests

The native moisture, ponded depth and crust arrays use the 64 × 379 soil grid. Weather advances at 5 Hz. Each active tile owns its shared boundary samples once. Changed moisture uploads use a single RG8 map of 48,512 bytes. Weather alone never republishes terrain collision. Wheels still use the height field and read a local water-dependent grip and drag response.

The same 1,800 kg rig coasted into each pass at 10 m/s. Mean friction is the solver coefficient at loaded wheel contacts between z = 18 and 10 m. At z = 9 m the script sets forward speed to 9 m/s (32.4 km/h) before braking to below 0.10 m/s. Depth is the mean of 42 points along both tracks, sampled before the braking zone. Rain stayed on for five seconds after the wet pass. The third pass reused that track after solar drying.

| Soil | Initial → final rut (mm) | Mean grip | Brake distance (m) | Pooled water (mm) |
|---|---:|---:|---:|---:|
| Dry | 0 → 22.28 | 0.5821 | 6.823 | 0 |
| Rain soaked | 0 → 77.02 | 0.3760 | 7.785 | 64.00 |
| Hardened wet track | 77.02 → 77.02 | 0.6492 | 6.621 | 0 |

The checks in check_weather.gd passed, including Jolt ray contact, identical height samples through drying, flat-soil drainage, rewetting and reset. Vehicle, tyre, mud and LOD regression checks also passed. The separate screenshot sequence followed a single 35 mm rut from 18% moisture through 30.9 mm of ponding to a dry 4% moisture crust. The entire height array was unchanged during the sequence.

## Intel UHD • Vulkan Mobile, 1280 × 720

One warmup followed by three uncapped runs per case, identical chase view and throttle from spawn through the ford to z = −105 m. Screenshots were captured separately. FPS uses post-draw wall times. GPU time uses the root viewport timer. The rain case starts with G at launch. Means weight each run equally.

| Case | FPS runs | Mean FPS | GPU runs (ms) | Mean GPU (ms) |
|---|---|---:|---|---:|
| Archived Step 3 | 127.2, 112.6, 124.6 | 121.5 | 6.08, 6.57, 5.95 | 6.20 |
| Step 4 dry | 134.3, 139.0, 130.2 | 134.5 | 5.81, 5.74, 6.15 | 5.90 |
| Step 4 rain | 130.5, 115.6, 123.9 | 123.4 | 6.23, 7.49, 6.49 | 6.73 |

The archived bed used a moisture gradient, so the baseline differs in soil resistance. Run variation and different soil states prevent attributing the apparent dry gain to an engine speedup. Rain added 0.83 ms GPU time compared with dry. Android was not tested.

The idle test in profile_weather.gd measured CPU elapsed time around the soil step and texture submission on one empty bed, with 320 measured updates per state. It excludes rendering, rain particles and HUD work.

| State | Median / p95 per update (ms) | Mean per 120 Hz tick (ms) |
|---|---:|---:|
| Wetting | 0.532 / 0.816 | 0.0235 |
| Drying | 0.623 / 0.842 | 0.0271 |
| Settled | 0.006 / 0.010 | 0.00028 |

No idle collision revisions occurred. Costs are concentrated every 24 physics ticks. The model limits local storage to 64 mm below the original grade, with no sideways flow or catchment simulation. Reflections sample the sky. The solver uses simplified coefficients and accelerated lab times. Visual edges follow the coarse grid and straight passes can look unusually regular.

Raw CSVs, screenshots, the archived lab and executable are in .driveon/step4. The capture script there uses LAB_CAPTURE as an output prefix, with user arguments pics, wet or bench.
