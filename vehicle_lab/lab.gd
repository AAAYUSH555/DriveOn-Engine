extends Node3D

const Rig = preload("res://rig.gd")
const GEARS := [-12.0, 0.0, 14.2, 8.1, 5.0, 3.25]
const GEAR_NAMES := ["R", "N", "1", "2", "3", "4"]
const SPLITS := [0.5, 0.0, 1.0]
const DRIVES := ["4WD", "RWD", "FWD"]
const STEEL := Color("475563")
const DARK := Color("1b242b")
const RUBBER := Color("181b20")
const AMBER := Color("ed972f")
var lagoon := preload("res://lagoon.gd").new()
var immersion := 0.0
var weather
var hill := false
var mud: DriveOnMud3D
var pending_lane := -2
var car: DriveOnVehicle3D
var psi := 34
var rubber: ArrayMesh
var tyre_materials: Array[ShaderMaterial] = []
var telemetry: Array[Dictionary] = [{},{},{},{}]
var hubs: Array[Node3D] = []
var dampers: Array[Node3D] = []
var links: Array[Node3D] = []
var materials := {}
var cam := Camera3D.new()
var hud := Label.new()
var stats := Label.new()
var gear := 2
var drive := 0
var view := 0
var display_time := 0.0

func material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.88 if color == RUBBER else 0.65
		mat.metallic = 0.45 if color == STEEL or color == AMBER else 0.0
		materials[color] = mat
	return materials[color]

