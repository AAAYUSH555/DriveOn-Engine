extends Node3D
## A static island surrounds a moving, persistent contact grid.
## All shading, physics and water masks are registered in island coordinates.

const ValleyMap = preload("res://valley_map.gd")
const RockBouncerRig = preload("res://rock_bouncer_rig.gd")

const SURFACE := preload("res://surface.res")
const CLOUD := preload("res://cloud.res")
const TEX_GRASS_ALB := preload("res://vehicle_assets/env/forrest_ground_01_diff_1k.jpg")
const TEX_GRASS_NRM := preload("res://vehicle_assets/env/forrest_ground_01_nor_gl_1k.jpg")
const TEX_SAND_ALB := preload("res://vehicle_assets/env/coast_sand_rocks_02_diff_1k.jpg")
const TEX_SAND_NRM := preload("res://vehicle_assets/env/coast_sand_rocks_02_nor_gl_1k.jpg")
const TEX_CLIFF_ALB := preload("res://vehicle_assets/env/cliff_side_diff_1k.jpg")
const TEX_CLIFF_NRM := preload("res://vehicle_assets/env/cliff_side_nor_gl_1k.jpg")
const KESTREL_SCN := preload("res://vehicle_assets/custom/kestrel_4x4.scn")

const WATER_Y := ValleyMap.WATER_Y
const MUD_CENTER := Vector3(18.0, 0.0, -30.0)
const CHUNKS := Vector2i(7, 7) # 21 m x 21 m moving contact window
const HALF_W := 10.5

const GEARS := [-16.0, 0.0, 18.5, 11.2, 6.8, 4.4]
const GEAR_NAMES := ["R", "N", "1", "2", "3", "4"]
const SPLITS := [0.5, 0.0, 1.0]
const DRIVES := ["4WD", "RWD", "FWD"]
const DARK := Color("1b242b")
const AMBER := Color("ed972f")

# RockBouncer exact geometry (from kestrel_4x4.scn + RockBouncerRig.gd)
const RB_RADIUS := 0.5386
const RB_MODEL_Y := -0.905 # settles rest hub at car Y = -0.38 -> RB meter Y = +0.525
const RB_MOUNT_Y := 0.14
const RB_REST := 0.646 # static sag ~0.126 m at 1848 kg / 36000 N/m -> hub Y = -0.38
const RB_TRAVEL := 0.48
const RB_SPRING := 36000.0
const RB_DAMP := 4600.0
const RB_MOUNTS := [
	Vector3(-0.942, RB_MOUNT_Y, -1.658), # FL
	Vector3( 0.942, RB_MOUNT_Y, -1.658), # FR
	Vector3(-0.972, RB_MOUNT_Y,  1.413), # RL
	Vector3( 0.972, RB_MOUNT_Y,  1.413), # RR
]

var water_mask := PackedByteArray()
var flow_data := PackedVector4Array()
var river_level: ImageTexture
var current_speed := 0.0
var substrate := PackedByteArray()
var mud: DriveOnMud3D
var car: DriveOnVehicle3D
var rb_rig: Node3D
var cam := Camera3D.new()
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var water_mat := ShaderMaterial.new()
var static_mat := ShaderMaterial.new()
var patch_mat := ShaderMaterial.new()
var patch_mesh_inst: MeshInstance3D
var rain_drops := MeshInstance3D.new()

var base_tex: ImageTexture
var bed_tex: ImageTexture
var hydro_tex: ImageTexture
var trail_tex: ImageTexture
var last_rev := -1
var grid_sz: Vector2i

var hubs: Array[Node3D] = []
var wheel_rubber_mats: Array[StandardMaterial3D] = []
var wheel_spin := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var shared_mats := {}
var telemetry: Array[Dictionary] = [{}, {}, {}, {}]

var psi := 20
var gear := 2
var drive := 0
var auto_gear := true
var shift_cd := 0.0
var diffs_locked := false
var low_range := false
var view := 0
var rain := false
var drying := false
var fast := false
var status := "Clear"
var weather_clock := 0.0
var sunny_energy := 1.85
var sim_time := 0.0
var cam_shake := 0.0
var cam_pull := 0.0
var cam_yaw := 0.0
var prev_cam_comp := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var cur_throttle := 0.0
var audio := preload("res://car_audio.gd").new()
var rings := PackedVector4Array()
var ring_idx := 0
var last_wheel_ring := PackedFloat32Array([-1, -1, -1, -1])
var last_ring_hit := -10.0
var next_hydro_sync := 0.0
var immersion := 0.0
var display_t := 0.0
var reset_pending := false
var reset_ford := false

var hud := Label.new()
var readout := Label.new()
var stats := Label.new()

# Separate accumulators: palms cast crisp JC2 shadows, low grass/ferns skip shadow pass for speed!
var _palms := SurfaceTool.new()
var _palm_v := 0
var _grass := SurfaceTool.new()
var _grass_v := 0
var brush := preload("res://track_brush.gd").new()
var line := preload("res://recovery_line.gd").new()
var _stones := SurfaceTool.new()
var _stone_v := 0
var _rng := RandomNumberGenerator.new()

func _mat(col: Color) -> StandardMaterial3D:
	if not shared_mats.has(col):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.72
		m.metallic = 0.35 if col == AMBER else 0.0
		shared_mats[col] = m
	return shared_mats[col]

func _apply_terrain_textures(m: ShaderMaterial) -> void:
	m.shader = preload("res://valley_patch.gdshader") if m == patch_mat else preload("res://valley.gdshader")
	m.set_shader_parameter("detail", SURFACE)
	m.set_shader_parameter("tex_grass_alb", TEX_GRASS_ALB)
	m.set_shader_parameter("tex_grass_nrm", TEX_GRASS_NRM)
	m.set_shader_parameter("tex_sand_alb", TEX_SAND_ALB)
	m.set_shader_parameter("tex_sand_nrm", TEX_SAND_NRM)
	m.set_shader_parameter("tex_cliff_alb", TEX_CLIFF_ALB)
	m.set_shader_parameter("tex_cliff_nrm", TEX_CLIFF_NRM)
	m.set_shader_parameter("trail_mask", trail_tex)
	m.set_shader_parameter("river_level",river_level)
	m.set_shader_parameter("bog_center", Vector2(MUD_CENTER.x,MUD_CENTER.z))
	m.set_shader_parameter("win_half", Vector2(HALF_W, HALF_W))

func _setup_sky_and_lighting() -> void:
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://sky.gdshader")
	sky_mat.set_shader_parameter("cloud_map", CLOUD)
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b2d6ff")
	env.ambient_light_energy = 0.62
	env.ambient_light_sky_contribution = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.00
	env.tonemap_white = 4.6
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 85.0
	env.fog_depth_end = 560.0
	env.fog_depth_curve = 1.08
	env.fog_light_color = Color("a2d6fc")
	env.fog_sky_affect = 0.0
	cam.environment = env
	cam.far = 920.0
	cam.fov = 60.0

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 50.0, 0.0)
	sun.light_color = Color("fff2d8")
	sun.light_energy = sunny_energy
	sun.shadow_enabled = true
	sun.shadow_bias = 0.075
	sun.shadow_normal_bias = 2.4
	sun.shadow_blur = 1.1
	sun.directional_shadow_max_distance = 58.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)

