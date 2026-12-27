extends SceneTree
const Rig = preload("res://rig.gd")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func run():
	var world := Node3D.new()
	root.add_child(world)
	var bed := DriveOnMud3D.new()
	world.add_child(bed)
	bed.configure_ground(func(x,z): return Vector2(0.025*x + 0.006*z,0),Vector2i(5,7),-1000)
	bed.set_soil_preset(1)
	var clean := bed.get_heights()
	for t in 70: bed.advance_weather(0.2,true,0)
	check(clean == bed.get_heights(),"undisturbed incline remains intact")
	var car := Rig.vehicle(world,Vector3(0,0.8,7))
	car.linear_velocity.z = -6
	for frame in 190: await physics_frame
	car.queue_free()
	for frame in 12: await physics_frame
	var initial := bed.get_heights()
	var revision := bed.get_revision()
	for tick in 200: bed.advance_weather(0.2,true,0)
	for frame in 12: await physics_frame
	var washed := bed.get_heights()
	var total := 0.0
	var deposit := 0.0
	var peak := 0.0
	var sample := 0
	for i in washed.size():
		var diff := washed[i]-initial[i]
		total += diff
		if initial[i]<0 and diff>0:
			deposit += diff
			if diff>peak:
				peak = diff
				sample = i
	print("40s rain, rut infill %.4f L, peak %.3f mm, soil balance %.8f L"%[deposit*1000/49,peak*1000,total*1000/49])
	check(peak>0.0001 and absf(total)<0.0001,"rain transfers soil into tracks without creating material")
	var grid := bed.get_grid_size()
	var p := Vector3((sample%grid.x)*1.0/7-7.5,0,floori(float(sample)/grid.x)/7.0-10.5)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP*3))
	var y: float = bed.get_base_heights()[sample]+washed[sample]
	check(bed.get_revision()>revision and not hit.is_empty() and absf(hit.position.y-y)<0.0001,"Jolt follows the deposited soil")
	for tick in 50: bed.advance_weather(2.4,false,1)
	check(washed==bed.get_heights(),"sunlight locks in the reshaped profile")
	bed.stream_ground(Vector3(0,0,42))
	bed.stream_ground(Vector3.ZERO)
	var restored := bed.get_heights()
	var lost := 0.0
	var count := 0
	for i in restored.size():
		if washed[i]!=restored[i]:
			count += 1
			lost = maxf(lost,absf(restored[i]-washed[i]))
	print("restored delta mm ",lost*1000," samples ",count)
	check(washed==restored,"eviction restores washed profile")
	quit(1 if failures else 0)
