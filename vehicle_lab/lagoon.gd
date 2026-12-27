extends Node3D

# All positions in lab metres. The channel goes straight through lane four.
const SURFACE = preload("res://surface.res")
const CLOUD = preload("res://cloud.res")
const LINE := -0.044
const X0 := 13.5
const Z0 := -102.0
const NX := 99
const NZ := 81
var water := ShaderMaterial.new()
var materials := {}
var rng := RandomNumberGenerator.new()

func daylight(camera: Camera3D):
	rng.seed = 13571
	var atmosphere := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://sky.gdshader")
	sky_material.set_shader_parameter("cloud_map",CLOUD)
	atmosphere.sky_material = sky_material
	atmosphere.process_mode = Sky.PROCESS_MODE_QUALITY
	atmosphere.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = atmosphere
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("accff8")
	env.ambient_light_energy = 0.60
	env.ambient_light_sky_contribution = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.994
	env.tonemap_white = 4.5
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 54
	env.fog_depth_end = 630
	env.fog_depth_curve = 1.04
	env.fog_light_color = Color("a6d7fa")
	env.fog_sky_affect = 0.0
	camera.environment = env
	camera.far = 970
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50,60,0)
	sun.light_color = Color("fff0d1")
	sun.light_energy = 1.74
	sun.shadow_enabled = true
	sun.shadow_bias = 0.085
	sun.shadow_normal_bias = 2.6
	sun.shadow_blur = 1.15
	sun.directional_shadow_max_distance = 76
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	build_ford()
	scenery()

func ground(kind: int) -> ShaderMaterial:
	if not materials.has(kind):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://ground.gdshader")
		mat.set_shader_parameter("detail",SURFACE)
		mat.set_shader_parameter("kind",kind)
		materials[kind] = mat
	return materials[kind]

func bottom(x: float,z: float) -> float:
	var t := -z-62
	var side := smoothstep(13.5,16.15,x)
	var channel := smoothstep(0,10,t)*smoothstep(0,10,40-t)
	var rim := smoothstep(0,3,t)*smoothstep(0,3,40-t)*smoothstep(0,3,62.5-x)
	var radius := Vector2((x-38)*0.87,z+82).length()+0.67*sin(z*0.72)+0.54*cos(x*0.76+z*0.31)
	var sand := smoothstep(14,18,radius)*smoothstep(22,27,x)
	var shore := rim*smoothstep(21,26,x)
	var shoal := 0.30 + 0.019*cos(0.43*z+0.58*x)
	var height := lerpf(-channel*shoal,0.11*sand-1.08*(1.0-smoothstep(6,16,radius)),shore)
	# Match the shoulder height on the open side of the test pad.
	return height*side - 0.02*smoothstep(22.5,24,x) + sand*rim*0.055*sin(x+z*0.6)

func finish(st: SurfaceTool, mat: Material, shadows := true) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = mat
	if not shadows:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return mesh

func cell(st: SurfaceTool, v: int, stride: int):
	for k in [v,v+1,v+stride,v+1,v+1+stride,v+stride]:
		st.add_index(k)

func build_ford():
	var bed := SurfaceTool.new()
	var sheet := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in NZ:
		var z := Z0 + j*0.5
		for i in NX:
			var x := X0 + i*0.5
			var y := bottom(x,z)
			bed.set_uv(Vector2(x,z))
			bed.add_vertex(Vector3(x,y,z))
			# The water only needs a depth interpolation grid. Retain the
			# finer half-metre bottom for tyre contacts and shoreline slopes.
			if i % 2 == 0 and j % 2 == 0:
				sheet.set_uv(Vector2(LINE-y,0))
				sheet.add_vertex(Vector3(x,LINE,z))
				if i > 0 and j > 0:
					const STRIDE := (NX+1) >> 1
					cell(sheet,((j >> 1)-1)*STRIDE+(i >> 1)-1,STRIDE)
			if i > 0 and j > 0:
				cell(bed,j*NX+i-NX-1,NX)
	bed.generate_normals()
	bed.generate_tangents()
	var shore := finish(bed,ground(1),false)
	var body := StaticBody3D.new()
	body.set_meta("tyre_grip",0.70)
	body.set_meta("ford_level",LINE)
	var col := CollisionShape3D.new()
	col.shape = shore.mesh.create_trimesh_shape()
	body.add_child(col)
	add_child(body)
	water.shader = preload("res://water.gdshader")
	water.set_shader_parameter("detail",SURFACE)
	water.set_shader_parameter("cloud_map",CLOUD)
	finish(sheet,water,false)

