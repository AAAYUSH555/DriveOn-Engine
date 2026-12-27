extends SceneTree
const Trail = preload("res://trail.gd")
var lab
var errors := 0
var bed: DriveOnMud3D

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors += 1

func cast_at(p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*6,p-Vector3.UP*2)
	var hit := bed.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.get("collider") != bed: return -999
	return hit.position.y

func ramp(x: float,z: float) -> Vector2:
	return Vector2(x*0.12+z*0.08,clampi(floori(x/2.0)+2,0,3))

func run():
	var test := DriveOnMud3D.new()
	root.add_child(test)
	bed = test
	test.configure_ground(ramp,Vector2i(4,4),-100.0)
	var profiles := test.get_materials()
	profiles.snow.dry_sink = 0.14
	test.set_materials(profiles)
	check(is_equal_approx(test.get_materials().snow.dry_sink,0.14),"custom surface property")
	var worst := 0.0
	for focus in [Vector3.ZERO, Vector3(3,0,-3), Vector3(6,0,-3),Vector3(-12,0,9)]:
		test.stream_ground(focus)
		for i in 3: await physics_frame
		for z in [-3.0,0.0,3.0]:
			for x in [-3.0,0.0,3.0]:
				for dx in [-0.002,0.0,0.002]:
					for dz in [-0.002,0.0,0.002]:
						var p: Vector3 = focus + Vector3(x+dx,0,z+dz)
						worst = maxf(worst,absf(cast_at(p)-ramp(p.x,p.z).x))
		print("window ",test.get_window_center()," [active,samples,published] ",test.get_stream_stats())
	check(worst<0.001,"324 Jolt seam rays incl. shared corners, max error %.6f m"%worst)
	test.stream_ground(Vector3.ZERO)
	var ids := {}
	var data := test.get_moisture_map()
	for i in range(3,data.size(),4): ids[data[i]] = true
	check(ids.size()==4,"four regions assigned")
	var rev := test.get_revision()
	test.advance_weather(0.2,false,0.0)
	var start := Time.get_ticks_usec()
	for i in 5000:
		test.stream_ground(Vector3.ZERO)
		test.advance_weather(0.2,false,0.0)
	print("idle us per stream+weather ",(Time.get_ticks_usec()-start)/5000.0)
	check(rev==test.get_revision(),"idle no collider updates")
	test.free()
	set_meta("lab_hill",true)
	lab = load("res://lab.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	bed = lab.mud
	var car: DriveOnVehicle3D = lab.car
	lab.set_physics_process(false)
	for t in 50: await physics_frame
	check(absf(cast_at(Vector3(18,0,-25))-2.45)<0.004,"2.45 m crest")
	var water := bed.soil_at(Vector3(18,0,-43.4)).y
	check(water>0.12 and bed.soil_at(Vector3(18,0,-25)).y==0,"isolated hollow %.1f mm"%(water*1000))
	car.set_drivetrain(360,lab.GEARS[2],lab.SPLITS[lab.drive])
	car.set_inputs(1,0,0,0)
	var moved := 0
	var peak := 0.0
	var rut := 0.0
	var preserved := 0.0
	var loss := 0
	var probe := Vector3(18.85,0,-35)
	var crest := 0.0
	for tick in 2400:
		await physics_frame
		var p := car.position
		crest = maxf(crest,p.y)
		var prev := bed.get_window_center()
		var d := bed.get_rut_depth(probe)
		var us := Time.get_ticks_usec()
		lab.mud.follow(p)
		var cost := Time.get_ticks_usec()-us
		if prev != bed.get_window_center():
			moved += 1
			peak = maxf(peak,cost*0.001)
			check(bed.get_stream_stats()==Vector3i(36,1344,3),"one strip recycled")
			if d>0 and absf(probe.z-bed.position.z-bed.get_window_center().z)<17:
				check(is_equal_approx(d,bed.get_rut_depth(probe)),"overlap rut retained")
				preserved = maxf(preserved,d)
		if p.z< -10 and p.z> -61:
			var n := 0
			for i in 4:
				var w := car.get_wheel_state(i)
				if w.contact:
					n += 1
					rut = maxf(rut,bed.get_rut_depth(w.contact_point))
			if n<2: loss += 1
		if p.z < -64: break
	print("exit ",car.position," peak y ",crest," contact loss ticks ",loss," peak shift ms ",peak)
	check(car.position.z < -62 and moved==6 and crest>3.0 and loss==0,"driven slope and hollow")
	check(rut>0.01 and preserved>0.001,"peak rut %.2f mm retained %.2f mm"%[rut*1000,preserved*1000])
	# Compare deformed collision at exact lattice vertices on both sides of
	# shared boundaries after the rig has gone through all six stream events.
	var seam_error := 0.0
	var cut := 0.0
	for z in [-3.0,-6.0,-9.0,-12.0,-15.0]:
		for i in range(18,46):
			var x := i/7.0-4.5
			var point := Vector3(18+x,0,-35+z)
			var depth := bed.get_rut_depth(point)
			if depth<0.001: continue
			cut = maxf(cut,depth)
			var expected := Trail.sample(x,z).x-depth
			seam_error = maxf(seam_error,absf(cast_at(point)-expected))
	check(cut>0.01 and seam_error<0.001,"Jolt across deformed seams, deepest %.1f mm, error %.4f mm"%[cut*1000,seam_error*1000])
	print("GROUND_DONE failures=",errors)
	quit(1 if errors else 0)
