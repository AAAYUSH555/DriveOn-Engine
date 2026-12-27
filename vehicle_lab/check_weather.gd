extends SceneTree

const Rig = preload("res://rig.gd")
var bed := DriveOnMud3D.new()
var failures := 0
var raining := false
var world := Node3D.new()

func _initialize():
	call_deferred("run")

func expect(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func sample() -> Vector3:
	var s := Vector3.ZERO
	for j in 21:
		for side in [-1,1]:
			var p := Vector3(0.83*side,0,11.5+0.28*j)
			var state := bed.soil_at(p)
			s += Vector3(bed.get_rut_depth(p),state.y,state.z)
	return s/42.0

func drive(label: String) -> Vector4:
	var initial := sample()
	var car := Rig.vehicle(world,Vector3(0,0.72,21))
	car.linear_velocity.z = -10.0
	var braking := false
	var brake_at := 0.0
	var total_mu := 0.0
	var count := 0
	var stopped := false
	var speed := 0.0
	for tick in 1300:
		await physics_frame
		if raining and tick%24==23: bed.advance_weather(0.2,true,0)
		if car.position.z < 18 and car.position.z > 10:
			for i in 4:
				var w := car.get_wheel_state(i)
				if w.contact and w.load_n > 0:
					total_mu += w.friction
					count += 1
		if not braking and car.position.z <= 9:
			# Normalize brake entry speed after the free-rolling sample zone.
			car.linear_velocity = Vector3(0,0,-9)
			speed = -car.linear_velocity.z
			brake_at = car.position.z
			car.set_inputs(0,1,0,0)
			braking = true
		elif braking and car.linear_velocity.length()<0.10:
			stopped = true
			break
	var distance := brake_at-car.position.z
	expect(stopped and count>0 and car.position.z > -24 and absf(speed-9)<0.001, label+" stops on bed")
	car.queue_free()
	for i in 10: await physics_frame
	if raining:
		for i in 25: bed.advance_weather(0.2,true,0)
	var result := sample()
	print("%s  rut %.2f -> %.2f mm, grip %.4f, brake %.3f m, water %.2f mm, crust %.3f" % [label,initial.x*1000,result.x*1000,total_mu/maxi(1,count),distance,result.y*1000,result.z])
	return Vector4(result.x,total_mu/maxi(count,1),distance,result.y)

func run():
	root.add_child(world)
	world.add_child(bed)
	bed.set_soil_preset(0)
	for i in 8: await physics_frame
	var dry := await drive("dry")
	bed.reset_soil()
	bed.set_soil_preset(0)
	for i in 10: await physics_frame
	for i in 55: bed.advance_weather(0.2,true,0)
	expect(bed.soil_at(Vector3.ZERO).x > 0.99 and bed.soil_at(Vector3.ZERO).y == 0, "rain saturates flat bed without standing water")
	raining = true
	var wet := await drive("rain")
	raining = false
	expect(wet.x > dry.x and wet.y < dry.y and wet.z > dry.z and wet.w > 0.002, "rain increases sinkage, water and brake distance while reducing grip")
	var heights := bed.get_heights()
	var rev := bed.get_revision()
	for i in 10: bed.advance_weather(0.2,false,1)
	var halfway := sample()
	expect(halfway.y < wet.w and halfway.y > 0 and bed.soil_at(Vector3(0.83,0,14)).x > bed.soil_at(Vector3(0,0,14)).x,"water recedes and wet tracks dry slower than flat soil")
	for i in 30: bed.advance_weather(2.4,false,1)
	var cured := sample()
	expect(cured.z > 0.95 and cured.y == 0 and bed.get_heights() == heights and bed.get_revision() == rev,"sun cures ruts without collision rebuilds or height edits")
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0.83,1,14),Vector3(0.83,-1,14))
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	expect(not hit.is_empty() and hit.position.y < -0.002 and absf(hit.position.y+bed.get_rut_depth(Vector3(0.83,0,14)))<0.002,"Jolt retains the sun-baked track")
	var baked := await drive("baked")
	expect(baked.y > wet.y and baked.z < wet.z and absf(baked.x-cured.x)<0.001,"baked track supports another pass")
	for i in 55: bed.advance_weather(0.2,true,0)
	var rewetted := sample()
	expect(rewetted.z < 0.01 and rewetted.y > 0.002, "rain softens the crust again")
	bed.reset_soil()
	expect(bed.soil_at(Vector3(0.83,0,14)).y == 0,"reset clears puddles")
	print("WEATHER_CHECK_DONE failures=",failures)
	quit(1 if failures else 0)