func ford(car: DriveOnVehicle3D, dt: float) -> float:
	var pos := car.position
	if pos.z > -59 or pos.z < -105 or pos.x < 11 or pos.x > 65:
		if wet:
			water.set_shader_parameter("axles",PackedVector4Array([Vector4.ZERO,Vector4.ZERO]))
			water.set_shader_parameter("wake",0.0)
			wet = false
		return 0.0
	wet = true
	var v := car.linear_velocity
	var speed := Vector2(v.x,v.z)
	var depth := 0.0
	var axles := PackedVector4Array()
	for i in [0,2]:
		var a := car.to_global(car.get_wheel_pose(i).origin)
		var b := car.to_global(car.get_wheel_pose(i+1).origin)
		var mid := (a+b)*0.5
		var d := maxf(0,LINE-mid.y+0.4)
		axles.append(Vector4(mid.x,mid.z,0.5*a.distance_to(b),smoothstep(0.0,0.12,d)))
		depth += d*0.5
	water.set_shader_parameter("axles",axles)
	water.set_shader_parameter("wake",smoothstep(0.4,6,speed.length()))
	water.set_shader_parameter("travel",speed.normalized())
	if depth > 0:
		# Horizontal drag from submerged wheel area, bounded at low speed.
		var drag := minf(car.mass*0.08,dt*500*0.78*minf(0.66,depth)*speed.length())
		car.apply_central_impulse(-Vector3(v.x,0,v.z)*drag)
	return depth

var wet := false

var plants := SurfaceTool.new()
var plant_count := 0
var stone_count := 0
var stones := SurfaceTool.new()

func scenery():
	# Three skyline ribbons. No world streaming or additional simulation.
	var hills := SurfaceTool.new()
	hills.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 247
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var stride := 257
	for layer in 3:
		for j in 14:
			var f := j/13.0
			for i in stride:
				var a := (i%256)*TAU/256.0
				var radius := 63.0+layer*142.0+f*117.0+15*sin(5*a+layer)
				var x := radius*sin(a)
				var z := -80-(radius+122)*cos(a)
				var n := noise.get_noise_2d(x,z)
				var m := noise.get_noise_2d(x*0.33,z*0.33)
				var top := (27.0+layer*26.0)*(0.84+0.36*sin(4*a+layer*1.65)+0.28*cos(7*a)+n*0.57+m*0.62)
				var y := -4.0+maxf(10,top)*smoothstep(0.0,0.60,f)*(1.0-smoothstep(0.69,1,f))
				var tint := Color(0.76,0.96,0.62).lerp(Color(0.105,0.28,0.27),smoothstep(-0.4,0.5,m+n))
				hills.set_color(tint)
				hills.add_vertex(Vector3(x,y,z))
				if i and j:
					var v := (layer*14+j-1)*stride+i-1
					for idx in [v,v+stride,v+1,v+1,v+stride,v+stride+1]:
						hills.add_index(idx)
	hills.generate_normals()
	finish(hills,ground(2),false)
	plants.begin(Mesh.PRIMITIVE_TRIANGLES)
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Boulders and palms at the waterline, leaving the tyre route clear.
	for group in [Vector2(25,-65),Vector2(31,-67),Vector2(24,-97),Vector2(39,-98),Vector2(53,-86),Vector2(49,-69),Vector2(24,-44),Vector2(-21,-83),Vector2(32,-11),Vector2(-24,12),Vector2(30,-131)]:
		for i in 12:
			var p := bank(group+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.2,4.3))
			if p.x > 0 and p.x < 23.6: continue
			var r := rng.randf_range(0.18,1.54)*(1.3 if i==0 else 1.0)
			rock(p,r)
		for i in 3:
			var p := bank(group+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.6,3.5))
			if p.x > 0 and p.x < 23.8 or p.y < -0.10: continue
			palm(p,rng.randf_range(4.6,10.8))
		for i in 64:
			var p := bank(group+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.2,5.6))
			if p.x > 0 and p.x < 23.2 or p.y < -0.10: continue
			tuft(p,rng.randf_range(0.23,0.90))
	for side in [-1,1]:
		for i in 32:
			var x: float = rng.randf_range(38,74)*side
			var z := rng.randf_range(-218,47)
			if side > 0 and absf(z+82)<23: continue
			var p := Vector3(x,-0.04,z)
			var size := rng.randf_range(1.6,4.3)
			rock(p,size)
			if i%2: palm(p+Vector3(0,0,size+1),rng.randf_range(8.0,14.0))
	# Short cover where the cut grass meets the wet bank.
	for i in 180:
		var t := rng.randf_range(0,TAU)
		var p := bank(Vector2(38+18.8*cos(t),-82+16.7*sin(t)))
		if p.y < -0.075 or p.x < 23.7: continue
		tuft(p,rng.randf_range(0.25,0.65))
	stones.generate_normals()
	finish(stones,ground(3))
	var foliage := StandardMaterial3D.new()
	foliage.vertex_color_use_as_albedo = true
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage.roughness = 0.9
	plants.generate_normals()
	finish(plants,foliage)

