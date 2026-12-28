# Tropical Valley recovery

Run `Play-Tropical-Valley.cmd` from the DriveOn Engine directory with a current DriveOn editor build. The prototype uses the native DriveOn vehicle and ground modules.

## Cross the river

Press **8** to reset the 4×4 facing the river below the western ridge. Drive straight across with **W**. **R** returns to the normal start. You can also reach the crossing on the sandy descent after the ridge. The smaller creek drains into the lagoon farther north.

The HUD shows maximum tyre immersion, current speed at the submerged wheels and total upward force. Shallow water leaves grip on the bed. Deeper water unloads the suspension. The open-cage crawler displaces less than its own weight even when fully submerged.

The terrain, water mesh and current grid use the same survey points. Channel width, depth, fall and distance from the bank set the steady current. Wheel and chassis forces are calculated independently at eight locations. This approximates displaced volume and drag. It does not simulate flood routing, dynamically changing river levels, individual vortices around rocks or water entering a cabin. Mud puddles keep their own flow model.

Use `check_rivers.gd` with the headless flags below for the channel, crossing and submerged force checks.

## Try a recovery

Follow the trail to the inland mud hollow, around X 18, Z -30. Use **6** for saturated soil. Stop with the nose or tail pointing toward a substantial boulder or palm. Keep an unobstructed path to the anchor.

- **J** connects the best visible anchor within 23 m. Press again to disconnect. Attachment requires a speed below 3 m/s and favours the front.
- Hold **K** to reel in. The line slows under load and stalls at 24.5 kN. Releasing K holds the drum.
- Hold **U** to pay out. A slack line exerts zero force. Watch the line length and kN reading at the bottom left.
- An obstructed line, excessive distance or tension above 36.5 kN releases the line. **R** resets the vehicle and releases the line.

## Ground and vegetation

- The active window retains seven collision samples per metre. Rendering uses full density under the vehicle and at the outer seam, with a lower density band in between. Sample prefetch runs on a worker. Collision publication, archive changes and exceptional jumps still run on the physics thread.
- **G** toggles rain. Sustained rain transfers loose berm material downhill into lower neighbours. **F** accelerates drying. **7** bakes the current tracks. Weather affects loaded tiles. Off-window tracks are restored as they were when unloaded.
- Rocks and the lower portions of palm trunks use fixed convex collision shapes. The recovery line is a straight spring and damper with a two-segment visual sag approximation. It cannot wrap around objects.
- Tyre contact bends grass. A loaded tyre rolling directly over a fern crushes its fronds for this session. Plants use a per-root visual response and do not apply chassis forces. **F5** and **F9** save and reload soil tracks only.

For headless checks run the custom editor with `--path vehicle_lab --headless --fixed-fps 120 --script res://check_recovery.gd`. The same flags work with `check_stream.gd`, `check_detail.gd`, `check_erosion.gd` and `check_valley.gd`.