# The sea and the ford occupy two basins. Flood only contiguous submerged
# samples. A track below sea level on the other side of a ridge stays inland.
func _map_water() -> void:
	const N := ValleyMap.LUT_N
	const STEP := ValleyMap.LUT_STEP
	const HALF := ValleyMap.LUT_HALF
	var h := ValleyMap._lut_h
	substrate = ValleyMap._lut_mat.duplicate()
	water_mask.resize(N*N)
	water_mask.fill(0)
	var queue := PackedInt32Array()
	for seed in [Vector2(16,10),ValleyMap.LOOP_PTS[2],Vector2(80,10)]:
		var idx := roundi((seed.x+HALF)/STEP)+N*roundi((seed.y+HALF)/STEP)
		if h[idx] < WATER_Y and not water_mask[idx]:
			water_mask[idx] = 255
			queue.push_back(idx)
	var cursor := 0
	while cursor < queue.size():
		var idx := queue[cursor]
		cursor += 1
		for step in [-N,-1,1,N]:
			var adj: int = idx+step
			if adj<0 or adj>=N*N or absi(adj%N-idx%N)>1 or water_mask[adj]!=0:
				continue
			if h[adj] < WATER_Y:
				water_mask[adj] = 255
				queue.push_back(adj)
			else:
				# Include the nearest beach vertex so shallow contacts on a
				# slanted shoreline are gated by actual wheel immersion.
				water_mask[adj] = 128
	for j in N:
		var z := j*STEP-HALF
		for i in N:
			var idx := j*N+i
			var x := i*STEP-HALF
			var hollow := Vector2((x-MUD_CENTER.x)/8.6,(z-MUD_CENTER.z)/7.2)
			if hollow.length_squared()<1.0:
				substrate[idx] = 0
				water_mask[idx] = 0
			elif water_mask[idx]:
				substrate[idx] = substrate[idx] | 128
				water_mask[idx] = 255

	flow_data = ValleyMap.water.duplicate()
	ValleyMap.Rivers.connect_coast(flow_data,h,water_mask,N,STEP)
	var levels := PackedFloat32Array()
	levels.resize(N*N)
	for k in N*N:
		var sample: Vector4 = flow_data[k]
		levels[k] = sample.y
		if sample.w>0:
			substrate[k] |= 128
	river_level = ImageTexture.create_from_image(Image.create_from_data(N,N,false,Image.FORMAT_RF,levels.to_byte_array()))

func _stream_at(p: Vector3) -> void:
	if mud.stream_ground(p):
		_sync_all_textures()

# Spread a diagonal crossing across physics ticks, one strip at a time.
# Teleports always request the full destination immediately.
func _follow_vehicle() -> void:
	var focus := car.global_position
	var center := mud.get_window_center()
	var dx := absf(focus.x-center.x)
	var dz := absf(focus.z-center.z)
	# Poll even while stopped so a late prefetch after a teleport can be replaced.
	if maxf(dx,dz)<3.0 and minf(dx,dz)>1.65:
		if dx>dz:
			focus.z = center.z
		else:
			focus.x = center.x
	_stream_at(focus)

func _build_deformable_ground() -> void:
	ValleyMap.bake_lut()
	trail_tex = ValleyMap.make_trail_texture()

	mud = DriveOnMud3D.new()
	mud.name = "ValleyGround"
	_map_water()
	# Native C++ LUT ground sampler (zero GDScript callbacks during chunk shifts!)
	mud.configure_ground_lut(
		ValleyMap._lut_h, substrate,
		Vector2i(ValleyMap.LUT_N, ValleyMap.LUT_N),
		Vector2(ValleyMap.LUT_SIZE, ValleyMap.LUT_SIZE),
		CHUNKS, WATER_Y - 0.10
	)
	add_child(mud)
	var spawn: Vector2 = ValleyMap.LOOP_PTS[0]
	mud.stream_ground(Vector3(spawn.x,0,spawn.y))
	grid_sz = mud.get_grid_size()

	var patch_plane := PlaneMesh.new()
	patch_plane.size = Vector2(CHUNKS.x * 3.0, CHUNKS.y * 3.0)
	patch_plane.subdivide_width = grid_sz.x - 2
	patch_plane.subdivide_depth = grid_sz.y - 2

	_apply_terrain_textures(patch_mat)
	var altitude := Image.create_from_data(ValleyMap.LUT_N,ValleyMap.LUT_N,false,Image.FORMAT_RF,ValleyMap._lut_h.to_byte_array())
	patch_mat.set_shader_parameter("island_height", ImageTexture.create_from_image(altitude))

	patch_mesh_inst = MeshInstance3D.new()
	patch_mesh_inst.mesh = preload("res://ground_detail.gd").make(patch_plane)
	patch_mesh_inst.material_override = patch_mat
	patch_mesh_inst.extra_cull_margin = 75.0
	patch_mesh_inst.position = mud.get_window_center()
	patch_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(patch_mesh_inst)

	_sync_all_textures()

func _sync_base_and_hydro() -> void:
	var b_img := Image.create_from_data(grid_sz.x, grid_sz.y, false, Image.FORMAT_RF, mud.get_base_heights().to_byte_array())
	if base_tex:
		base_tex.update(b_img)
	else:
		base_tex = ImageTexture.create_from_image(b_img)
		patch_mat.set_shader_parameter("base_bed", base_tex)
	_sync_hydro()

func _sync_hydro() -> void:
	var h_img := Image.create_from_data(grid_sz.x, grid_sz.y, false, Image.FORMAT_RGBA8, mud.get_moisture_map())
	if hydro_tex:
		hydro_tex.update(h_img)
	else:
		hydro_tex = ImageTexture.create_from_image(h_img)
		patch_mat.set_shader_parameter("hydrology", hydro_tex)

func _sync_bed() -> void:
	var rev := mud.get_revision()
	if rev == last_rev:
		return
	last_rev = rev
	var d_img := Image.create_from_data(grid_sz.x, grid_sz.y, false, Image.FORMAT_RF, mud.get_heights().to_byte_array())
	if bed_tex:
		bed_tex.update(d_img)
	else:
		bed_tex = ImageTexture.create_from_image(d_img)
		patch_mat.set_shader_parameter("bed", bed_tex)

func _sync_all_textures() -> void:
	var wc := mud.get_window_center()
	patch_mesh_inst.position = wc
	patch_mat.set_shader_parameter("window", wc)
	if static_mat.shader:
		static_mat.set_shader_parameter("window", wc)
	_sync_base_and_hydro()
	last_rev = -1
	_sync_bed()

