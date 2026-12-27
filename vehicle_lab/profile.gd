extends SceneTree
# Same positions, initial speed, inputs, warmup and 450-tick windows as tyre_cost.
const Rig = preload("res://rig.gd")
const Lab = preload("res://lab.gd")
const Bed = preload("res://mud.gd")
var frame_rows: Array[String] = []
var render := false
var current_run := -1
var last_us := 0
var visuals: Array = []
var rubber: ArrayMesh

func _initialize() -> void:
	call_deferred("run")

func record_draw() -> void:
	var now := Time.get_ticks_usec()
	if current_run > 0 and last_us > 0:
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		frame_rows.append("%d,%d,%d,%.6f,%.6f" % [current_run,Engine.get_physics_frames(),now-last_us,cpu,gpu])
	last_us = now

func _process(dt: float) -> bool:
	for rig in visuals:
		rig.sync_wheels()
	return false

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[0])
	render = DisplayServer.get_name() != "headless"
	if render:
		rubber = Lab.make_rubber()
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		RenderingServer.frame_post_draw.connect(record_draw)
	print("BENCH ", count, " render=", render)
	for sample in (4 if render else 6):
		var world := Node3D.new()
		root.add_child(world)
		if render:
			var sun := DirectionalLight3D.new()
			sun.rotation_degrees = Vector3(-48,35,0)
			sun.shadow_enabled = true
			sun.directional_shadow_max_distance = 120.0
			world.add_child(sun)
			var camera := Camera3D.new()
			camera.position = Vector3((count-1)*8,44 if count==4 else 80,29 if count==4 else 36)
			world.add_child(camera)
			camera.look_at(Vector3((count-1)*8,0,0))
			camera.current = true
		var cars: Array[DriveOnVehicle3D] = []
		for i in count:
			var bed: DriveOnMud3D = Bed.new() if render else DriveOnMud3D.new()
			bed.position.x = i*16
			world.add_child(bed)
			var car := Rig.vehicle(world,Vector3(i*16,0.80,21))
			if i == 0 and not args.has("full"):
				car.add_to_group("driveon_player")
			car.linear_velocity.z = -5
			car.set_inputs(0.50,0,0,0)
			cars.append(car)
			if render:
				var rig := Lab.new()
				rig.car = car
				rig.rubber = rubber
				rig.rig_visuals()
				visuals.append(rig)
		for tick in (72 if render else 24): await physics_frame
		var first := Engine.get_physics_frames()+1
		current_run = sample
		for tick in (448 if render else 450): await physics_frame
		current_run = -1
		print("WINDOW ",sample," ",first," ",Engine.get_physics_frames()," z=",cars[0].position.z," ",cars[count-1].position.z)
		for rig in visuals:
			rig.cam.free()
			rig.hud.free()
			rig.stats.free()
			rig.free()
		visuals.clear()
		world.queue_free()
		for i in (8 if render else 4): await physics_frame
	if render:
		RenderingServer.frame_post_draw.disconnect(record_draw)
		var file := FileAccess.open(OS.get_environment("DRIVEON_PROFILE")+".frames",FileAccess.WRITE)
		file.store_line("run,tick,wall_us,cpu_ms,gpu_ms")
		for row in frame_rows: file.store_line(row)
		file.close()
	print("BENCH_DONE")
	quit()
