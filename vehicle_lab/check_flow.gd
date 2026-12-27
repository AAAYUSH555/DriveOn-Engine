extends SceneTree

# Native contacts on the actual lab rig. Fixed initial conditions and identical
# throttle windows for both slip tests. Optional -- pics records the physics run.
var lab
var bed: DriveOnMud3D
var car: DriveOnVehicle3D
var fx
var pics := false
var errors := 0
var samples := 0
var spin_sum := 0.0

func _initialize():
	call_deferred("run")

func expect(ok: bool, label: String):
	if not ok: errors += 1
	print("PASS " if ok else "FAIL ", label)

func _process(dt: float):
	if pics and lab != null:
		lab.sync_wheels()
		fx.draw(dt,lab.weather.rain)
	return false

func snap(label: String, pos: Vector3, aim: Vector3):
	lab.cam.position = pos
	lab.cam.look_at(aim)
	if not pics: return
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("LAB_CAPTURE")+"-"+label+".png"
	expect(root.get_texture().get_image().save_png(path)==OK,label+" capture")

func put(p: Vector3, speed: float, yaw := 0.0):
	car.freeze = false
	car.reset_wheels()
	car.global_transform = Transform3D(Basis(Vector3.UP,yaw),p)
	car.angular_velocity = Vector3.ZERO
	car.linear_velocity = -car.basis.z*speed
	car.can_sleep = false
	car.reset_physics_interpolation()

func volume() -> float:
	var sum := 0.0
	for z in 379:
		for x in 64:
			sum += bed.soil_at(Vector3(13.5+x/7.0,0.0,-62.0+z/7.0)).y
	return sum/49.0

func flow():
	bed.reset_soil()
	lab.weather.preset(0)
	for t in 8: await physics_frame
	put(Vector3(18,0.72,-27),9)
	for t in 900:
		await physics_frame
		if car.position.z < -42: break
	# Fill the existing longitudinal furrows. Cut a deeper perpendicular
	# groove under them, then isolate redistribution from rain and evaporation.
	bed.set_soil_preset(1)
	lab.mud.sync_water()
	put(Vector3(13.4,0.76,-35),7.4,-PI/2)
	for t in 480:
		await physics_frame
		if car.position.x > 22.6: break
	print("cross exit ",car.position)
	put(Vector3(18,0.82,5),0)
	for t in 22: await physics_frame
	var cam := Vector3(20.14,1.32,-32.15)
	var aim := Vector3(18,0,-35.03)
	await snap("inlet",cam,aim)
	var v0 := volume()
	var changed := false
	var heights := bed.get_heights()
	var before := PackedFloat32Array()
	before.resize(64*379)
	for j in range(165,215):
		for i in range(5,59):
			before[j*64+i] = bed.soil_at(Vector3(13.5+i/7.0,0,-62+j/7.0)).y
	var sleep_tick := -1
	for i in 9000:
		changed = bed.advance_weather(0.2,false,0)
		if not changed:
			sleep_tick = i
			break
	var v1 := volume()
	lab.mud.sync_water()
	await snap("level",cam,aim)
	var gain := -1.0
	var loss := -1.0
	var upper := Vector3.ZERO
	var lower := Vector3.ZERO
	for j in range(165,215):
		for i in range(5,59):
			var p := Vector3(13.5+i/7.0,0,-62+j/7.0)
			var prev := before[j*64+i]
			var delta := bed.soil_at(p).y-prev
			if absf(p.x-18)<0.53 and delta > gain:
				gain = delta
				lower = p
			if absf(absf(p.x-18)-0.83)<0.19 and -delta > loss:
				loss = -delta
				upper = p
	print("volume litres ",v0*1000," -> ",v1*1000," sleep tick ",sleep_tick)
	for p in [upper,lower]:
		var i := roundi((p.z+62)*7)*64+roundi((p.x-13.5)*7)
		print("probe ",p," ground mm ",heights[i]*1000," water mm ",before[i]*1000," -> ",bed.soil_at(p).y*1000)
	expect(gain>0.001 and loss>0.001 and bed.get_rut_depth(lower)>bed.get_rut_depth(upper),"downhill into cross-rut")
	expect(v0>0 and absf(v1-v0)<0.00001 and heights==bed.get_heights(),"conserved water and unchanged soil")
	expect(sleep_tick>0 and not bed.advance_weather(0.2,false,0),"settled tiles sleep")
	for i in 48: bed.advance_weather(2.4,false,1)
	lab.mud.sync_water()
	await snap("clay",cam,aim)
	expect(bed.soil_at(lower).z > 0.95,"crust")
	lab.weather.toggle_rain()
	var old: int = fx.hit_count
	for t in 1400: await physics_frame
	print("rain hits ",fx.hit_count-old)
	expect(fx.hit_count>old,"rain strikes ponded cells")
	await snap("ripples",cam,aim)
	lab.weather.toggle_rain()

func coat() -> float:
	var sum := 0.0
	for i in 4: sum += car.get_wheel_state(i).coating
	return sum*0.25

func spin(throttle: float) -> float:
	bed.reset_soil()
	lab.weather.preset(1)
	for t in 10: await physics_frame
	put(Vector3(18,0.73,-17),0)
	for t in 30: await physics_frame
	car.set_inputs(throttle,0,0,0)
	spin_sum = 0
	samples = 0
	for tick in 180:
		await physics_frame
		for i in 4:
			var w := car.get_wheel_state(i)
			if w.contact:
				spin_sum += absf(w.slip_m_s)
				samples += 1
		if tick==115 and throttle>0.9:
			await snap("coated",car.position+Vector3(-2.64,0.10,2.33),car.position+Vector3(-0.60,-0.12,1.00))
	print("throttle ",throttle," mean slip ",spin_sum/maxi(samples,1)," coat ",coat())
	return coat()

func run():
	pics = OS.get_cmdline_user_args().has("pics")
	lab = load("res://lab.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	lab.set_process(false)
	lab.set_physics_process(false)
	bed = lab.mud
	car = lab.car
	fx = lab.weather.spray
	lab.hud.get_parent().visible = false
	for i in 15: await physics_frame
	put(Vector3(18,0.73,-17),0)
	for i in 80: await physics_frame
	await flow()
	var lo := await spin(0.32)
	var medium := await spin(0.65)
	var hi := await spin(1.0)
	expect(hi>medium and medium>lo and coat()>0.1,"slip scales coating")
	# The launch rig can dig itself in. Move that same coated rig to the
	# dry approach and start the ford trial with a controlled entry velocity.
	put(Vector3(18,0.72,-63),12)
	car.set_inputs(0.82,0,0,0)
	var entry := coat()
	for tick in 1750:
		await physics_frame
		if car.position.z > -64: entry = coat()
		if car.position.z < -74:
			await snap("ford",car.position+Vector3(-3.25,0.40,2.63),car.position+Vector3(0,0.15,0))
			break
	print("ford ",car.position," coat ",entry," -> ",coat())
	expect(car.position.z < -73 and entry>0.04 and coat()<entry ,"ford washing")
	print("FLOW_DONE failures=",errors)
	quit(1 if errors else 0)