func _build_island_and_water() -> void:
	ValleyMap.bake_lut()
	const N := ValleyMap.LUT_N # 161x161 exact match with valley_lut.dat!
	const STEP := ValleyMap.LUT_STEP
	const HALF := ValleyMap.LUT_HALF

	# Distant terrain uses the original height samples.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N:
		var z := -HALF + float(j) * STEP
		for i in N:
			var x := -HALF + float(i) * STEP
			var y := ValleyMap._lut_h[j*N+i]
			st.add_vertex(Vector3(x, y, z))
			if i > 0 and j > 0:
				var v := j * N + i - N - 1
				for k in [v, v + 1, v + N, v + 1, v + 1 + N, v + N]:
					st.add_index(k)
	st.generate_normals()

	_apply_terrain_textures(static_mat)
	static_mat.set_shader_parameter("window", mud.get_window_center())

	var island := MeshInstance3D.new()
	island.mesh = st.commit()
	island.material_override = static_mat
	island.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(island)

	# Keep a coarse island collider for other physics objects and queries.
	# The rig's layer-1 suspension and chassis only see the streamed surface.
	var island_body := StaticBody3D.new()
	island_body.name = "IslandCollider"
	island_body.collision_layer = 2
	island_body.collision_mask = 0
	var terrain := HeightMapShape3D.new()
	terrain.map_width = N
	terrain.map_depth = N
	terrain.map_data = ValleyMap._lut_h
	var shell := CollisionShape3D.new()
	shell.shape = terrain
	shell.scale = Vector3(STEP,1,STEP)
	island_body.add_child(shell)
	add_child(island_body)

	# One stitched water surface from the headwaters to the ocean.
	water_mat.shader = preload("res://water.gdshader")
	water_mat.set_shader_parameter("flow_field",true)
	water_mat.set_shader_parameter("detail", SURFACE)
	water_mat.set_shader_parameter("cloud_map", CLOUD)
	var water_mi := MeshInstance3D.new()
	water_mi.mesh = ValleyMap.Rivers.mesh(flow_data,N,STEP)
	water_mi.material_override = water_mat
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water_mi)

