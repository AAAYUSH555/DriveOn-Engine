extends SceneTree
# Run in this project root with --headless --fixed-fps 120 --script res://verify.gd.
# Deliberately independent of the Vehicle Lab and its assets.

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", description)

func verify_saved_setup() -> void:
	var original := DriveOnVehicle3D.new()
	var names := ["front_left_", "front_right_", "rear_left_", "rear_right_"]
	var settings := {"peak_torque_nm": 492.0, "gear_reduction": -11.0, "front_torque_share": 0.38}
	for i in 4:
		var prefix: String = names[i]
		settings[prefix+"wheel_mount"] = Vector3(-0.88 if i%2==0 else 0.88,0.15,-1.52 if i<2 else 1.43)
		settings[prefix+"wheel_radius"] = 0.45+i*0.02
		settings[prefix+"wheel_inertia"] = 2.8+i*0.2
		settings[prefix+"travel_fraction"] = 0.55+i*0.05
		settings[prefix+"rest_length"] = 0.6+i*0.04
		settings[prefix+"spring_rate"] = 32000.0+i*500
		settings[prefix+"damper_rate"] = 3800.0+i*100
		settings[prefix+"tyre_pressure"] = 22.0+i
	for key in settings: original.set(key,settings[key])
	var scene := PackedScene.new()
	var path := "user://core-check-%d.tscn"%OS.get_process_id()
	if scene.pack(original)!=OK or ResourceSaver.save(scene,path)!=OK:
		original.free()
		check(false,"write scene")
		return
	original.free()
	var saved := ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if not saved:
		check(false,"reload scene")
		return
	var copy := saved.instantiate() as DriveOnVehicle3D
	var matched := 0
	for key in settings:
		if is_same_setting(copy.get(key),settings[key]): matched += 1
		else: print("Mismatch ",key," ",copy.get(key)," expected ",settings[key])
	check(matched==35,"%d/35 tuning fields survived disk reload"%matched)
	for i in 4:
		var hub: Vector3 = settings[names[i]+"wheel_mount"]-Vector3.UP*settings[names[i]+"rest_length"]
		check(copy.get_wheel_pose(i).origin.is_equal_approx(hub) and copy.get_wheel_state(i).pressure_psi==22+i,
				"solver reads mount, rest length and pressure on wheel %d"%i)
	copy.free()

func is_same_setting(a: Variant, b: Variant) -> bool:
	if typeof(a)!=typeof(b): return false
	if b is Vector3: return a.is_equal_approx(b)
	return is_equal_approx(a,b)

func run() -> void:
	var floor_body := DriveOnMud3D.new()
	var heights := PackedFloat32Array()
	var soil := PackedByteArray()
	heights.resize(33*33)
	soil.resize(33*33)
	floor_body.configure_ground_lut(heights,soil,Vector2i(33,33),Vector2(32,32),Vector2i(5,5),-10)
	root.add_child(floor_body)
	floor_body.set_soil_preset(0)
	var before := floor_body.soil_at(Vector3.ZERO).x
	for i in 24: floor_body.advance_weather(0.2,true,0)
	check(floor_body.soil_at(Vector3.ZERO).x>before,"rain increases local moisture")

	# Start the traction pass on firm soil. Saturated mud can bog a stock rig.
	floor_body.set_soil_preset(0)
	var car := DriveOnVehicle3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.42,0.52,3.5)
	var shape := CollisionShape3D.new()
	shape.shape = box
	car.add_child(shape)
	shape.owner = car
	car.position = Vector3(0,0.93,3)
	car.set_tyre_pressure(0,22)
	var scene := PackedScene.new()
	check(scene.pack(car)==OK,"pack vehicle")
	car.free()
	car = scene.instantiate() as DriveOnVehicle3D
	check(car.get_wheel_state(0).pressure_psi==22 and car.get_wheel_state(1).pressure_psi==34,
			"packed pressure stays at 22 PSI on front left only")
	verify_saved_setup()

	root.add_child(car)
	for i in 160: await physics_frame
	var count := 0
	for i in 4:
		if car.get_wheel_state(i).load_n>0: count += 1
	check(count==4,"four loaded wheels")
	car.set_inputs(0.54,0,0,0)
	var start := car.position
	for i in 240:
		await physics_frame
		floor_body.stream_ground(car.position)
		if start.z-car.position.z>5: break
	check(start.z-car.position.z>1.5,"drove %.2f m"%(start.z-car.position.z))
	car.freeze = true
	await physics_frame
	var bed := floor_body.get_heights()
	var cut := 0.0
	for height in bed: cut = maxf(cut,-height)
	check(cut>0.001,"tyre cut %.2f mm"%(cut*1000))
	var center := floor_body.get_window_center()
	floor_body.stream_ground(Vector3(70,0,70))
	floor_body.stream_ground(center)
	check(floor_body.get_heights()==bed,"tracks survive eviction")

	# Test a uniform current away from the ground. No water mesh or contact.
	car.reset_wheels()
	car.position = Vector3(0,20,0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.set_water_body(23,Vector3(2,0,0))
	car.freeze = false
	car.sleeping = false
	for i in 48: await physics_frame
	check(not car.get_wheel_state(0).contact and car.get_water_lift()>0 and car.linear_velocity.x>0.1,
			"unsupported rig lift %.0f N, drift %.2f m/s"%[car.get_water_lift(),car.linear_velocity.x])
	print("CORE_CHECK failures=",failures)
	quit(1 if failures else 0)
