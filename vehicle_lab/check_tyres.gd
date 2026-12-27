extends SceneTree
const Rig = preload("res://rig.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String, values: Variant) -> void:
	print("PASS " if ok else "FAIL ",label," ",values)
	if not ok: failures += 1

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Rig.block(world,Vector3(0,-0.5,0),Vector3(46,1,20))
	var cars: Array[DriveOnVehicle3D] = []
	for i in 3:
		var car := Rig.vehicle(world,Vector3(i*6,0.86,0))
		if i==2: car.mass = 2400
		for k in 4: car.set_tyre_pressure(k,14 if i==0 else 36)
		cars.append(car)
	var split := Rig.vehicle(world,Vector3(-10,0.86,0))
	split.set_tyre_pressure(0,12)
	split.set_tyre_pressure(1,50)
	var air := Rig.vehicle(world,Vector3(-16,6,0))
	for i in 40: await physics_frame
	check(air.get_wheel_state(0).deflection_m == 0 and air.get_wheel_state(0).patch_length_m == 0,"unloaded",air.get_wheel_state(0).deflection_m)
	for i in 350: await physics_frame
	var low := cars[0].get_wheel_state(0)
	var road := cars[1].get_wheel_state(0)
	var heavy := cars[2].get_wheel_state(0)
	check(low.deflection_m > road.deflection_m and low.patch_length_m > road.patch_length_m,"14 vs 36 psi flex/length",[low.deflection_m,road.deflection_m,low.patch_length_m,road.patch_length_m])
	check(heavy.deflection_m > road.deflection_m and heavy.loaded_radius_m < road.loaded_radius_m,"heavy tyre flex",heavy.deflection_m)
	check(split.get_wheel_state(0).deflection_m > split.get_wheel_state(1).deflection_m,"per wheel",[split.get_wheel_state(0).deflection_m,split.get_wheel_state(1).deflection_m])
	for car in cars:
		var s := car.get_wheel_state(0)
		var hub := car.to_global(car.get_wheel_pose(0).origin)
		check(absf(hub.y-s.loaded_radius_m)<0.002 and absf(s.load_n-car.mass*9.8/4)<25,"ground and static load",[hub.y,s.load_n])
	var depths := []
	for i in 2:
		var bed := DriveOnMud3D.new()
		bed.position.x = 40
		world.add_child(bed)
		var truck := Rig.vehicle(world,Vector3(40,0.8,21))
		for k in 4: truck.set_tyre_pressure(k,14 if i==0 else 36)
		truck.linear_velocity = Vector3(0,0,-5)
		truck.set_inputs(0.55,0,0,0)
		for t in 1200:
			await physics_frame
			if truck.position.z < -16: break
		check(truck.position.z < -16,"crossing",truck.position)
		truck.queue_free()
		for t in 10: await physics_frame
		var mean := 0.0
		for k in 41:
			# Measure both troughs across the width, allowing for lateral drift.
			for side in [-1,1]:
				var deepest := 0.0
				for j in 19:
					var x: float = 40.0 + side * (0.38 + j*0.05)
					deepest = maxf(deepest,bed.get_rut_depth(Vector3(x,0,-10+k*0.5)))
				mean += 0.5*deepest
		depths.append(mean/41)
		bed.queue_free()
		await physics_frame
	check(depths[0] < depths[1],"rut depth 14 vs 36 PSI",depths)
	print("TYRE_CHECK_DONE failures=",failures)
	quit(1 if failures else 0)
