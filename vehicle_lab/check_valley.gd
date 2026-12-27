extends SceneTree
# Run with the custom editor and --headless --fixed-fps 120 --script res://check_valley.gd.
# Uses an isolated test filename. Never reads or overwrites valley_tracks.drvt.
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

func sample_y(p: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(p+Vector3.UP*4,p-Vector3.UP*4,1,[car.get_rid()])
	var hit := bed.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider")!=bed: return -1000
	return hit.position.y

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
	for t in 5: await physics_frame
	var worst := 0.0
	var shifts := 0
	var max_ms := 0.0
	for i in 100:
		var pt := Map._catmull_pt(i*0.1)
		var p := Vector3(pt.x,Map.sample_height(pt.x,pt.y),pt.y)
		var prev := bed.get_window_center()
		var start := Time.get_ticks_usec()
		lab._stream_at(p)
		if prev != bed.get_window_center():
			shifts += 1
			max_ms = maxf(max_ms,(Time.get_ticks_usec()-start)*0.001)
		await physics_frame
		worst = maxf(worst,absf(sample_y(p)-p.y))
	check(shifts>60 and worst<0.015,"100 loop probes including ridge and beach, worst %.3f mm, %d shifts, max %.2f ms"%[worst*1000,shifts,max_ms])
	car.freeze = false
	var ford: Vector2 = Map.LOOP_PTS[2]
	place(ford,Vector2.UP,0)
	for t in 85: await physics_frame
	check(car.get_max_water_depth()>0.05,"ford water %.3f m"%car.get_max_water_depth())
	await snap("ford",car.position+Vector3(-4,1.15,5),car.position)
	place(Map.LOOP_PTS[4],Vector2.LEFT,0)
	for t in 85: await physics_frame
	print("inland ",car.position," center ",bed.get_window_center()," height ",sample_y(car.position))
	check(car.get_max_water_depth()==0 and car.position.y<1 and car.position.y>0.3 and absf(car.position.x-18)<2,"inland hollow has no ocean forces, elevation %.3f"%car.position.y)
	await snap("hollow",car.position+Vector3(4.5,1.6,4.5),car.position)
	place(Map.LOOP_PTS[7],Vector2.DOWN,0)
	for t in 72: await physics_frame
	check(absf(car.position.y-10.0)<0.7 and absf(car.position.x+52)<2,"ridge support "+str(car.position))
	await snap("ridge",car.position+Vector3(-5,2.45,-4),car.position+Vector3(1,0,0))
	bed.reset_soil()
	bed.set_soil_preset(0)
	lab._sync_all_textures()
	var save := "user://check_valley_snapshot.drvt"
	var broken := "user://check_valley_short.drvt"
	var empty := "user://check_valley_empty.drvt"
	check(bed.save_tracks(empty)==OK,"empty snapshot written")
	place(Map.LOOP_PTS[0],Vector2.RIGHT,9)
	car.set_drivetrain(495,18.5,0.5)
	car.set_inputs(0.6,0,0,0)
	var lost := 0
	var roll := 0
	var deepest := 0.0
	var probe := Vector3.ZERO
	for t in 240:
		await physics_frame
		var prev := bed.get_window_center()
		lab._stream_at(car.position)
		if bed.get_window_center()!=prev: roll += 1
		var contacts := 0
		for w in 4:
			var s := car.get_wheel_state(w)
			if s.contact:
				contacts += 1
				var cut := bed.get_rut_depth(s.contact_point)
				if cut>deepest:
					deepest = cut
					probe = s.contact_point
		if t>32 and contacts<2: lost += 1
	car.freeze = true
	await physics_frame
	check(roll>=3 and deepest>0.002 and lost==0,"driven shifts %d, support loss %d, depth %.2f mm"%[roll,lost,deepest*1000])
	lab._stream_at(probe)
	for t in 6: await physics_frame
	var d := bed.get_rut_depth(probe)
	var y := sample_y(probe)
	lab._stream_at(Vector3(-51,0,0))
	lab._stream_at(probe)
	await physics_frame
	check(d>0.001 and absf(bed.get_rut_depth(probe)-d)<0.0001 and absf(sample_y(probe)-y)<0.001,"evicted rut retained %.3f mm and Jolt height restored"%(d*1000))
	check(bed.save_tracks(save)==OK and bed.save_tracks(save)==OK,"save and replace")
	var raw := FileAccess.get_file_as_bytes(save)
	var f := FileAccess.open(broken,FileAccess.WRITE)
	f.store_buffer(raw.slice(0,raw.size()-3))
	f.close()
	var count := bed.get_archived_chunk_count()
	check(bed.load_tracks(broken)==ERR_FILE_CORRUPT and count==bed.get_archived_chunk_count() and is_equal_approx(d,bed.get_rut_depth(probe)),"truncated save rejected without changing tracks")
	check(bed.load_tracks(empty)==OK and bed.get_rut_depth(probe)==0 and bed.get_archived_chunk_count()==0,"loading older empty snapshot removes later cuts")
	check(bed.load_tracks(save)==OK and is_equal_approx(d,bed.get_rut_depth(probe)),"disk roundtrip restored depth")
	print("VALLEY_DONE failures=",errors)
	quit(1 if errors else 0)
