extends SceneTree
const Terrain = preload("res://valley_map.gd")
var errors := 0
var lab
var car: DriveOnVehicle3D
var shots := false
func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors += 1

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
	car = lab.car
	var rig = lab.line
	var brush = lab.brush
	var point := Vector2(18,-30)
	car.global_position = Vector3(point.x,Terrain.sample_height(point.x,point.y)+1.02,point.y)
	car.global_basis = Basis.IDENTITY
	lab._stream_at(car.global_position)
	car.set_drivetrain(495,0,0.5)
	car.set_inputs(0,0,0,0)
	for i in 100: await physics_frame
	print("solid shapes ",rig.obstacle_count," rated ",rig.targets.size()," plants ",brush.roots.size())
	rig.pending = true
	rig.tick(car,1.0/120,0)
	check(rig.anchor!=null,"anchor at inland hollow")
	if rig.anchor:
		var origin := car.to_global(rig.hitch)
		var initial := origin.distance_to(rig.end)
		var maximum := 0.0
		check(rig.tension==0.0 and rig.rest>initial,"slack cable applies no force")
		for t in 145:
			rig.tick(car,1.0/120,1.0)
			maximum = maxf(maximum,rig.tension)
			await physics_frame
		var final := car.to_global(rig.hitch).distance_to(rig.end)
		print("initial ",initial," final ", final," peak ",maximum," label ",rig.label())
		check(rig.anchor!=null and maximum>300 and initial-final>0.6,"winch moves vehicle under load")
		if rig.anchor:
			rig.draw(car)
			var middle: Vector3 = (car.to_global(rig.hitch)+rig.end)*0.5
			var side: Vector3 = (rig.end-car.position).cross(Vector3.UP).normalized()
			await snap("recovery",middle+side*maxf(6.0,final)+Vector3.UP*2.4,middle)
			for t in 30:
				rig.tick(car,1.0/120,-1.0)
				await physics_frame
			check(rig.tension==0.0,"pay out releases tension")
			var block := StaticBody3D.new()
			var col := CollisionShape3D.new()
			col.shape = SphereShape3D.new()
			col.shape.radius = 0.48
			block.add_child(col)
			root.add_child(block)
			block.position = (rig.end+car.to_global(rig.hitch))*0.5
			await physics_frame
			rig.tick(car,1.0/120,0.0)
			check(rig.anchor==null and rig.tension==0 and rig.note=="Line obstructed","obstruction releases cable")
			block.queue_free()
	var grass: int = brush.ferns.find(0)
	var fern: int = brush.ferns.find(1)
	brush.press(brush.roots[grass],Vector2.RIGHT,0.0,4.0)
	check(not brush.recovering.has(grass),"no grass interaction without wheel load")
	brush.press(brush.roots[grass],Vector2.RIGHT,4100.0,4.0)
	brush.press(brush.roots[fern],Vector2.RIGHT,4100.0,4.0)
	check(brush.recovering.has(grass) and brush.broken.has(fern),"grass bends and loaded wheel breaks fern")
	for i in 100: brush.tick(car,0.04)
	check(not brush.recovering.has(grass) and brush.broken.has(fern),"grass recovers while broken frond stays down")
	# Lower the actual front tyre onto an existing rock near the hollow.
	var supported := false
	var gap := 0.0
	for i in rig.aims.size():
		var aim: Vector3 = rig.aims[i]
		var pos: Vector3 = rig.targets[i].position
		if aim.y-pos.y>0.65 or pos.distance_to(Vector3(18,0,-30))>12: continue
		if pos.distance_to(Vector3(aim.x,pos.y,aim.z))>0.001: continue
		var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*3,pos,1,[car.get_rid()])
		var hit: Dictionary = lab.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.get("collider")!=rig.targets[i]: continue
		var top: Vector3 = hit.position
		car.reset_wheels()
		car.global_transform = Transform3D(Basis.IDENTITY,top+Vector3(0.942,1.01,1.658))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.sleeping = false
		lab._stream_at(car.position)
		for t in 28:
			await physics_frame
			var wheel := car.get_wheel_state(0)
			if wheel.contact and wheel.load_n>100:
				var p: Vector3 = wheel.contact_point
				gap = maxf(gap,p.y-Terrain.sample_height(p.x,p.z))
		if gap>0.15:
			supported = true
			break
	check(supported,"live front tyre supported %.3f m above soil by rock"%gap)
	print("RECOVERY_DONE failures=",errors)
	quit(1 if errors else 0)
