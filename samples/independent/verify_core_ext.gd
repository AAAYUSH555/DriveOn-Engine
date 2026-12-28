extends SceneTree
# Extended verification for #16 (diff locks, low-range, hull displacement),
# DriveOnGroundConfig, DriveOnWaterField (with world_transform), and persistence.

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", msg)

func run() -> void:
	# 1. Scene persistence for new #16 properties + DriveOnWaterField resource
	var wf := DriveOnWaterField.new()
	wf.grid_size = Vector2i(3, 3)
	wf.world_size = Vector2(20, 20)
	var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(12, 5, -8))
	wf.world_transform = xf
	var ws := PackedVector4Array()
	ws.resize(9)
	for i in 9:
		ws[i] = Vector4(2.0, 1.5, 0.0, 3.0) # +X local current = -Z world after +90 deg yaw
	wf.samples = ws
	check(wf.is_complete(), "DriveOnWaterField is_complete")
	var sw := wf.sample_water(Vector3(12, 6, -8))
	check(absf(sw.y - 6.5) < 0.01 and absf(sw.z + 2.0) < 0.01 and absf(sw.x) < 0.01,
			"DriveOnWaterField yaw+translation transformed sample=" + str(sw))

	var car := DriveOnVehicle3D.new()
	car.front_diff_locked = true
	car.rear_diff_locked = true
	car.center_diff_locked = true
	car.low_range_enabled = true
	car.low_range_multiplier = 3.15
	car.hull_displacement_m3 = 1.65
	car.water_resource = wf
	var packed := PackedScene.new()
	var p_path := "user://ext-core-%d.tscn" % OS.get_process_id()
	check(packed.pack(car) == OK and ResourceSaver.save(packed, p_path) == OK, "pack & save extended vehicle")
	car.free()
	var loaded := (ResourceLoader.load(p_path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene).instantiate() as DriveOnVehicle3D
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p_path))
	check(loaded.front_diff_locked and loaded.rear_diff_locked and loaded.center_diff_locked, "diff locks persisted")
	check(loaded.low_range_enabled and is_equal_approx(loaded.low_range_multiplier, 3.15), "low-range persisted")
	check(is_equal_approx(loaded.hull_displacement_m3, 1.65), "hull_displacement_m3 persisted")
	check(loaded.water_resource != null and loaded.water_resource.is_complete(), "water_resource persisted")
	loaded.free()

	# 2. DriveOnGroundConfig resource with translation & yaw driving DriveOnMud3D
	var gc := DriveOnGroundConfig.new()
	gc.grid_size = Vector2i(17, 17)
	gc.world_size = Vector2(16, 16)
	gc.active_chunks = Vector2i(3, 3)
	gc.pool_level = -10.0
	gc.world_transform = Transform3D(Basis(Vector3.UP, 0.25), Vector3(4, 0, -3))
	var hs := PackedFloat32Array(); hs.resize(17 * 17)
	var ms := PackedByteArray(); ms.resize(17 * 17)
	gc.heights = hs
	gc.materials = ms
	var mud := DriveOnMud3D.new()
	mud.ground_config = gc
	root.add_child(mud)
	await physics_frame
	check(mud.global_position.is_equal_approx(Vector3(4, 0, -3)), "DriveOnMud3D adopted ground_config transform")
	mud.queue_free()
	await physics_frame

	# 3. Split-mu diff lock physics check (open vs locked axle)
	var floor_l := StaticBody3D.new()
	var c1 := CollisionShape3D.new()
	var b1 := BoxShape3D.new(); b1.size = Vector3(4, 1, 40)
	c1.shape = b1; floor_l.add_child(c1)
	floor_l.position = Vector3(-2.0, -0.5, 0)
	floor_l.set_meta("tyre_grip", 0.04) # ice under left wheels
	root.add_child(floor_l)

	var floor_r := StaticBody3D.new()
	var c2 := CollisionShape3D.new()
	var b2 := BoxShape3D.new(); b2.size = Vector3(4, 1, 40)
	c2.shape = b2; floor_r.add_child(c2)
	floor_r.position = Vector3(2.0, -0.5, 0)
	floor_r.set_meta("tyre_grip", 0.95) # dry grip under right wheels
	root.add_child(floor_r)

	var speeds_open := await _split_mu_pass(false)
	var speeds_lock := await _split_mu_pass(true)
	print("SPLIT_MU open_diff_omega=[%.2f, %.2f] locked=[%.2f, %.2f]" % [speeds_open.x, speeds_open.y, speeds_lock.x, speeds_lock.y])
	check(absf(speeds_open.x - speeds_open.y) > 2.0, "open axle allows left wheelspin vs right")
	check(absf(speeds_lock.x - speeds_lock.y) < 0.05, "locked spools equalize left/right wheel speed")

	# 4. Hull displacement buoyancy scaling check
	var lift_small := await _buoy_pass(0.0)
	var lift_big := await _buoy_pass(1.6)
	print("BUOY_LIFT hull_0=%.0fN hull_1.6=%.0fN" % [lift_small, lift_big])
	check(lift_big > lift_small + 8000.0, "hull_displacement_m3 scales buoyancy lift cleanly")

	# 5. Low-range multiplier check (verify exact torque multiplier BEFORE rev limiter!)
	var lo_hi := await _range_pass(false)
	var lo_lo := await _range_pass(true)
	print("LOW_RANGE high_torque=%.1fNm low_torque=%.1fNm ratio=%.2fx" % [lo_hi, lo_lo, lo_lo / maxf(lo_hi, 0.001)])
	check(lo_lo > lo_hi * 2.5, "low-range transfer case multiplies wheel torque (~2.72x)")

	print("CORE_EXT_DONE failures=", failures)
	quit(1 if failures else 0)

func _make_rig() -> DriveOnVehicle3D:
	var c := DriveOnVehicle3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(1.42, 0.52, 3.5)
	col.shape = box; c.add_child(col)
	c.position = Vector3(0, 0.92, 0)
	root.add_child(c)
	return c

func _split_mu_pass(locked: bool) -> Vector2:
	var c := _make_rig()
	c.front_diff_locked = locked
	c.rear_diff_locked = locked
	c.center_diff_locked = locked
	for i in 100: await physics_frame
	c.set_inputs(0.75, 0, 0, 0)
	for i in 100: await physics_frame
	var w0: float = c.get_wheel_state(0).speed_rad_s
	var w1: float = c.get_wheel_state(1).speed_rad_s
	c.queue_free()
	await physics_frame
	return Vector2(w0, w1)

func _buoy_pass(vol: float) -> float:
	var c := _make_rig()
	c.position = Vector3(0, 20, 0)
	c.hull_displacement_m3 = vol
	c.set_water_body(23.0, Vector3.ZERO)
	for i in 10: await physics_frame
	var lift := c.get_water_lift()
	c.queue_free()
	await physics_frame
	return lift

func _range_pass(low: bool) -> float:
	var c := _make_rig()
	c.low_range_enabled = low
	c.low_range_multiplier = 2.72
	for i in 100: await physics_frame
	c.set_inputs(0.35, 0, 0, 0)
	for i in 6: await physics_frame
	var tq: float = c.get_wheel_state(0).drive_nm
	c.queue_free()
	await physics_frame
	return tq