func mesh_at(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material(color)
	part.position = pos
	parent.add_child(part)
	return part

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh_at(parent, shape, pos, color)

func cylinder(parent: Node3D, pos: Vector3, r: float, width: float, color: Color) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = width
	disc.radial_segments = 36
	var part := mesh_at(parent,disc,pos,color)
	part.rotation.z = PI / 2
	return part

# Build a single shared cross-section and tread mesh. GPU deformation uses
# the same loaded radius and normal that the native tyre solver reports.
static func make_rubber() -> ArrayMesh:
	var profile := [Vector2(-0.124,0.225),Vector2(-0.139,0.25),Vector2(-0.15,0.306),
		Vector2(-0.146,0.35),Vector2(-0.125,0.38),Vector2(-0.098,0.387),
		Vector2(0.098,0.387),Vector2(0.125,0.38),Vector2(0.146,0.35),
		Vector2(0.15,0.306),Vector2(0.139,0.25),Vector2(0.124,0.225)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := profile.size()
	for k in 64:
		var radial := Vector3.UP.rotated(Vector3.RIGHT, TAU*k/64)
		for i in n:
			var p: Vector2 = profile[i]
			var tangent: Vector2 = (profile[mini(n-1,i+1)] - profile[maxi(0,i-1)]).normalized()
			st.set_normal(radial*tangent.x-Vector3.RIGHT*tangent.y)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(Vector3.RIGHT*p.x + radial*p.y)
			if i == n-1: continue
			var a := k*n+i
			var b := ((k+1)%64)*n+i
			for idx in [a,a+1,b,b,a+1,b+1]:
				st.add_index(idx)
	var lug := BoxMesh.new()
	lug.size = Vector3(0.134,0.019,0.051)
	for i in 72:
		var angle := Basis(Vector3.RIGHT, TAU*i/72)
		var side := 1 if i%2 else -1
		st.append_from(lug,0,Transform3D(angle*Basis(Vector3.UP,side*0.24),angle*Vector3(side*0.068,0.389,0)))
	return st.commit()

func set_pressure(value: int) -> void:
	psi = clampi(value,10,54)
	for i in 4:
		car.set_tyre_pressure(i,psi)

func tyre(index: int) -> void:
	var pivot := Node3D.new()
	car.add_child(pivot)
	hubs.append(pivot)
	var side := -1 if index % 2 == 0 else 1
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://tyre.gdshader")
	mat.set_shader_parameter("soil_pattern",preload("res://surface.res"))
	tyre_materials.append(mat)
	var casing := MeshInstance3D.new()
	casing.mesh = rubber
	casing.material_override = mat
	casing.extra_cull_margin = 0.06
	pivot.add_child(casing)
	cylinder(pivot,Vector3.ZERO,0.234,0.28,STEEL)
	cylinder(pivot,Vector3.ZERO,0.207,0.286,DARK)
	cylinder(pivot,Vector3.ZERO,0.082,0.324,AMBER)
	for i in 4:
		box(pivot, Vector3(side*0.147,0,0),Vector3(0.015,0.405,0.026),STEEL).rotation.x = i*PI/4
	var damper := Node3D.new()
	car.add_child(damper)
	dampers.append(damper)
	for j in 3:
		var link := Node3D.new()
		car.add_child(link)
		links.append(link)
		var width := 0.052 if j == 1 else 0.032
		box(link, Vector3(0,-0.5,0), Vector3(width,1,width), DARK if j == 1 else STEEL)
	box(damper,Vector3(0,-0.5,0),Vector3(0.04,1,0.04),Color("b4c2c8"))
	box(damper,Vector3(0,-0.26,0),Vector3(0.082,0.52,0.082),AMBER)

func rig_visuals() -> void:
	for side in [-1,1]:
		box(car, Vector3(0.52*side,-0.11,0),Vector3(0.11,0.21,3.74),STEEL)
		box(car, Vector3(0.63*side,0.02,0),Vector3(0.10,0.12,1.75),AMBER)
		for end in [-1,1]:
			box(car, Vector3(0.57*side,0.40,0.56*end), Vector3(0.068,0.92,0.068),STEEL).rotation.x = -end*0.31
			box(car, Vector3(0.56*side,0.15,1.39*end),Vector3(0.10,0.42,0.095),STEEL)
		box(car, Vector3(0.46*side,-0.035,1.888),Vector3(0.29,0.052,0.025),Color("dd3825"))
	box(car,Vector3(0,0.84,0),Vector3(1.23,0.07,0.94),AMBER)
	box(car,Vector3(0,-0.08,0),Vector3(1.15,0.22,1.85),DARK)
	box(car,Vector3(0,0.10,-1.24),Vector3(0.91,0.29,0.98),STEEL)
	for z in [-1.82,-1.39,0.0,1.39,1.82]:
		box(car,Vector3(0,-0.08,z),Vector3(1.38,0.15,0.11),STEEL)
	for i in 4: tyre(i)

func slab(center: Vector3, size: Vector3, color: Color, mu := 1.0, pitch := 0.0) -> void:
	var surface := Rig.block(self,center,size,mu,pitch)
	var tile := box(surface,Vector3.ZERO,size,color)
	if color == Color("667260"): tile.material_override = lagoon.ground(0)
	if color == Color("414850"): tile.material_override = lagoon.ground(4)
	if color == Color("997c59"): tile.material_override = lagoon.ground(5)

# Group static, non-colliding test markers by shared material.
func marker_batch(points: PackedVector3Array, size: Vector3, color: Color):
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material(color)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = points.size()
	for i in points.size():
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
	var group := MultiMeshInstance3D.new()
	group.multimesh = batch
	add_child(group)

func build_course() -> void:
	add_child(lagoon)
	lagoon.daylight(cam)
	# The pit is open underneath. Keep the surrounding support off its footprint.
	for region in [Rect2(-110,-275,123.5,380), Rect2(62.5,-275,47.5,380),
			Rect2(22.5,-275,40,173), Rect2(22.5,-62,40,167),
			Rect2(13.5,-275,9,81),Rect2(13.5,30,9,75)]:
		var p: Vector2 = region.get_center()
		slab(Vector3(p.x,-0.52,p.y),Vector3(region.size.x,1,region.size.y),Color("667260"),0.64)
	slab(Vector3(18,-0.2,11),Vector3(9,0.4,38),Color("414850"))
	slab(Vector3(18,-0.2,-148),Vector3(9,0.4,92),Color("414850"))
	mud = preload("res://mud.gd").new()
	mud.set("hill",hill)
	mud.position = Vector3(18,0,-35)
	add_child(mud)
	slab(Vector3(-4.5,-0.20,-82),Vector3(18,0.4,224),Color("414850"))
	slab(Vector3(9,-0.20,-82),Vector3(9,0.4,224),Color("997c59"),0.34)
	var markings := PackedVector3Array()
	var posts := PackedVector3Array()
	var reflectors := PackedVector3Array()
	for x in [-13.35,-4.5,4.5,13.35]:
		for n in range(22,-193,-9):
			markings.append(Vector3(x,0.002,n))
	for n in range(0,181,20):
		for side in [-1,1]:
			if side == 1 and n == 80: continue
			posts.append(Vector3((23 if side>0 else -14),0.38,-n))
			reflectors.append(Vector3((23 if side>0 else -14),0.75,-n))
	marker_batch(markings,Vector3(0.1,0.003,4),Color("d8ded6"))
	marker_batch(posts,Vector3(0.12,0.82,0.12),DARK)
	marker_batch(reflectors,Vector3(0.13,0.12,0.13),AMBER)
	# Alternating wheel ramps with flush entries and exits.
	for n in 10:
		var h := 0.10 + 0.018*n
		for sign_z in [-1,1]:
			var angle: float = sign_z * atan(h/1.3)
			var midpoint := Vector3(-9 + (0.92 if n%2 else -0.92),h/2,-24 - n*3.8 + 0.65*sign_z)
			slab(midpoint - Vector3.UP.rotated(Vector3.RIGHT,angle)*0.17,Vector3(1.54,0.34,sqrt(1.69+h*h)),Color("848e92"),0.88,angle)
	var slope := atan(1.6/10.0)
	slab(Vector3(0,0.8,-66) - Vector3.UP.rotated(Vector3.RIGHT,slope)*0.1,Vector3(6.5,0.2,sqrt(102.56)),Color("596570"),0.95,slope)
	for x in [-3,3]:
		box(self,Vector3(x,0.804,-66),Vector3(0.14,0.006,10.12),AMBER).rotation.x = slope
	for x in [-9,0,9,18]:
		box(self,Vector3(x,0.004,-110),Vector3(8.8,0.005,0.32),AMBER)
		var label := Label3D.new()
		label.text = ("RIDGE" if hill else "MUD") if x == 18 else "ARTICULATION" if x == -9 else ("LOW GRIP" if x == 9 else "JUMP")
		label.position = Vector3(x,0.012,-6 if x == 18 else -9)
		label.rotation.x = -PI/2
		label.pixel_size = 0.019
		label.font_size = 43
		label.outline_size = 0
		add_child(label)

func _ready() -> void:
	hill = get_tree().get_meta("lab_hill",false)
	build_course()
	car = Rig.vehicle(self,Vector3(18,0.82,5))
	car.add_to_group("driveon_player")
	rubber = make_rubber()
	set_pressure(psi)
	rig_visuals()
	add_child(cam)
	cam.current = true
	cam.fov = 62.0
	var layer := CanvasLayer.new()
	add_child(layer)
	weather = preload("res://weather.gd").new()
	add_child(weather)
	weather.setup(self,layer)
	for l in [hud,stats]:
		layer.add_child(l)
		l.add_theme_font_size_override("font_size",17)
		l.add_theme_constant_override("outline_size",3)
	hud.position = Vector2(24,20)
	stats.position = Vector2(24,625)
	update_view(1.0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo(): return
	weather.handle(event.physical_keycode)
	match event.physical_keycode:
		KEY_H:
			get_tree().set_meta("lab_hill",not hill)
			get_tree().reload_current_scene()
		KEY_V:
			view = 0 if view == 3 else 3
			inspect_eye = Vector3.ZERO
			update_view(1.0)
		KEY_B:
			car.mass = 2400.0 if car.mass < 2000 else 1800.0
			car.inertia = Vector3(2700,3150,950) * (car.mass/1800.0)
		KEY_MINUS, KEY_KP_SUBTRACT: set_pressure(psi - 2)
		KEY_EQUAL, KEY_KP_ADD: set_pressure(psi + 2)
		KEY_Q: gear = maxi(0,gear-1)
		KEY_E: gear = mini(GEARS.size()-1,gear+1)
		KEY_T: drive = (drive+1) % 3
		KEY_C: view = (view+1) % 3
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_R:
			var lane := clampf(roundf(car.position.x/9),-1,2)
			if event.physical_keycode != KEY_R:
				lane = event.physical_keycode - KEY_2
			pending_lane = roundi(lane)
		KEY_ESCAPE: get_tree().quit()

var inspect_eye := Vector3.ZERO
var inspect_target := Vector3.ZERO

func inspect_clearance():
	inspect_target = car.to_global(Vector3(-0.83,-0.36,1.39))
	inspect_eye = car.to_global(Vector3(-1.89,-0.16,1.87))
	var space := get_world_3d().direct_space_state
	# Check both the near plane and the sightline over the outer berm.
	for fraction in [0.4,0.7,1.0]:
		var p := inspect_target.lerp(inspect_eye,fraction)
		var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.5,p-Vector3.UP*2,car.collision_mask,[car.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			var floor_y: float = hit.position.y+mud.soil_at(hit.position).y
			inspect_eye.y += maxf(0.0,floor_y+0.16-p.y)/fraction

func _physics_process(_dt: float) -> void:
	if pending_lane != -2:
		car.reset_wheels()
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.global_transform = Transform3D(Basis.IDENTITY, Vector3(pending_lane*9,0.84,5))
		car.reset_physics_interpolation()
		gear = 2
		inspect_eye = Vector3.ZERO
		update_view(1.0)
		pending_lane = -2
	if hill: mud.call("follow",car.global_position)
	if view==3: inspect_clearance()
	immersion = lagoon.ford(car,_dt)
	car.set_drivetrain(360,GEARS[gear],SPLITS[drive])
	car.set_inputs(float(Input.is_physical_key_pressed(KEY_W)),float(Input.is_physical_key_pressed(KEY_S)),
		float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D)),float(Input.is_physical_key_pressed(KEY_SPACE)))

func update_view(dt: float) -> void:
	if weather.monitor:
		var aim: Vector3 = weather.probe
		if hill: aim.y = preload("res://trail.gd").sample(aim.x-18,aim.z+35).x
		cam.position = aim+Vector3(1.15,0.84,2.23)
		cam.look_at(aim)
		return
	# Inspection camera follows the chassis, not the deforming hub.
	if view == 3:
		if inspect_eye.is_zero_approx(): return
		cam.position = inspect_eye
		cam.look_at(inspect_target,car.global_basis.y)
		return
	var body := car.global_transform
	var angle := Basis(Vector3.UP,body.basis.get_euler().y)
	var offset: Vector3 = [Vector3(0,2.65,6.0),Vector3(5.2,1.05,0.6),Vector3(-2.6,0.54,2.95)][view]
	cam.position = cam.position.lerp(body.origin + angle*offset,1-exp(-13*dt))
	cam.position.y = maxf(0.28,cam.position.y)
	cam.look_at(body.origin + angle * Vector3(0,0.12,-1.35 if view==0 else 0.0),Vector3.UP)

func sync_wheels() -> void:
	for i in 4:
		var pose := car.get_wheel_pose(i)
		hubs[i].transform = pose
		var state := car.get_wheel_state(i)
		telemetry[i] = state
		tyre_materials[i].set_shader_parameter("coating",state.coating)
		var patch := Vector4.ZERO
		if state.contact:
			var hub := hubs[i].get_global_transform_interpolated()
			var down: Vector3 = hub.basis.inverse() * (-state.contact_normal)
			var clearance: float = (hub.origin-state.contact_point).dot(state.contact_normal)
			patch = Vector4(down.x,down.y,down.z,clampf(clearance,0.29,0.42))
		tyre_materials[i].set_shader_parameter("patch",patch)
		var in_rut_water: bool = state.contact and mud.soil_at(state.contact_point).y > 0.0005
		if state.contact and (state.immersion>0.0005 or in_rut_water):
			weather.spray.wheel_ring(i,state)
		var top := Vector3(pose.origin.x*0.68,0.33,pose.origin.z)
		var span := pose.origin - top
		dampers[i].transform = Transform3D(Basis(Quaternion(Vector3.DOWN,span.normalized())).scaled_local(Vector3(1,span.length(),1)),top)
		# The half shaft and wishbone links follow the solved hub, never the spinning rim.
		for j in 3:
			var joint := Vector3(0.0 if j == 1 else signf(top.x)*0.51,-0.12,top.z+(j-1)*0.32)
			var arm := pose.origin - joint - Vector3.UP*(0.0 if j == 1 else 0.075)
			links[3*i+j].transform = Transform3D(Basis(Quaternion(Vector3.DOWN,arm.normalized())).scaled_local(Vector3(1,arm.length(),1)),joint)

func _process(dt: float) -> void:
	sync_wheels()
	update_view(dt)
	weather.spray.draw(dt,weather.rain)
	display_time -= dt
	if display_time > 0: return
	display_time = 0.08
	weather.refresh(telemetry)
	hud.visible = not weather.monitor
	hud.text = "%s     %s     %d km/h     %d rpm\n" % [DRIVES[drive],GEAR_NAMES[gear],roundi(car.linear_velocity.length()*3.6),roundi(car.get_engine_rpm())]
	hud.text += "%d PSI  [ − / + ]     %d kg  [ B ]     V  Inspect tyre" % [psi,roundi(car.mass)]
	for i in ([2] if view == 3 else [0,1,2,3]):
		var w: Dictionary = telemetry[i]
		var load_text := "%.1f kN" % (w.load_n/1000) if w.contact else "AIR"
		hud.text += "\n%s    %s     flex %d mm     patch %d mm     %d rpm" % [["FL","FR","RL","RR"][i],load_text,roundi(w.deflection_m*1000),roundi(w.patch_length_m*1000),roundi(w.speed_rad_s*60/TAU)]
	if immersion > 0.01:
		hud.text += "\n\nFord     %d cm wheel immersion" % roundi(immersion*100)
	elif absf(car.position.x-18.0) < 4.5 and car.position.z > -64 and car.position.z < -6:
		var depth := 0.0
		for i in 4:
			var w := telemetry[i]
			if w.contact:
				depth = maxf(depth, mud.get_rut_depth(w.contact_point))
		hud.text += "\n\nGround     %d mm under tyres     Backspace  Restore bed" % roundi(depth*1000)
	stats.text = "W  Throttle      S  Brake      A / D  Steer      Space  Handbrake\n1–3  Lanes      4  Soil      Q / E  Shift      T  Drivetrain      C  Camera      R  Restart lane      Esc  Exit"
	stats.text += "\nH  " + ("Return to flat bed      •      Ridge / mud hollow / loose sand" if hill else "Try sloped trail")
