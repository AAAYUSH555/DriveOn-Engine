extends SceneTree

var lab
var car: DriveOnVehicle3D
var bed: DriveOnMud3D

func _initialize():
	call_deferred("run")

func load_lane(hill: bool):
	set_meta("lab_hill",hill)
	lab = load("res://lab.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	car = lab.car
	bed = lab.mud
	lab.hud.get_parent().visible = false
	lab.set_physics_process(false)
	for i in 40: await physics_frame

func snap(tag: String):
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../.driveon/tread-"+tag+".png")
	print(tag," ",root.get_texture().get_image().save_png(path))

func put(p: Vector3, speed: float, yaw := 0.0):
	car.freeze = false
	car.reset_wheels()
	car.global_transform = Transform3D(Basis(Vector3.UP,yaw),p)
	car.angular_velocity = Vector3.ZERO
	car.linear_velocity = -car.basis.z*speed
	car.can_sleep = false
	car.reset_physics_interpolation()

func water() -> PackedFloat64Array:
	var values := PackedFloat64Array()
	for z in 379:
		for x in 64:
			values.append(bed.soil_at(Vector3(13.5+x/7.0,0,-62+z/7.0)).y)
	return values

func run():
	await load_lane(false)
	lab.view = 3
	lab.set_pressure(10)
	car.mass = 2400
	for t in 80:
		await physics_frame
		lab.inspect_clearance()
	await snap("floor")
	lab.view = 0
	for pass_id in 2:
		put(Vector3(18,0.73,-22),10)
		for t in 360:
			await physics_frame
			if car.position.z < -37: break
		if pass_id==0:
			put(Vector3(18,0.72,5),0)
			for t in 12: await physics_frame
			bed.set_soil_preset(1)
			lab.mud.sync_water()
			before = water()
	var after := water()
	var a := 0.0
	var b := 0.0
	var moved := 0.0
	for i in after.size():
		a += before[i]
		b += after[i]
		moved += maxf(0,after[i]-before[i])
	print("litres ",a*1000/49," -> ",b*1000/49," net displaced L ",moved*1000/49)
	var passed := moved>0.001 and absf(a-b)<0.00001
	print("WATER ",passed)
	lab.weather.preset(2)
	lab.weather.monitor = true
	lab.weather.probe = Vector3(18.85,0,-33)
	for i in 8: await process_frame
	await snap("crust")
	lab.queue_free()
	for i in 3: await process_frame
	await load_lane(true)
	lab.set_physics_process(true)
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	var first := Engine.get_frames_drawn()
	var start := Time.get_ticks_usec()
	for t in 1750:
		await physics_frame
		if car.position.z < -42: break
	print("FPS ",(Engine.get_frames_drawn()-first)*1000000.0/(Time.get_ticks_usec()-start)," position ",car.position)
	lab.set_process(false)
	lab.cam.position = Vector3(21.05,0.84,-46.1)
	lab.cam.look_at(Vector3(18,0.19,-42.9))
	await snap("hollow")
	quit(0 if passed else 1)

var before: PackedFloat64Array