func _build_scenery() -> void:
	_rng.seed = 20261227
	# 1. Dramatic JC2 layered volcanic skyline peaks framing the bay (open east to ocean!)
	var hills := SurfaceTool.new()
	hills.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 907
	noise.frequency = 0.011
	noise.fractal_octaves = 4
	const STRIDE := 193
	for layer in 2:
		for j in 12:
			var f := float(j) / 11.0
			for i in STRIDE:
				var a := float(i % 192) * TAU / 192.0
				var east_open := smoothstep(0.35, 0.88, cos(a))
				var rad := 112.0 + float(layer) * 115.0 + f * 96.0 + 18.0 * sin(4.0 * a + float(layer))
				var x := rad * cos(a)
				var z := rad * sin(a)
				var n := noise.get_noise_2d(x, z)
				var m := noise.get_noise_2d(x * 0.35, z * 0.35)
				var peak := (40.0 + float(layer) * 46.0) * (1.0 - east_open * 0.96)
				peak *= maxf(0.25, 0.88 + 0.42 * sin(3.0 * a + float(layer) * 1.4) + 0.30 * cos(6.0 * a) + n * 0.65 + m * 0.55)
				var y := -5.0 + peak * smoothstep(0.0, 0.55, f) * (1.0 - smoothstep(0.72, 1.0, f))
				var tint := Color(0.66, 0.86, 0.52).lerp(Color(0.14, 0.28, 0.22), smoothstep(-0.35, 0.55, m + n))
				hills.set_color(tint)
				hills.add_vertex(Vector3(x, y, z))
				if i > 0 and j > 0:
					var v := (layer * 12 + j - 1) * STRIDE + i - 1
					for k in [v, v + STRIDE, v + 1, v + 1, v + STRIDE, v + STRIDE + 1]:
						hills.add_index(k)
	hills.generate_normals()
	var peak_mat := ShaderMaterial.new()
	peak_mat.shader = preload("res://valley_rock.gdshader")
	peak_mat.set_shader_parameter("detail", SURFACE)
	peak_mat.set_shader_parameter("tex_cliff_alb", TEX_CLIFF_ALB)
	peak_mat.set_shader_parameter("tex_cliff_nrm", TEX_CLIFF_NRM)
	peak_mat.set_shader_parameter("kind", 2)
	var peaks := MeshInstance3D.new()
	peaks.mesh = hills.commit()
	peaks.material_override = peak_mat
	peaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(peaks)

	# 2. Clustered palms, angular volcanic boulders, arching ferns & drooping tropical grass tufts!
	_palms.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	var placed := 0
	for _attempt in 95:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(15.0, 86.0)
		var gx := cos(ang) * dist - 6.0
		var gz := sin(ang) * dist
		if not ValleyMap.is_clear_for_prop(gx, gz, 8.6):
			continue
		var gy := ValleyMap.sample_height(gx, gz)
		if gy < 0.35 or gy > 26.0:
			continue
		if ValleyMap.sample_normal(gx, gz).y < 0.68:
			continue
		for _p in _rng.randi_range(2, 4):
			var off := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.6, 4.8)
			var px := gx + off.x
			var pz := gz + off.y
			if not ValleyMap.is_clear_for_prop(px, pz, 6.8):
				continue
			var py := ValleyMap.sample_height(px, pz)
			if py < 0.25 or ValleyMap.river_bank(px,pz):
				continue
			_add_palm(Vector3(px, py - 0.16, pz), _rng.randf_range(6.0, 12.8))
			for _ft in 4:
				var foff := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.5, 1.8)
				var fy := ValleyMap.sample_height(px + foff.x, pz + foff.y)
				if fy > 0.22 and not ValleyMap.river_bank(px+foff.x,pz+foff.y):
					_add_fern(Vector3(px + foff.x, fy - 0.04, pz + foff.y), _rng.randf_range(0.65, 1.35))
		for _r in _rng.randi_range(3, 5):
			var roff := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.5, 5.4)
			var rx := gx + roff.x
			var rz := gz + roff.y
			if not ValleyMap.is_clear_for_prop(rx, rz, 6.0):
				continue
			var ry := ValleyMap.sample_height(rx, rz)
			_add_rock(Vector3(rx, ry - 0.10, rz), _rng.randf_range(0.50, 2.35))
		for _t in 28:
			var toff := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.3, 6.8)
			var tx := gx + toff.x
			var tz := gz + toff.y
			if not ValleyMap.is_clear_for_prop(tx, tz, 5.2):
				continue
			var ty := ValleyMap.sample_height(tx, tz)
			if ty < 0.26 or ValleyMap.river_bank(tx,tz) or ValleyMap.sample_normal(tx, tz).y < 0.72:
				continue
			_add_tuft(Vector3(tx, ty - 0.04, tz), _rng.randf_range(0.32, 0.85))
		placed += 1
		if placed >= 42:
			break

	# Dense grounded rim of rocks, ferns & grass hugging the muddy jungle hollow (blends bog seamlessly!)
	for _s in 34:
		var ang := _rng.randf() * TAU
		var sx := MUD_CENTER.x + cos(ang) * _rng.randf_range(7.2, 11.4)
		var sz := MUD_CENTER.z + sin(ang) * _rng.randf_range(6.0, 9.6)
		if not ValleyMap.is_clear_for_prop(sx, sz, 5.0):
			continue
		var sy := ValleyMap.sample_height(sx, sz)
		if sy > -0.05:
			_add_rock(Vector3(sx, sy - 0.08, sz), _rng.randf_range(0.45, 1.55))
			_add_fern(Vector3(sx + _rng.randf_range(-0.8, 0.8), sy - 0.04, sz + _rng.randf_range(-0.8, 0.8)), _rng.randf_range(0.60, 1.15))
			for _gt in 8:
				var tp := Vector2(sx, sz) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.5, 2.2)
				var ty := ValleyMap.sample_height(tp.x, tp.y)
				if ty > 0.06:
					_add_tuft(Vector3(tp.x, ty - 0.04, tp.y), _rng.randf_range(0.28, 0.74))

	# Natural low trailside boulders + ferns framing corners (never blocking driving line)
	for s in range(0, 40, 2):
		var u := float(s) / 4.0
		var pt := ValleyMap._catmull_pt(u)
		var next_pt := ValleyMap._catmull_pt(u + 0.1)
		var fwd := (next_pt - pt).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		for sgn: float in [-1.0, 1.0]:
			if _rng.randf() > 0.65:
				continue
			# Place trailside rocks further back on the right side (+1.0) so marker stakes never clip inside rocks!
			var bp: Vector2 = pt + side * (sgn * _rng.randf_range(6.4 if sgn > 0.0 else 5.5, 8.2))
			var by := ValleyMap.sample_height(bp.x, bp.y)
			if by > 0.35:
				_add_rock(Vector3(bp.x, by - 0.09, bp.y), _rng.randf_range(0.35, 0.95))
				for _gt in 6:
					var tp: Vector2 = bp + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.4, 1.6)
					var ty := ValleyMap.sample_height(tp.x, tp.y)
					if ty > 0.25 and not ValleyMap.river_bank(tp.x,tp.y):
						_add_tuft(Vector3(tp.x, ty - 0.04, tp.y), _rng.randf_range(0.28, 0.68))

	# Volcanic banks along the steep upper chute, outside the driveable ford.
	for side: float in [-1.0,1.0]:
		for i in 10:
			var x := -65.0 + 1.31*i + _rng.randf_range(-0.34,0.34)
			var at := ValleyMap.Rivers.section(ValleyMap.Rivers.RUN,x)
			var z := at.z + side * at.w * _rng.randf_range(0.90,1.19)
			var radius := _rng.randf_range(0.68,1.52)
			_add_rock(Vector3(x,ValleyMap.sample_height(x,z)-radius*0.14,z),radius)
	_stones.generate_normals()
	var rock_mat := ShaderMaterial.new()
	rock_mat.shader = preload("res://valley_rock.gdshader")
	rock_mat.set_shader_parameter("detail", SURFACE)
	rock_mat.set_shader_parameter("tex_cliff_alb", TEX_CLIFF_ALB)
	rock_mat.set_shader_parameter("tex_cliff_nrm", TEX_CLIFF_NRM)
	rock_mat.set_shader_parameter("kind", 3)
	var rock_mi := MeshInstance3D.new()
	rock_mi.mesh = _stones.commit()
	rock_mi.material_override = rock_mat
	add_child(rock_mi)

	_palms.generate_normals()
	var palm_mat := StandardMaterial3D.new()
	palm_mat.vertex_color_use_as_albedo = true
	palm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	palm_mat.roughness = 0.84
	var palm_mi := MeshInstance3D.new()
	palm_mi.mesh = _palms.commit()
	palm_mi.material_override = palm_mat
	add_child(palm_mi)

	_grass.generate_normals()
	var grass_mi := MeshInstance3D.new()
	grass_mi.mesh = _grass.commit()
	grass_mi.material_override = brush.surface()
	grass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass_mi)

	# 3. Clean trail marker stakes around the loop
	var posts := PackedVector3Array()
	var tips := PackedVector3Array()
	for s in range(0, 40, 2):
		var u := float(s) / 4.0
		var pt := ValleyMap._catmull_pt(u)
		var next_pt := ValleyMap._catmull_pt(u + 0.1)
		var fwd := (next_pt - pt).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var side_pt := pt + side * 5.3
		var sy := ValleyMap.sample_height(side_pt.x, side_pt.y)
		if sy > -0.35 and not ValleyMap.river_bank(side_pt.x,side_pt.y):
			posts.append(Vector3(side_pt.x, sy + 0.36, side_pt.y))
			tips.append(Vector3(side_pt.x, sy + 0.72, side_pt.y))
	_marker_batch(posts, Vector3(0.11, 0.80, 0.11), DARK)
	_marker_batch(tips, Vector3(0.125, 0.12, 0.125), AMBER)

func _marker_batch(pts: PackedVector3Array, sz: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	bm.material = _mat(col)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)