func bank(p: Vector2) -> Vector3:
	var y := bottom(p.x,p.y) if p.x>=X0 and p.x<62.5 and p.y>=Z0 and p.y<=-62 else -0.02
	return Vector3(p.x,y-0.04,p.y)

func rock(p: Vector3,r: float):
	var start := stone_count
	stone_count += 45
	var yaw := rng.randf()*TAU
	var h := rng.randf_range(0.51,1.08)
	var tone := Color(0.76,0.74,0.68)*rng.randf_range(0.66,1.06)
	for j in 5:
		for i in 9:
			var a := i*TAU/9+yaw
			var radius: float = [0.78,1.02,0.89,0.56,0.002][j]*r*rng.randf_range(0.84,1.14)
			var y: float = [-0.46,0.06,0.47,0.76,0.83][j]*r*h
			stones.set_color(tone*(0.52+0.12*j))
			stones.add_vertex(p+Vector3(cos(a)*radius+y*0.2,y+0.07*r*sin(2*a),sin(a)*radius*0.78))
			if j>0:
				var v := start+(j-1)*9+i
				var b := start+(j-1)*9+(i+1)%9
				for k in [v,b,v+9,b,b+9,v+9]: stones.add_index(k)

func blade(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color):
	var v := plant_count
	plant_count += 4
	plants.set_color(tint)
	for p in [a,b,c,d]: plants.add_vertex(p)
	for k in [0,1,2,2,1,3]: plants.add_index(v+k)

func tuft(p: Vector3,h: float):
	for i in 9:
		var dir := Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)
		var side := dir.cross(Vector3.UP)*h*0.084
		var tip := p+(dir*0.51+Vector3.UP*rng.randf_range(0.27,1.0))*h
		var tint := Color(0.17,0.36,0.031)*rng.randf_range(0.52,1.28)
		blade(p-side,p+side,tip,tip+side*0.04,tint)

func palm(p: Vector3,h: float):
	var lean := Vector3.FORWARD.rotated(Vector3.UP,rng.randf()*TAU)*h*0.22
	var crown := p+Vector3.UP*h+lean
	var a := p
	for j in 9:
		var t := (j+1)/9.0
		var b := p+Vector3.UP*h*t+lean*(1.0-(1.0-t)*(1.0-t))
		var tone := Color(0.241,0.145,0.072)*rng.randf_range(0.72,1.12)
		for i in 7:
			var d := Vector3.FORWARD.rotated(Vector3.UP,i*TAU/7)*h*0.018
			var e := d.rotated(Vector3.UP,TAU/7)
			blade(a+d,a+e,b+d,b+e,tone)
		a = b
	for i in 15:
		var dir := Vector3.FORWARD.rotated(Vector3.UP,2.4*i+p.x)
		var side := dir.cross(Vector3.UP)
		var size := minf(4.35,h*0.47)*rng.randf_range(0.72,1.14)
		var lift := 0.86-i*0.067
		var tone := Color(0.055,0.255,0.039).lerp(Color(0.27,0.46,0.044),rng.randf())*(1.1-i*0.036)
		var previous := crown
		for j in 10:
			var t := (j+1)*0.1
			var next := crown + size*(dir*t*(1.0-0.34*lift)+Vector3.UP*(t*(lift+0.49)-0.93*t*t))
			var width := size*(0.018+0.12*sin(PI*pow(t,0.83)))*rng.randf_range(0.73,1.15)
			for sign_side in [-1,1]:
				var edge: Vector3 = (side*sign_side+dir*0.58-Vector3.UP*0.54)*width
				blade(previous,next,previous+edge,next+edge*0.82-dir*0.018*size,tone*rng.randf_range(0.8,1.04))
			previous = next
