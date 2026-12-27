extends RefCounted
## Single straight recovery line. Only fixed rocks and mature trunks are rated.
const Terrain = preload("res://valley_map.gd")
const LIMIT := 23.0
const MIN_LINE := 1.35
const STALL := 24500.0
const BREAK := 36500.0
const STIFFNESS := 48000.0
const DAMPING := 8200.0

var targets: Array[StaticBody3D] = []
var aims := PackedVector3Array()
var anchor: StaticBody3D
var end := Vector3.ZERO
var hitch := Vector3.ZERO
var rest := 0.0
var tension := 0.0
var pending := false
var note := ""
var until := 0.0
var segments: Array[MeshInstance3D] = []
var obstacle_count := 0

func solid(parent: Node3D, origin: Vector3, hull: PackedVector3Array, aim: Vector3, rated: bool) -> void:
	var body := StaticBody3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = hull
	shape.margin = 0.008
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = origin
	parent.add_child(body)
	obstacle_count += 1
	if rated:
		targets.append(body)
		aims.append(aim)

func setup(parent: Node3D) -> void:
	var rope := CylinderMesh.new()
	rope.height = 1
	rope.top_radius = 0.013
	rope.bottom_radius = 0.013
	rope.radial_segments = 6
	rope.rings = 0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e4a646")
	mat.roughness = 0.75
	rope.material = mat
	for i in 2:
		var part := MeshInstance3D.new()
		part.mesh = rope
		part.visible = false
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(part)
		segments.append(part)

func detach(reason := "") -> void:
	anchor = null
	pending = false
	tension = 0.0
	rest = 0.0
	note = reason
	until = 2.0
	for part in segments: part.visible = false

func hit(car: DriveOnVehicle3D, a: Vector3, b: Vector3) -> Dictionary:
	# Beyond the moving collision window, check the island too.
	var count := ceili(a.distance_to(b)/0.75)
	for i in range(1,count):
		var p := a.lerp(b,float(i)/count)
		if p.y < Terrain.sample_height(p.x,p.z)-0.05: return {}
	var ray := PhysicsRayQueryParameters3D.create(a,b,1,[car.get_rid()])
	return car.get_world_3d().direct_space_state.intersect_ray(ray)

func attach(car: DriveOnVehicle3D) -> void:
	if car.linear_velocity.length()>3.0:
		detach("Slow down to rig the line")
		return
	var best := INF
	for i in aims.size():
		var local := car.to_local(aims[i])
		if absf(local.z)<3.0 or absf(local.x)>absf(local.z)*1.5 or local.length_squared()>729.0: continue
		var mount := Vector3(0,-0.02,-1.87 if local.z<0 else 1.77)
		var origin := car.to_global(mount)
		var dir := (aims[i]-origin).normalized()
		var score := origin.distance_to(aims[i])+absf(local.x)*0.55+(0.0 if local.z<0 else 5.0)
		if score >= best: continue
		var contact := hit(car,origin,aims[i]+dir*0.12)
		if contact.get("collider") != targets[i]: continue
		var distance := origin.distance_to(contact.position)
		if distance<MIN_LINE+0.5 or distance>LIMIT: continue
		best = score
		hitch = mount
		anchor = targets[i]
		end = contact.position
		rest = distance+0.08
	if anchor==null: detach("No clear anchor within 23 m")

func tick(car: DriveOnVehicle3D, dt: float, command: float) -> void:
	until -= dt
	if pending:
		pending = false
		if anchor: detach()
		else: attach(car)
	if anchor==null: return
	var arm := car.global_basis*hitch
	var start := car.global_position+arm
	var distance := start.distance_to(end)
	if distance>LIMIT+1.0 or distance<1.0:
		detach("Line released")
		return
	var dir := (end-start)/distance
	var ray := hit(car,start,end+dir*0.12)
	if ray.get("collider")!=anchor or ray.position.distance_to(end)>0.22:
		detach("Line obstructed")
		return
	var rate := 1.85*maxf(0.0,1.0-tension/STALL) if command>0 else 3.0
	rest = clampf(rest-rate*command*dt,MIN_LINE,LIMIT)
	var closing := (car.linear_velocity+car.angular_velocity.cross(arm)).dot(dir)
	var stretch := distance-rest
	tension = maxf(0.0,STIFFNESS*stretch-DAMPING*closing) if stretch>0 else 0.0
	if tension>BREAK:
		detach("Line overloaded")
		return
	if tension>0:
		car.sleeping = false
		car.apply_force(dir*tension,arm)

func draw(car: DriveOnVehicle3D) -> void:
	if anchor==null: return
	var start := car.to_global(hitch)
	var middle := (start+end)*0.5
	var sag := 0.5*sqrt(maxf(0.0,rest*rest-start.distance_squared_to(end)))
	middle.y -= minf(sag,maxf(0.0,middle.y-Terrain.sample_height(middle.x,middle.z)-0.05))
	for i in 2:
		var a := start if i==0 else middle
		var b := middle if i==0 else end
		var y := (b-a).normalized()
		var x := y.cross(Vector3.UP if absf(y.y)<0.98 else Vector3.RIGHT).normalized()
		segments[i].global_transform = Transform3D(Basis(x,b-a,x.cross(y)),(a+b)*0.5)
		segments[i].visible = true

func label() -> String:
	if anchor:
		return "%s  %.1f m  %.1f kN    K Pull   U Pay out   J Release"%["Front" if hitch.z<0 else "Rear",rest,tension*0.001]
	return note if until>0 and note!="" else "J Winch"