func _quad_palm(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var v := _palm_v
	_palm_v += 4
	_palms.set_color(tint)
	for p in [a, b, c, d]:
		_palms.add_vertex(p)
	for k in [0, 1, 2, 2, 1, 3]:
		_palms.add_index(v + k)

func _quad_grass(a: Vector3, b: Vector3, c: Vector3, d: Vector3, c_bot: Color, c_top: Color, continued := false) -> void:
	# Consecutive segments share the previous tip vertices, bend data and normals.
	var v := _grass_v-2 if continued else _grass_v
	if not continued:
		_grass.set_color(c_bot)
		_grass.add_vertex(a)
		_grass.add_vertex(b)
	_grass_v = v+4
	_grass.set_color(c_top)
	_grass.add_vertex(c)
	_grass.add_vertex(d)
	for k in [0, 1, 2, 2, 1, 3]:
		_grass.add_index(v + k)

func _add_tuft(p: Vector3, h: float) -> void:
	_grass.set_uv(brush.register(p,false))
	# Multi-blade drooping tropical grass bunch with dark-root AO matching jungle turf underneath!
	var base_shade := _rng.randf_range(0.75, 1.15)
	var c_root := Color(0.032, 0.068, 0.014) * base_shade
	var c_mid := Color(0.095, 0.185, 0.030) * base_shade
	var c_tip := Color(0.185, 0.275, 0.048) * base_shade
	for _i in 6:
		var ang := _rng.randf() * TAU
		var dir := Vector3.FORWARD.rotated(Vector3.UP, ang)
		var side := dir.cross(Vector3.UP)
		var w0 := h * 0.075
		var w1 := h * 0.042
		var off := dir * _rng.randf_range(0.0, h * 0.16)
		var root := p + off
		var mid := root + (Vector3.UP * 0.56 + dir * 0.24) * h
		var tip := root + (Vector3.UP * _rng.randf_range(0.68, 0.94) + dir * _rng.randf_range(0.45, 0.72)) * h
		_quad_grass(root - side * w0, root + side * w0, mid - side * w1, mid + side * w1, c_root, c_mid)
		_quad_grass(mid - side * w1, mid + side * w1, tip - side * 0.012, tip + side * 0.012, c_mid, c_tip,true)

func _add_fern(p: Vector3, r: float) -> void:
	p.y = ValleyMap.sample_height(p.x,p.z)-0.04
	_grass.set_uv(brush.register(p,true))
	# Slender 3-segment arching tropical fern blades (never wide flat polygon diamonds!)
	var base_s := _rng.randf_range(0.76, 1.12)
	var c_root := Color(0.020, 0.048, 0.010) * base_s
	var c_mid := Color(0.062, 0.132, 0.022) * base_s
	var c_tip := Color(0.118, 0.215, 0.032) * base_s
	for i in 11:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, float(i) * TAU / 11.0 + _rng.randf_range(-0.18, 0.18))
		var side := dir.cross(Vector3.UP)
		var flen := r * _rng.randf_range(0.62, 1.02)
		var lift := _rng.randf_range(0.45, 0.72)
		var p1 := p + (dir * 0.34 + Vector3.UP * (lift * 0.70)) * flen
		var p2 := p + (dir * 0.70 + Vector3.UP * (lift * 0.80)) * flen
		var p3 := p + (dir * 1.02 + Vector3.UP * (lift * 0.25)) * flen
		var w0 := flen * 0.032
		var w1 := flen * 0.060
		var w2 := flen * 0.038
		_quad_grass(p - side * w0, p + side * w0, p1 - side * w1, p1 + side * w1, c_root, c_mid)
		_quad_grass(p1 - side * w1, p1 + side * w1, p2 - side * w2, p2 + side * w2, c_mid, c_tip * 0.92,true)
		_quad_grass(p2 - side * w2, p2 + side * w2, p3 - side * 0.008, p3 + side * 0.008, c_tip * 0.92, c_tip,true)

func _add_rock(p: Vector3, r: float) -> void:
	# Angular, stratified volcanic boulders (less potato-smooth!)
	var hull := PackedVector3Array()
	var start := _stone_v
	_stone_v += 45
	var yaw := _rng.randf() * TAU
	var h := _rng.randf_range(0.50, 1.05)
	var skew_x := _rng.randf_range(-0.22, 0.22)
	var skew_z := _rng.randf_range(-0.22, 0.22)
	var tone := Color(0.76, 0.72, 0.66) * _rng.randf_range(0.68, 1.04)
	for j in 5:
		for i in 9:
			var a := float(i) * TAU / 9.0 + yaw
			var facet := 0.78 + 0.36 * absf(sin(a * 2.0 + float(j) * 1.1))
			var rad: float = [0.82, 1.06, 0.86, 0.50, 0.02][j] * r * facet * _rng.randf_range(0.86, 1.12)
			var y: float = [-0.46, 0.02, 0.46, 0.74, 0.86][j] * r * h
			_stones.set_color(tone * (0.50 + 0.12 * float(j)))
			var vertex := Vector3(cos(a) * rad + y * skew_x, y + 0.08 * r * sin(3.0 * a), sin(a) * rad * 0.82 + y * skew_z)
			hull.append(vertex)
			_stones.add_vertex(p+vertex)
			if j > 0:
				var v := start + (j - 1) * 9 + i
				var b := start + (j - 1) * 9 + (i + 1) % 9
				for k in [v, b, v + 9, b, b + 9, v + 9]:
					_stones.add_index(k)
	line.solid(self,p,hull,p+Vector3.UP*(r*h*0.55),r*h>0.84)

func _add_palm(p: Vector3, h: float) -> void:
	var lean := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * h * _rng.randf_range(0.14, 0.26)
	var crown := p + Vector3.UP * h + lean
	var trunk := PackedVector3Array()
	var a := p
	for j in 9:
		var t := float(j + 1) / 9.0
		var b := p + Vector3.UP * h * t + lean * (1.0 - (1.0 - t) * (1.0 - t))
		var tone := Color(0.22, 0.135, 0.068) * _rng.randf_range(0.76, 1.12)
		for i in 7:
			var d := Vector3.FORWARD.rotated(Vector3.UP, float(i) * TAU / 7.0) * h * (0.022 - 0.005 * t)
			var e := d.rotated(Vector3.UP, TAU / 7.0)
			if j==0: trunk.append(a-p+d)
			if j<4: trunk.append(b-p+d)
			_quad_palm(a + d, a + e, b + d, b + e, tone)
		a = b
	line.solid(self,p,trunk,p+Vector3.UP*(h/9.0)+lean*(17.0/81.0),true)
	for i in 15:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, 2.4 * float(i) + p.x)
		var side := dir.cross(Vector3.UP)
		var sz := minf(4.6, h * 0.47) * _rng.randf_range(0.76, 1.12)
		var lift := 0.86 - float(i) * 0.065
		var tone := Color(0.045, 0.195, 0.032).lerp(Color(0.195, 0.34, 0.042), _rng.randf()) * (1.08 - float(i) * 0.030)
		var prev := crown
		for j in 8:
			var t := float(j + 1) / 8.0
			var next := crown + sz * (dir * t * (1.0 - 0.34 * lift) + Vector3.UP * (t * (lift + 0.49) - 0.93 * t * t))
			var width := sz * (0.020 + 0.125 * sin(PI * pow(t, 0.83))) * _rng.randf_range(0.78, 1.10)
			for s in [-1, 1]:
				var edge: Vector3 = (side * float(s) + dir * 0.56 - Vector3.UP * 0.54) * width
				_quad_palm(prev, next, prev + edge, next + edge * 0.82 - dir * 0.018 * sz, tone * _rng.randf_range(0.82, 1.04))
			prev = next

