extends SceneTree
# Run in this project root with --headless --fixed-fps 120 --script res://verify.gd.
# Deliberately independent of the Vehicle Lab and its assets.

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", description)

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
	var copy := scene.instantiate() as DriveOnVehicle3D
	print("Pressure after scene round-trip: ", copy.get_wheel_state(0).pressure_psi, " PSI (configured 22)")
	copy.free()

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
