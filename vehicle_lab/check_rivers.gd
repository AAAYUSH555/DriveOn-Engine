extends SceneTree
# Run with --fixed-fps 120. Optional -- pics uses LAB_CAPTURE.
const Map = preload("res://valley_map.gd")
var lab
var bed: DriveOnMud3D
var car: DriveOnVehicle3D
var errors := 0
var shots := false

func _initialize():
	call_deferred("run")

func check(good: bool, label: String):
	if not good: errors += 1
	print("PASS " if good else "FAIL ",label)

func place(p: Vector2, direction: Vector2, speed: float):
	car.reset_wheels()
	var here := Vector3(p.x, Map.sample_height(p.x,p.y)+1.02,p.y)
	lab._stream_at(here)
	var forward := Vector3(direction.x,0,direction.y).normalized()
	car.global_transform = Transform3D(Basis.looking_at(forward,Vector3.UP),here)
	car.reset_physics_interpolation()
	car.linear_velocity = forward*speed
	car.angular_velocity = Vector3.ZERO
	car.set_inputs(0,0,0,0)
	car.can_sleep = false
	lab._lagoon_ford(0.0)

func snap(label: String, eye: Vector3, target: Vector3):
	if not shots: return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.environment = lab.cam.environment
	camera.fov = 58
	camera.position = eye
	camera.look_at(target)
	camera.current = true
	for j in 3: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OS.get_environment("LAB_CAPTURE")+"/"+label+".png")==OK,label+" image")
	camera.queue_free()
	await physics_frame

func run():
	shots = OS.get_cmdline_user_args().has("pics")
	lab = load("res://valley.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	lab.set_physics_process(false)
	lab.hud.get_parent().visible = false
	bed = lab.mud
	car = lab.car
	car.freeze = true
	for t in 4: await physics_frame
	for route in [Map.Rivers.RUN,Map.Rivers.CREEK]:
		var prior := INF
		var issues := 0
		var low := INF
		var high := 0.0
		for x in range(int(route[0].x)+2,-3):
			var q := Map.Rivers.section(route,x)
			var s := car.sample_water(Vector3(q.x,0,q.z))
			if s.w<=0 or s.y>prior+0.005 or s.x<=0: issues += 1
			prior = s.y
			low = minf(low,s.w)
			high = maxf(high,Vector2(s.x,s.z).length())
		check(issues==0,"continuous downhill reach, %d issues, min depth %.2f m, peak %.2f m/s"%[issues,low,high])
	var mid := car.sample_water(Vector3(-44,0,28))
	var edge := car.sample_water(Vector3(-44,0,32.2))
	check(mid.w>0.24 and mid.w<0.47 and mid.x>edge.x and mid.x>1.1,"ford centre %.2f m at %.2f m/s, margin %.2f m/s"%[mid.w,mid.x,edge.x])
	check(car.sample_water(Vector3(18,0,-30)).w<0,"isolated hollow")
	car.freeze = false
	place(Vector2(-47.6,21),Vector2(0.5,1),5.5)
	car.set_drivetrain(495,18.5,0.5)
	car.set_inputs(0.26,0,0,0)
	var ford_lift := 0.0
	var depth := 0.0
	var captured := false
	for t in 490:
		await physics_frame
		lab._stream_at(car.position)
		lab.immersion = lab._lagoon_ford(0.0)
		depth = maxf(depth,car.get_max_water_depth())
		ford_lift = maxf(ford_lift,car.get_water_lift())
		if car.position.z>27.0 and not captured:
			captured = true
			await snap("river_ford",car.position+Vector3(5,2.8,4.5),car.position)
		if car.position.z>35: break
	check(car.position.z>34 and depth>0.16 and ford_lift>100 and car.global_basis.y.y>0.80,"crossing %s, immersion %.2f m, peak lift %.0f N"%[car.position,depth,ford_lift])
	await snap("river_run",Vector3(-25,11,10),Vector3(-42,4,26))
	# A uniform test tank isolates lift and drag from ground support.
	car.set_drivetrain(0,0,0.5)
	var drift := []
	for speed: float in [0.0,2.0,-2.0]:
		car.reset_wheels()
		car.global_transform = Transform3D(Basis.IDENTITY,Vector3(0,30,0))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.set_inputs(0,0,0,0)
		car.set_water_body(32.0,Vector3(speed,0,0))
		for i in 62: await physics_frame
		drift.append(car.linear_velocity.x)
		check(not car.get_wheel_state(0).contact and car.get_water_lift()>14500 and car.get_water_lift()<car.mass*9.81 and car.linear_velocity.y<0.0,"no contact, lift %.0f N, vertical velocity %.2f m/s"%[car.get_water_lift(),car.linear_velocity.y])
	check(absf(drift[0])<0.01 and drift[1]>0.3 and absf(drift[1]+drift[2])<0.04,"still and reversed flow m/s "+str(drift))
	car.set_water_body(-10000,Vector3.ZERO)
	for t in 3: await physics_frame
	check(car.get_water_lift()==0.0 and car.get_max_water_depth()==0.0,"no residual force after leaving water")
	print("RIVERS_DONE failures=",errors)
	quit(1 if errors else 0)