func _spawn_car() -> void:
	var sp: Vector2 = ValleyMap.LOOP_PTS[0]
	var np := ValleyMap._catmull_pt(0.18)
	var sy := ValleyMap.sample_height(sp.x, sp.y)

	car = DriveOnVehicle3D.new()
	car.name = "RockBouncer"
	car.set_water_field(flow_data,Vector2i(ValleyMap.LUT_N,ValleyMap.LUT_N),Vector2.ONE*ValleyMap.LUT_SIZE)
	car.collision_mask = 1
	car.mass = 1848.0
	car.inertia = Vector3(2950.0, 3550.0, 1180.0)
	car.continuous_cd = true

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.52, 0.72, 3.60)
	col.shape = box
	col.position = Vector3(0.0, 0.28, -0.05)
	car.add_child(col)

	car.position = Vector3(sp.x, sy + 1.02, sp.y)
	add_child(car)
	car.look_at(Vector3(np.x, sy + 1.02, np.y), Vector3.UP)
	car.add_to_group("driveon_player")

	for i in 4:
		car.setup_wheel(i, RB_MOUNTS[i], RB_RADIUS, 3.6, RB_REST, RB_TRAVEL, RB_SPRING, RB_DAMP)
		car.set_tyre_pressure(i, psi)

	# Native handling tuning: planted rear swaybar, soft front for articulation,
	# engine braking, speed-sensitive steering, and progressive tyre breakaway.
	car.front_anti_roll_n_m = 4500.0
	car.rear_anti_roll_n_m = 9500.0
	car.engine_braking_nm = 68.0
	car.speed_steer_falloff = 0.042
	car.steer_return_rate = 3.2
	car.grip_curve_sharpness = 0.55

	# Mount the real SP ROCKBOUNCER 4X4 (kestrel_4x4.scn) in Blender Z-up mm -> Godot Y-up m!
	var rb_scene := KESTREL_SCN.instantiate() as Node3D
	rb_scene.name = "RockBouncerModel"
	rb_scene.position = Vector3(0.0, RB_MODEL_Y, 0.0)
	rb_scene.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	rb_scene.scale = Vector3(0.001, 0.001, 0.001)
	car.add_child(rb_scene)

	# Move all 4 detailed beadlock crawler wheels onto live DriveOnVehicle3D wheel hubs
	var w_names := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
	for i in 4:
		var pivot := Node3D.new()
		pivot.name = "Hub_" + w_names[i]
		car.add_child(pivot)
		hubs.append(pivot)
		var wn := rb_scene.find_child(w_names[i], false, false) as Node3D
		if wn != null:
			rb_scene.remove_child(wn)
			wn.position = Vector3.ZERO
			wn.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			wn.scale = Vector3(0.001, 0.001, 0.001)
			pivot.add_child(wn)

	# Apply photoreal dusty powdercoat steel, crimson anodized coils, fluted reflector glass & tire rubber
	var rbr := RockBouncerRig.new()
	rbr.name = "RockBouncerRig"
	car.add_child(rbr)
	if rbr.setup_from_model_body(rb_scene):
		rb_rig = rbr
	else:
		push_warning("RockBouncerRig setup failed on kestrel_4x4.scn")

	# Vibrant Rosso Corsa metallic body paint to pop clearly against turquoise water & deep jungle!
	var paint_mi := rb_scene.find_child("RB_paint", true, false) as MeshInstance3D
	if paint_mi != null and paint_mi.mesh != null and paint_mi.mesh.get_surface_count() > 0:
		var pm := paint_mi.mesh.surface_get_material(0) as ShaderMaterial
		if pm != null:
			var pm_dup := pm.duplicate() as ShaderMaterial
			pm_dup.set_shader_parameter("u_paint_color", Color(0.66, 0.062, 0.042))
			pm_dup.set_shader_parameter("u_fresnel_color", Color(0.95, 0.22, 0.09))
			pm_dup.set_shader_parameter("u_metallic", 0.68)
			pm_dup.set_shader_parameter("u_roughness", 0.16)
			paint_mi.material_override = pm_dup

	# Duplicate wheel rubber material per wheel so live mud coating tints tyres individually
	for i in 4:
		var tire_mi := hubs[i].find_child("BobW_tire_rubber_0", true, false) as MeshInstance3D
		if tire_mi != null and tire_mi.material_override is StandardMaterial3D:
			var tm := (tire_mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
			tire_mi.material_override = tm
			wheel_rubber_mats.append(tm)
		else:
			wheel_rubber_mats.append(null)

	# Shadow-pass optimization: skip tiny bolts/rotors/springs/seats/lights/glass (~80% fewer shadow tris!)
	for n in car.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var nm := String(mi.name)
		var pnm := String(mi.get_parent().name) if mi.get_parent() != null else ""
		var keep_shadow := nm in ["RB_paint", "RB_armor", "RB_steel", "RB_exhaust_steel", "BobW_tire_rubber_0", "BobSpare_tire_rubber_0"] or pnm in ["Dyn_front_axle", "Dyn_rear_axle"]
		if not keep_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _setup_rain_and_hud() -> void:
	rings.resize(8)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	for i in 1200:
		var p := Vector3(rng.randf() * 26.0, 11.0 * float(i) / 1200.0, rng.randf() * 26.0)
		for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			st.set_uv(uv)
			st.add_vertex(p)
		for j in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 4 + j)
	rain_drops.mesh = st.commit()
	var rmat := ShaderMaterial.new()
	rmat.shader = preload("res://rain.gdshader")
	rmat.set_shader_parameter("wind_fall", Vector3(0.92, -14.0, 0.38))
	rain_drops.material_override = rmat
	rain_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_drops.extra_cull_margin = 35.0
	rain_drops.visible = false
	cam.add_child(rain_drops)

	var layer := CanvasLayer.new()
	add_child(layer)
	for l in [hud, readout, stats]:
		layer.add_child(l)
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_constant_override("outline_size", 3)
	hud.position = Vector2(22, 18)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.position = Vector2(734, 18)
	readout.size = Vector2(522, 95)
	stats.position = Vector2(22, 636)

func _apply_sky() -> void:
	rain_drops.visible = rain
	sky_mat.set_shader_parameter("shower", 1.0 if rain else 0.0)
	sun.light_energy = sunny_energy * (0.56 if rain else 1.0)
	patch_mat.set_shader_parameter("rain", 1.0 if rain else 0.0)
	static_mat.set_shader_parameter("rain", 1.0 if rain else 0.0)

