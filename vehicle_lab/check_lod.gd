extends SceneTree

const Rig = preload("res://rig.gd")
var errors := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	errors += 0 if ok else 1
	print("PASS " if ok else "FAIL ", label)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var bed := preload("res://mud.gd").new()
	world.add_child(bed)
	var focus := Node3D.new()
	world.add_child(focus)
	focus.add_to_group("driveon_player")
	focus.position.x = 150
	var car := Rig.vehicle(world, Vector3(0.67, 0.8, 6))
	car.can_sleep = false
	car.set_inputs(0, 1, 0, 0)
	for i in 120: await physics_frame
	for pair in [[150,2], [115,2], [105,1], [42,1], [39,0], [43,0], [49,1], [125,2]]:
		focus.position.x = car.position.x + pair[0]
		for i in 12: await physics_frame
		var state := car.get_wheel_state(1)
		check(state.lod == pair[1] and state.contact and state.load_n > 0, "support at %s m tier %s" % pair)
		if pair[0] == 42:
			check(bed.get_revision() == 0 and not bed.is_physics_processing_internal(), "read-only distant soil")
	for i in 8: await physics_frame
	check(bed.get_revision() > 0 and not bed.is_physics_processing_internal(), "full tier writes then sleeps")
	focus.remove_from_group("driveon_player")
	car.linear_velocity.z = -4
	car.set_inputs(0.3,0,0,0)
	for i in 210: await physics_frame
	check(car.get_wheel_state(0).lod == 0, "no focus defaults to full")
	car.queue_free()
	for i in 8: await physics_frame
	check(bed.last_revision == bed.get_revision() and not bed.is_processing(), "visual sync without idle polling")
	var mismatch := 0.0
	var depth := 0.0
	for x in [1.49,1.5,1.51]:
		for z in [2.99,3.0,3.01]:
			var query := PhysicsRayQueryParameters3D.create(Vector3(x,1,z),Vector3(x,-1,z))
			var hit := bed.get_world_3d().direct_space_state.intersect_ray(query)
			if hit.is_empty():
				mismatch = 1.0
				continue
			depth = maxf(depth, -hit.position.y)
			mismatch = maxf(mismatch, absf(hit.position.y + bed.get_rut_depth(Vector3(x,0,z))))
	check(depth > 0.002 and mismatch < 0.016, "shared corner depth %s error %s" % [depth,mismatch])
	focus.add_to_group("driveon_player")
	var other := Rig.vehicle(world,Vector3(0,0.8,-15))
	other.can_sleep = false
	for i in 45: await physics_frame
	check(other.get_wheel_state(0).contact, "distant car grounded")
	bed.queue_free()
	for i in 2: await physics_frame
	check(not other.get_wheel_state(0).contact, "removed ground invalidates cached support")
	quit(1 if errors else 0)
