extends RefCounted
## The entire understorey stays in one draw. Each rooted plant has one texel
## with bend direction + compression, updated only for live tyre footprints.
const SIDE := 64
const BIN := 2.0
var roots := PackedVector3Array()
var ferns := PackedByteArray()
var bins := {}
var pixels := Image.create(SIDE,SIDE,false,Image.FORMAT_RGBA8)
var states := ImageTexture.create_from_image(pixels)
var recovering := {}
var broken := {}
var material := ShaderMaterial.new()
var bends_visible := false
var changed := false
var clock := 0.0

func surface() -> ShaderMaterial:
	material.shader = preload("res://track_brush.gdshader")
	material.set_shader_parameter("bends",states)
	return material

func register(p: Vector3, fern: bool) -> Vector2:
	var id := roots.size()
	assert(id < SIDE*SIDE)
	roots.append(p)
	ferns.append(int(fern))
	var key := Vector2i(floori(p.x/BIN),floori(p.z/BIN))
	if not bins.has(key): bins[key] = []
	bins[key].append(id)
	return Vector2(id,p.y)

func press(p: Vector3, heading: Vector2, load_n: float, speed: float) -> void:
	if load_n < 120.0: return
	var key := Vector2i(floori(p.x/BIN),floori(p.z/BIN))
	for z in range(key.y-1,key.y+2):
		for x in range(key.x-1,key.x+2):
			var cell := Vector2i(x,z)
			if not bins.has(cell): continue
			for id: int in bins[cell]:
				var d := roots[id]-p
				if absf(d.y)>0.46 or broken.has(id): continue
				var radius := 0.64 if ferns[id] else 0.46
				var offset := Vector2(d.x,d.z)
				var distance := offset.length()
				if distance >= radius: continue
				var weight := clampf(load_n/3200.0,0.0,1.0)*(1.0-smoothstep(0.17,radius,distance))
				var dir := (heading+offset*0.85).normalized()
				var state := Color(dir.x*0.5+0.5,dir.y*0.5+0.5,weight,1.0)
				if ferns[id] and distance<0.28 and load_n>1800 and speed>1.4:
					state.b = 1.0
					recovering.erase(id)
					broken[id] = true
				else:
					if recovering.has(id) and recovering[id].b>weight: continue
					recovering[id] = state
				pixels.set_pixel(id%SIDE,id>>6,state)
				changed = true

func tick(car: DriveOnVehicle3D, dt: float) -> void:
	clock += dt
	if clock < 0.033: return
	var dt_step := clock
	clock = 0.0
	for id: int in recovering.keys():
		var state: Color = recovering[id]
		state.b = maxf(0.0,state.b-dt_step*(0.18 if ferns[id] else 0.38))
		if state.b<=0: recovering.erase(id)
		else: recovering[id] = state
		pixels.set_pixel(id%SIDE,id>>6,state)
		changed = true
	var v := car.linear_velocity
	var heading := Vector2(v.x,v.z).normalized() if v.length_squared()>0.04 else Vector2(-car.basis.z.x,-car.basis.z.z).normalized()
	for i in 4:
		var wheel := car.get_wheel_state(i)
		if wheel.contact: press(wheel.contact_point,heading,wheel.load_n,v.length())
	if changed:
		var visible_bends := not recovering.is_empty() or not broken.is_empty()
		if visible_bends != bends_visible:
			bends_visible = visible_bends
			material.set_shader_parameter("has_tracks",bends_visible)
		if bends_visible: states.update(pixels)
		changed = false