func _ready() -> void:
	add_child(cam)
	cam.current = true
	_setup_sky_and_lighting()
	_build_deformable_ground()
	_build_island_and_water()
	_build_scenery()
	line.setup(self)
	_spawn_car()
	cam_yaw = car.global_basis.get_euler().y
	add_child(audio)
	_setup_rain_and_hud()
	_update_camera(1.0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.physical_keycode:
		KEY_G:
			rain = not rain
			drying = not rain
			fast = false
			status = "Rain" if rain else "Drying"
			_apply_sky()
		KEY_F:
			rain = false
			fast = not fast
			drying = true
			status = "Drying"
			_apply_sky()
		KEY_5:
			mud.set_soil_preset(0); _sync_hydro(); rain = false; drying = false; fast = false; status = "Dry"; _apply_sky()
		KEY_6:
			mud.set_soil_preset(1); _sync_hydro(); rain = true; drying = false; fast = false; status = "Soaked"; _apply_sky()
		KEY_7:
			mud.set_soil_preset(2); _sync_hydro(); rain = false; drying = false; fast = false; status = "Sun-baked"; _apply_sky()
		KEY_BACKSPACE:
			mud.reset_soil(); _sync_all_textures()
		KEY_F5:
			if mud.save_tracks("user://valley_tracks.drvt") == OK:
				status = "Saved tracks"
			else:
				status = "Track save failed"
		KEY_F9:
			if mud.load_tracks("user://valley_tracks.drvt") == OK:
				_sync_all_textures()
				status = "Loaded tracks"
			else:
				status = "Could not load tracks"
		KEY_MINUS, KEY_KP_SUBTRACT:
			psi = maxi(10, psi - 2)
			for i in 4: car.set_tyre_pressure(i, psi)
		KEY_EQUAL, KEY_KP_ADD:
			psi = mini(54, psi + 2)
			for i in 4: car.set_tyre_pressure(i, psi)
		KEY_B:
			car.mass = 2448.0 if car.mass < 2100 else 1848.0
			car.inertia = Vector3(2950, 3550, 1180) * (car.mass / 1848.0)
		KEY_Q:
			auto_gear = false
			gear = maxi(0, gear - 1)
		KEY_E:
			auto_gear = false
			gear = mini(GEARS.size() - 1, gear + 1)
		KEY_M:
			auto_gear = not auto_gear
		KEY_X:
			diffs_locked = not diffs_locked
			car.front_diff_locked = diffs_locked
			car.rear_diff_locked = diffs_locked
			car.center_diff_locked = diffs_locked
		KEY_SHIFT:
			low_range = not low_range
			car.low_range_enabled = low_range
		KEY_T: drive = (drive + 1) % 3
		KEY_C: view = (view + 1) % 3
		KEY_V: view = 0 if view == 3 else 3
		KEY_J: line.pending = true
		KEY_R, KEY_8:
			reset_ford = event.physical_keycode == KEY_8
			reset_pending = true
		KEY_L: get_tree().change_scene_to_file("res://lab.tscn")
		KEY_ESCAPE: get_tree().quit()

func _lagoon_ford(_dt: float) -> float:
	var depth := car.get_max_water_depth()
	if depth<=0.0 and immersion<=0.0: return 0.0
	var axles := PackedVector4Array()
	var flow := Vector2.ZERO
	var weight := 0.0
	for i in [0,2]:
		var a := car.to_global(car.get_wheel_pose(i).origin)
		var b := car.to_global(car.get_wheel_pose(i+1).origin)
		var mid := (a+b)*0.5
		var d := 0.0
		for wheel: Vector3 in [a,b]:
			var s := car.sample_water(wheel)
			var wet := clampf(s.y-wheel.y+RB_RADIUS,0.0,RB_RADIUS*2.0) if s.w>0 else 0.0
			flow += Vector2(s.x,s.z)*wet
			weight += wet
			d = maxf(d,wet)
		axles.append(Vector4(mid.x,mid.z,0.5*a.distance_to(b),smoothstep(0.0,0.14,d)))
	flow /= maxf(weight,0.001)
	current_speed = flow.length()
	var relative := Vector2(car.linear_velocity.x,car.linear_velocity.z)-flow
	water_mat.set_shader_parameter("axles",axles)
	water_mat.set_shader_parameter("wake",smoothstep(0.2,4.0,relative.length()) if weight>0.0 else 0.0)
	water_mat.set_shader_parameter("travel",relative.normalized())
	return depth

func _physics_process(dt: float) -> void:
	if reset_pending:
		reset_pending = false
		line.detach()
		var sp: Vector2 = Vector2(-47.6,21) if reset_ford else ValleyMap.LOOP_PTS[0]
		var np := sp+Vector2(0.5,1) if reset_ford else ValleyMap._catmull_pt(0.18)
		reset_ford = false
		var sy := ValleyMap.sample_height(sp.x, sp.y)
		car.reset_wheels()
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.global_transform = Transform3D(Basis.IDENTITY, Vector3(sp.x, sy + 1.02, sp.y))
		car.look_at(Vector3(np.x, sy + 1.02, np.y), Vector3.UP)
		car.reset_physics_interpolation()
		gear = 2
		cam_yaw = car.global_basis.get_euler().y
		cam_shake = 0.0
		_update_camera(1.0)
	_follow_vehicle()
	_sync_bed()

	line.tick(car,dt,float(Input.is_physical_key_pressed(KEY_K))-float(Input.is_physical_key_pressed(KEY_U)))
	brush.tick(car,dt)
	immersion = _lagoon_ford(dt)
	var raw_w := float(Input.is_physical_key_pressed(KEY_W))
	var raw_s := float(Input.is_physical_key_pressed(KEY_S))
	var steer := float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
	var handbrake := float(Input.is_physical_key_pressed(KEY_SPACE))
	var fwd_speed := car.linear_velocity.dot(-car.global_basis.z)
	var thr := raw_w
	var brk := raw_s
	if auto_gear:
		shift_cd = maxf(0.0, shift_cd - dt)
		var rpm := car.get_engine_rpm()
		if raw_s > 0.0 and fwd_speed < 0.85:
			gear = 0
			thr = raw_s
			brk = 0.0
		elif raw_w > 0.0 and gear == 0:
			if fwd_speed > -0.85:
				gear = 2
				shift_cd = 0.45
			else:
				thr = 0.0
				brk = raw_w
		elif gear >= 2 and shift_cd <= 0.0 and not low_range:
			if rpm > 4750.0 and gear < GEARS.size() - 1 and raw_w > 0.0:
				gear += 1
				shift_cd = 0.48
			elif rpm < 2050.0 and gear > 2:
				gear -= 1
				shift_cd = 0.35
		elif gear == 0 and raw_s <= 0.0 and absf(fwd_speed) < 0.6:
			gear = 2
	cur_throttle = thr
	car.set_drivetrain(495, GEARS[gear], SPLITS[drive])
	car.set_inputs(thr, brk, steer, handbrake)
	if rain or drying or sim_time-last_ring_hit<4.0:
		weather_clock += dt
		if weather_clock >= 0.2:
			weather_clock -= 0.2
			if mud.advance_weather(2.4 if fast else 0.2, rain, 0.0 if rain or not drying else sun.light_energy / sunny_energy):
				_sync_hydro()

func _wheel_ripple(i: int, st: Dictionary) -> void:
	var rim := absf(st.speed_rad_s) * RB_RADIUS
	var speed := maxf(absf(st.patch_speed), rim * 0.85)
	if speed < 0.06 or sim_time - last_wheel_ring[i] < clampf(0.19 / speed, 0.055, 0.20):
		return
	var p: Vector3 = st.contact_point
	var d: float = mud.soil_at(p).y
	if d <= 0.0005:
		return
	last_wheel_ring[i] = sim_time
	rings[ring_idx] = Vector4(p.x, p.z, sim_time, clampf(sqrt(9.81 * maxf(d, 0.015)) + speed * 0.08, 0.35, 1.8))
	ring_idx = (ring_idx + 1) % 8
	last_ring_hit = sim_time
	if sim_time >= next_hydro_sync:
		next_hydro_sync = sim_time + 0.05
		_sync_hydro()

func _update_camera(dt: float) -> void:
	if view == 3:
		cam.fov = lerpf(cam.fov, 60.0, 1.0 - exp(-8.0 * dt))
		var tgt := car.to_global(Vector3(-0.72, -0.35, -1.55))
		var eye := car.to_global(Vector3(-2.35, 0.05, -2.55))
		var gy := ValleyMap.sample_height(eye.x, eye.z)+mud.soil_at(eye).y
		var surface := car.sample_water(eye)
		if surface.w>0: gy = maxf(gy,surface.y)
		eye.y = maxf(eye.y, gy + 0.32)
		cam.position = eye
		cam.look_at(tgt, Vector3.UP)
		return
	var body := car.global_transform
	var body_yaw := body.basis.get_euler().y
	var vel_flat := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var spd := vel_flat.length()
	var target_yaw := body_yaw
	if view == 0 and spd > 2.5 and car.linear_velocity.dot(-body.basis.z) > 1.2:
		var vel_yaw := atan2(-vel_flat.x, -vel_flat.z)
		target_yaw = lerp_angle(body_yaw, vel_yaw, clampf((spd - 2.5) / 14.0, 0.0, 0.38))
	cam_yaw = lerp_angle(cam_yaw, target_yaw, 1.0 - exp((-6.5 if view == 0 else -12.0) * dt))
	var yaw := Basis(Vector3.UP, cam_yaw)
	var desired_pull := clampf(cur_throttle * 0.45 + spd * 0.032, 0.0, 1.15) if view == 0 else 0.0
	cam_pull = lerpf(cam_pull, desired_pull, 1.0 - exp(-4.5 * dt))
	var offs: Array[Vector3] = [Vector3(0.0, 2.65, 6.85 + cam_pull), Vector3(6.2, 1.35, 0.4), Vector3(-3.3, 0.82, 3.6)]
	var target_pos := body.origin + yaw * offs[view]
	target_pos.y = maxf(target_pos.y, ValleyMap.sample_height(target_pos.x, target_pos.z) + 0.55)
	cam.position = cam.position.lerp(target_pos, 1.0 - exp(-9.0 * dt))
	var water_at_eye := car.sample_water(cam.position)
	if water_at_eye.w>0: cam.position.y = maxf(cam.position.y,water_at_eye.y+0.32)
	cam_shake = lerpf(cam_shake, 0.0, 1.0 - exp(-10.0 * dt))
	var jitter := Vector3(sin(sim_time * 47.0), cos(sim_time * 61.0), 0.0) * (cam_shake * 0.055)
	cam.fov = lerpf(cam.fov, clampf(60.0 + spd * 0.36, 60.0, 69.0) if view == 0 else 60.0, 1.0 - exp(-4.0 * dt))
	cam.look_at(body.origin + yaw * Vector3(0.0, 0.25, -1.7 if view == 0 else 0.0) + jitter, Vector3.UP)

func _process(dt: float) -> void:
	sim_time += dt
	var ws: Array = []
	for i in 4:
		var pose := car.get_wheel_pose(i)
		hubs[i].transform = pose
		var st := car.get_wheel_state(i)
		telemetry[i] = st
		wheel_spin[i] += float(st.speed_rad_s) * dt
		# Exact steer extraction independent of wheel spin around local X!
		var steer_ang := atan2(-pose.basis.x.z, pose.basis.x.x)
		ws.append({
			"front": i < 2,
			"left": i % 2 == 0,
			"hub_local_pos": pose.origin,
			"steer_angle": steer_ang,
			"spin_angle": wheel_spin[i],
		})
		if wheel_rubber_mats[i] != null:
			var coat := clampf(float(st.coating), 0.0, 1.0)
			wheel_rubber_mats[i].albedo_color = Color(1.22, 1.18, 1.12).lerp(Color(0.62, 0.36, 0.20), coat * 0.72)
			wheel_rubber_mats[i].roughness = lerpf(0.90, 0.52, coat * 0.8)
		if st.contact:
			if mud.soil_at(st.contact_point).y > 0.0005:
				_wheel_ripple(i, st)

	if rb_rig != null:
		rb_rig.call("update_rig", ws, 0.0)

	if rain:
		var rm := rain_drops.material_override as ShaderMaterial
		rm.set_shader_parameter("relative_velocity", (Vector3(0.92, -14.0, 0.38) - car.linear_velocity).limit_length(48.0))
		rm.set_shader_parameter("seconds", sim_time)
	if sim_time - last_ring_hit < 1.25:
		patch_mat.set_shader_parameter("impacts", rings)
		patch_mat.set_shader_parameter("seconds", sim_time)

	line.draw(car)
	for i in 4:
		var st_c: Dictionary = telemetry[i]
		var comp := float(st_c.get("compression_m", 0.0)) if st_c.get("contact", false) else 0.0
		var dcomp := absf(comp - prev_cam_comp[i]) / maxf(dt, 0.008)
		prev_cam_comp[i] = comp
		if dcomp > 1.4:
			cam_shake = maxf(cam_shake, clampf((dcomp - 1.4) * 0.22, 0.0, 1.0))
	audio.update_state(car.get_engine_rpm(), cur_throttle, telemetry, immersion, car.linear_velocity.length(), dt)
	_update_camera(dt)
	display_t -= dt
	if display_t > 0.0:
		return
	display_t = 0.08
	var max_rut := 0.0
	var max_w := 0.0
	var max_wet := 0.0
	for w in telemetry:
		if w.get("contact", false):
			var p: Vector3 = w.contact_point
			if absf(p.x-mud.get_window_center().x)<HALF_W and absf(p.z-mud.get_window_center().z)<HALF_W:
				max_rut = maxf(max_rut, mud.get_rut_depth(p))
				for ox in [-0.35, 0.0, 0.35]:
					for oz in [-0.35, 0.0, 0.35]:
						var s := mud.soil_at(p + Vector3(ox, 0.0, oz))
						max_wet = maxf(max_wet, s.x)
						max_w = maxf(max_w, s.y)
	hud.text = "%s%s  %s%s  %d km/h  %d rpm  |  %d FPS\n%d PSI [-/+]  %d kg [B]  Diff:%s [X]  Rut %.0f mm" % [
		DRIVES[drive], " LO" if low_range else "", "A" if auto_gear else "M", GEAR_NAMES[gear],
		roundi(car.linear_velocity.length() * 3.6), roundi(car.get_engine_rpm()),
		roundi(Engine.get_frames_per_second()), psi, roundi(car.mass), "LOCK" if diffs_locked else "OPEN", max_rut * 1000.0
	]
	if immersion > 0.01:
		hud.text += "\nTyres %d cm   Current %.1f m/s   Lift %.1f kN" % [roundi(immersion*100),current_speed,car.get_water_lift()*0.001]
	readout.text = "%s%s  Soil %d%%  Puddle %.1f mm\nG Rain  F Fast sun  5 Dry  6 Soaked  7 Baked" % [
		status, " 12x" if fast else "", roundi(max_wet * 100.0), max_w * 1000.0
	]
	stats.text = line.label()+"    8 River ford\nWASD Drive  Space Brake  M Auto/Man  Q/E Gear  Shift Low  X Diffs  T Drive  C Cam  V Flex  R Reset  Esc"
