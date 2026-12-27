extends SceneTree

const Rig = preload("res://rig.gd")
var errors := 0
var bed: DriveOnMud3D
var world: Node3D

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, what: String, data: Variant) -> void:
	errors += 0 if ok else 1
	print("PASS " if ok else "FAIL ",what," ",data)

func probe(x: float,z: float) -> float:
	var space := bed.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x,1,z),Vector3(x,-1,z))
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit.collider != bed:
		return -1.0
	return -hit.position.y

func run() -> void:
	world = Node3D.new()
	root.add_child(world)
	bed = DriveOnMud3D.new()
	world.add_child(bed)
	for i in 10: await physics_frame
	expect(absf(probe(0.83,0)) < 0.002 and bed.get_revision() == 0,"undisturbed Jolt floor",probe(0.83,0))
	var air := Rig.vehicle(world,Vector3(0,6,0))
	air.set_inputs(1,0,0,0)
	for i in 60: await physics_frame
	expect(bed.get_revision() == 0, "spinning in air leaves no marks",bed.get_revision())
	air.queue_free()
	var previous := 0.0
	for run_id in 2:
		var car := Rig.vehicle(world,Vector3(0,0.78,21))
		car.linear_velocity = Vector3(0,0,-5)
		car.set_inputs(0.5,0,0,0)
		var lowest := 2.0
		var distance := 0.0
		for tick in 1300:
			await physics_frame
			if absf(car.position.z) < 8:
				lowest = minf(lowest,car.to_global(car.get_wheel_pose(0).origin).y)
			distance = 21-car.position.z
			if car.position.z < -17: break
		expect(distance > 37,"traverse %d" % (run_id+1),[distance,car.position.x])
		expect(lowest < 0.393,"hub follows soil",lowest)
		car.queue_free()
		for i in 10: await physics_frame
		var sum := 0.0
		var mismatch := 0.0
		for i in 61:
			var z := -12+i*0.4
			var depth := probe(0.83,z)
			sum += depth
			mismatch = maxf(mismatch, absf(depth-bed.get_rut_depth(Vector3(0.83,0,z))))
		var mean := sum / 61
		expect(mean > previous+0.002,"mean physical track %d" % (run_id+1),mean)
		previous = mean
		expect(mismatch < 0.016,"ray vs soil including tile seams",mismatch)
		expect(absf(probe(0,0)) < 0.002 and Array(bed.get_heights()).max()>0.002,"centre intact and berm raised", [probe(0,0),Array(bed.get_heights()).max()])
	var stopped := bed.get_revision()
	for i in 40: await physics_frame
	expect(stopped == bed.get_revision(),"idle tiles stop rebuilding",stopped)
	bed.reset_soil()
	for i in 8: await physics_frame
	expect(absf(probe(0.83,0)) < 0.002,"reset collider",probe(0.83,0))
	var light := Rig.vehicle(world,Vector3(2.4,0.85,0))
	light.mass = 1100
	light.set_inputs(0,1,0,0)
	var parked := Rig.vehicle(world,Vector3(0,0.75,0))
	parked.set_inputs(0,1,0,0)
	for i in 360: await physics_frame
	var sink := bed.get_rut_depth(Vector3(0.83,0,-1.39))
	var light_sink := bed.get_rut_depth(Vector3(3.23,0,-1.39))
	expect(sink > light_sink + 0.005, "load sensitive sink (1800 vs 1100 kg)",[sink,light_sink])
	expect(sink > 0.02 and sink < 0.1,"parked load settles", [sink,parked.position.y])
	for i in 210: await physics_frame
	expect(absf(bed.get_rut_depth(Vector3(0.83,0,-1.39))-sink) < 0.005,"stationary sink bounded",bed.get_rut_depth(Vector3(0.83,0,-1.39)))
	print("MUD_CHECK_DONE failures=", errors)
	quit(1 if errors else 0)
