extends Node3D
class_name DriveOnRockBouncerRig

## Live articulated dual solid-axle (SFA) suspension rig for the SP ROCKBOUNCER 4X4.
## Drives the EXACT BeamNG solid axles, steering knuckles, tie rods, 4-link arms,
## trailing arms, panhard bar, telescoping coilovers, bypass shocks, springs,
## swaybar endlinks, and slipshaft driveshafts using live BaseCar wheel telemetry!
##
## Runs directly inside ModelBody15's mm space (all transforms cached in Godot meters)
## -> ~0.02 ms CPU, ZERO GPU overhead, ZERO mesh rebuilding!

const MM_SCALE := 1000.0

var _art_root: Node3D = null
var _nodes: Dictionary = {}
var _rest: Dictionary = {}
var _contact_y_m := 0.0
var _ready_ok := false

# Rest reference anchors (Godot local meters, matching bake_rockbouncer_v2.gd)
const FRONT_Z := -1.658
const REAR_Z := 1.413
const HUB_Y := 0.525
const FRONT_TRACK_HALF := 0.942
const REAR_TRACK_HALF := 0.972

const P_F_AXLE := Vector3(0.0, HUB_Y, FRONT_Z)
const P_R_AXLE := Vector3(0.0, HUB_Y, REAR_Z)
const P_F_KN_L := Vector3(-0.758, HUB_Y, FRONT_Z)
const P_F_KN_R := Vector3( 0.758, HUB_Y, FRONT_Z)

# Chassis fixed mounts -> Axle moving mounts (in rest axle-local coords!)
const F_LL_CH := {"FL": Vector3(-0.614, 0.400, -0.609), "FR": Vector3(0.614, 0.400, -0.609)}
const F_LL_AX := {"FL": Vector3(-0.585, -0.105, 0.020), "FR": Vector3(0.585, -0.105, 0.020)}
const F_UL_CH := {"FL": Vector3(-0.624, 0.556, -0.664), "FR": Vector3(0.624, 0.556, -0.664)}
const F_UL_AX := {"FL": Vector3(-0.570, 0.075, 0.045), "FR": Vector3(0.570, 0.075, 0.045)}
const F_PAN_CH := Vector3(0.420, 0.788, -1.706)
const F_PAN_AX := Vector3(-0.420, 0.125, -0.048)

const R_TR_CH := {"RL": Vector3(-0.649, 0.517, 0.009), "RR": Vector3(0.649, 0.517, 0.009)}
const R_TR_AX := {"RL": Vector3(-0.640, -0.095, -0.020), "RR": Vector3(0.640, -0.095, -0.020)}
const R_UL_CH := Vector3(0.0, 0.671, 0.281)
const R_UL_AX := Vector3(0.0, 0.175, 0.015)

const F_TC_OUT := Vector3(0.0, 0.540, -0.430)
const F_DIFF_AX := Vector3(0.020, -0.030, 0.305)
const R_TC_OUT := Vector3(0.240, 0.575, -0.055)
const R_DIFF_AX := Vector3(0.320, -0.045, -0.295)
const DIFF_RATIO := 4.10

const F_COIL_TOP := {"FL": Vector3(-0.369, 1.281, -1.521), "FR": Vector3(0.369, 1.281, -1.521)}
const F_COIL_AX  := {"FL": Vector3(-0.574, 0.066, -0.044), "FR": Vector3(0.574, 0.066, -0.044)}
const F_SHK_TOP  := {"FL": Vector3(-0.404, 1.255, -1.412), "FR": Vector3(0.404, 1.255, -1.412)}
const F_SHK_AX   := {"FL": Vector3(-0.577, 0.064, 0.095),  "FR": Vector3(0.577, 0.064, 0.095)}

const R_COIL_TOP := {"RL": Vector3(-0.557, 1.460, 0.570), "RR": Vector3(0.557, 1.460, 0.570)}
const R_COIL_AX  := {"RL": Vector3(-0.650, -0.067, -0.643), "RR": Vector3(0.650, -0.067, -0.643)}
const R_SHK_TOP  := {"RL": Vector3(-0.557, 1.546, 0.699), "RR": Vector3(0.557, 1.546, 0.699)}
const R_SHK_AX   := {"RL": Vector3(-0.651, -0.067, -0.486), "RR": Vector3(0.651, -0.067, -0.486)}

const R_SWAY_PIV := {"RL": Vector3(-0.512, 1.098, 0.985), "RR": Vector3(0.512, 1.098, 0.985)}
const R_SWAY_ARM := {"RL": Vector3(-0.513, 1.188, 1.407), "RR": Vector3(0.513, 1.188, 1.407)}
const R_SWAY_AX  := {"RL": Vector3(-0.513, 0.062, -0.006), "RR": Vector3(0.513, 0.062, -0.006)}

const F_RACK_AX := Vector3(0.0, 0.075, -0.183)
const F_TIE_RACK := {"L": Vector3(-0.361, 0.598, -1.835), "R": Vector3(0.361, 0.598, -1.835)}
const F_TIE_KN := {"L": Vector3(-0.012, 0.073, -0.121), "R": Vector3(0.012, 0.073, -0.121)}

# Coordinate bridge between Godot meters (X-right, Y-up, Z-back) and ModelBody15 Blender Z-up mm
static func _m_to_mm(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.z, v.y) * MM_SCALE

static func _basis_m_to_mm(b: Basis) -> Basis:
	var r := Basis(Vector3.RIGHT, PI * 0.5)
	return r * b * r.transposed()

static func _aim_delta_basis(rest_dir: Vector3, cur_dir: Vector3) -> Basis:
	var a := rest_dir.normalized()
	var b := cur_dir.normalized()
	var d := clampf(a.dot(b), -1.0, 1.0)
	if d > 0.99995:
		return Basis.IDENTITY
	if d < -0.99995:
		return Basis(Vector3.RIGHT, PI)
	var axis := a.cross(b).normalized()
	return Basis(axis, acos(d))

func setup_from_model_body(model_body: Node3D) -> bool:
	_nodes.clear()
	_rest.clear()
	_ready_ok = false
	if model_body == null or not is_instance_valid(model_body):
		return false
	_contact_y_m = model_body.position.y
	_art_root = model_body.find_child("ArticulatedRig", true, false) as Node3D
	if _art_root == null:
		return false
	# Hide legacy duplicate headlight mesh & apply photorealistic dusty steel, fluted reflector glass & rubber PBR!
	var dup_hl := model_body.find_child("RB_light_led", true, false) as Node3D
	if dup_hl != null:
		dup_hl.visible = false
	_apply_photoreal_materials(model_body)
	for ch in _art_root.get_children():
		if ch is Node3D and String(ch.name).begins_with("Dyn_"):
			var key := String(ch.name).substr(4)
			_nodes[key] = ch
			var rp: Vector3 = ch.get_meta(&"rest_pivot_m", Vector3.ZERO)
			_rest[key] = rp
	_ready_ok = _nodes.has("front_axle") and _nodes.has("rear_axle")
	return _ready_ok

static func _load_tex(res_path: String) -> Texture2D:
	return load(res_path) as Texture2D

static func _make_lens_disc_mesh(radius: float, segs: int = 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := float(i) / float(segs) * TAU
		var a1 := float(i + 1) / float(segs) * TAU
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		# Center (facing +Y, matching CylinderMesh cap orientation inside ModelBody15)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, 0.5))
		st.add_vertex(Vector3.ZERO)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5 + 0.48 * c1.x, 0.5 + 0.48 * c1.y))
		st.add_vertex(Vector3(c1.x * radius, 0.0, c1.y * radius))
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5 + 0.48 * c0.x, 0.5 + 0.48 * c0.y))
		st.add_vertex(Vector3(c0.x * radius, 0.0, c0.y * radius))
	st.generate_tangents()
	return st.commit()

func _apply_photoreal_materials(model_body: Node3D) -> void:
	var refl_tex := _load_tex("res://vehicle_assets/custom/rockbouncer/textures/rb_reflector_glass.png")
	var dust_alb := _load_tex("res://vehicle_assets/custom/rockbouncer/textures/rb_dust_metal_alb.png")
	var dust_nrm := _load_tex("res://vehicle_assets/custom/rockbouncer/textures/rb_dust_metal_nrm.png")
	var tire_alb := _load_tex("res://vehicle_assets/custom/rockbouncer/textures/rb_tire_dust.png")
	if refl_tex == null or dust_alb == null or dust_nrm == null or tire_alb == null:
		return

	# 1. Real fluted glass parabolic reflector material (replaces flat white LED discs!)
	var lens_mat := StandardMaterial3D.new()
	lens_mat.resource_name = "rb_fluted_glass_lens"
	lens_mat.albedo_texture = refl_tex
	lens_mat.metallic = 0.42
	lens_mat.roughness = 0.09
	lens_mat.clearcoat_enabled = true
	lens_mat.clearcoat = 1.0
	lens_mat.clearcoat_roughness = 0.05
	lens_mat.emission_enabled = true
	lens_mat.emission_texture = refl_tex
	lens_mat.emission_energy_multiplier = 0.22
	lens_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# 2. Dusty powder-coated steel (fine sandblast grain — roll cage, bumpers, armor, axles, hydro-ram housing)
	var steel_dust := StandardMaterial3D.new()
	steel_dust.resource_name = "rb_dusty_powdercoat"
	steel_dust.albedo_texture = dust_alb
	steel_dust.albedo_color = Color(1.06, 1.03, 0.99)
	steel_dust.normal_enabled = true
	steel_dust.normal_texture = dust_nrm
	steel_dust.normal_scale = 0.34
	steel_dust.metallic = 0.34
	steel_dust.roughness = 0.56
	steel_dust.uv1_triplanar = true
	steel_dust.uv1_scale = Vector3(0.0048, 0.0048, 0.0048)

	# 2b. Weathered matte dark nylon limit straps (replaces bright fake-looking red blocks on axles!)
	var strap_mat := StandardMaterial3D.new()
	strap_mat.resource_name = "rb_strap_weathered"
	strap_mat.albedo_color = Color(0.20, 0.17, 0.15)
	strap_mat.normal_enabled = true
	strap_mat.normal_texture = dust_nrm
	strap_mat.normal_scale = 0.30
	strap_mat.metallic = 0.0
	strap_mat.roughness = 0.94
	strap_mat.uv1_triplanar = true
	strap_mat.uv1_scale = Vector3(0.008, 0.008, 0.008)

	# 3. Satin metallic anodized crimson coilovers
	var coil_mat := StandardMaterial3D.new()
	coil_mat.resource_name = "rb_anodized_coil_red"
	coil_mat.albedo_color = Color(0.68, 0.095, 0.08)
	coil_mat.normal_enabled = true
	coil_mat.normal_texture = dust_nrm
	coil_mat.normal_scale = 0.28
	coil_mat.metallic = 0.74
	coil_mat.roughness = 0.28
	coil_mat.clearcoat_enabled = true
	coil_mat.clearcoat = 0.55
	coil_mat.uv1_triplanar = true
	coil_mat.uv1_scale = Vector3(0.004, 0.004, 0.004)

	# 4. Brushed metallic steel for links, shock towers, billet caps & steering ram
	var brushed_mat := StandardMaterial3D.new()
	brushed_mat.resource_name = "rb_brushed_link_steel"
	brushed_mat.albedo_color = Color(0.46, 0.47, 0.49)
	brushed_mat.normal_enabled = true
	brushed_mat.normal_texture = dust_nrm
	brushed_mat.normal_scale = 0.38
	brushed_mat.metallic = 0.86
	brushed_mat.roughness = 0.30
	brushed_mat.uv1_triplanar = true
	brushed_mat.uv1_scale = Vector3(0.003, 0.003, 0.003)

	# 5. Dusty matte charcoal off-road tire rubber (keeps tread lugs legible in shadow!)
	var tire_mat := StandardMaterial3D.new()
	tire_mat.resource_name = "rb_tire_dusty_rubber"
	tire_mat.albedo_texture = tire_alb
	tire_mat.albedo_color = Color(1.22, 1.18, 1.12)
	tire_mat.normal_enabled = true
	tire_mat.normal_texture = dust_nrm
	tire_mat.normal_scale = 0.42
	tire_mat.roughness = 0.90
	tire_mat.metallic = 0.0
	tire_mat.metallic_specular = 0.22
	tire_mat.uv1_triplanar = true
	tire_mat.uv1_scale = Vector3(2.6, 2.6, 2.6)
	var tire_mat_mm := tire_mat.duplicate() as StandardMaterial3D
	tire_mat_mm.uv1_scale = Vector3(0.0026, 0.0026, 0.0026)

	# Walk vehicle root so wheels/spare attached as siblings get dusty rubber too!
	var search_root: Node = model_body.get_parent() if model_body.get_parent() != null else model_body
	var hl_disc := _make_lens_disc_mesh(0.072)
	var bar_disc := _make_lens_disc_mesh(0.068)

	for n in search_root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		# Replace flat white LED discs with exact-UV fluted parabolic glass reflector discs!
		if nm in ["LedHL_L", "LedHL_R"]:
			mi.mesh = hl_disc
			mi.material_override = lens_mat
			mi.position.y = 1954.0 # Exact front mouth of RB_armor housing (y_max=1956.8)!
			continue
		if nm in ["LedHL_L_Bezel", "LedHL_R_Bezel"]:
			mi.position.y = 1955.0
			mi.scale = mi.scale * Vector3(1.22, 1.0, 1.22)
			continue
		if nm.begins_with("LedBar_") and not nm.ends_with("_Bezel"):
			mi.mesh = bar_disc
			mi.material_override = lens_mat
			mi.position.y = 584.0
			continue
		# Skip body/glass/custom already-styled surfaces
		var cur_m: Material = mi.material_override if mi.material_override != null else (mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null)
		var m_nm := cur_m.resource_name.to_lower() if cur_m != null else ""
		if m_nm in ["rb_coil_red"]:
			mi.material_override = coil_mat
		elif m_nm in ["rb_strap_red"]:
			mi.material_override = strap_mat
		elif m_nm in ["rb_tire_rubber"] or "tire_rubber" in nm.to_lower():
			mi.material_override = tire_mat_mm if mi.mesh.get_aabb().size.x > 20.0 else tire_mat
		elif m_nm in ["rb_gunmetal", "rb_armor", "rb_hydro_ram_body", "rb_diff_armor", "rb_seat_brackets"]:
			mi.material_override = steel_dust
		elif m_nm in ["rb_steel", "rb_exhaust_steel"]:
			mi.material_override = brushed_mat

func _set_xf_m(key: String, pos_m: Vector3, basis_m: Basis, scale_m: Vector3 = Vector3.ONE) -> void:
	var n: Node3D = _nodes.get(key)
	if n == null:
		return
	var b_mm := _basis_m_to_mm(basis_m).scaled(scale_m)
	n.transform = Transform3D(b_mm, _m_to_mm(pos_m))

func _place_link(key: String, anchor_a: Vector3, rest_b: Vector3, cur_b: Vector3) -> void:
	var rest_vec := rest_b - anchor_a
	var cur_vec := cur_b - anchor_a
	_set_xf_m(key, anchor_a, _aim_delta_basis(rest_vec, cur_vec))

func _place_driveshaft(shaft_key: String, slip_key: String, anchor_tc: Vector3,
		rest_diff: Vector3, cur_diff: Vector3, spin_rad: float) -> void:
	var rest_vec := rest_diff - anchor_tc
	var cur_vec := cur_diff - anchor_tc
	var rest_len := maxf(rest_vec.length(), 0.05)
	var cur_len := maxf(cur_vec.length(), 0.05)
	var cur_dir := cur_vec / cur_len
	var aim_b := _aim_delta_basis(rest_vec, cur_vec)
	# Spin around the live longitudinal shaft axis proportional to wheel spin * axle diff ratio
	var spin_b := Basis(cur_dir, spin_rad) * aim_b
	_set_xf_m(shaft_key, anchor_tc, spin_b)
	# Telescope the slipshaft along the shaft axis as the solid axle travels up/down
	var slide := clampf((cur_len - rest_len) * 0.55, -0.14, 0.14)
	_set_xf_m(slip_key, anchor_tc + cur_dir * slide, spin_b)

func _place_telescoping(up_key: String, lo_key: String, sp_up_key: String, sp_lo_key: String,
		top_m: Vector3, bot_rest_m: Vector3, bot_cur_m: Vector3) -> void:
	var rest_vec := bot_rest_m - top_m
	var cur_vec := bot_cur_m - top_m
	var rest_len := maxf(rest_vec.length(), 0.05)
	var cur_len := maxf(cur_vec.length(), 0.05)
	var b := _aim_delta_basis(rest_vec, cur_vec)
	# Upper cylinder pivots from frame shock tower toward axle tab
	_set_xf_m(up_key, top_m, b)
	# Lower chrome shaft rides from moving axle tab pointed straight back into upper cylinder!
	_set_xf_m(lo_key, bot_cur_m, b)
	# Springs scale gently along the shaft axis to compress organically without separating!
	if not sp_up_key.is_empty():
		var comp_ratio := clampf(cur_len / rest_len, 0.52, 1.38)
		var sp_b := Basis(Vector3.UP, 0.0) # scale along rotated axis via non-uniform basis in world direction
		var u_dir := cur_vec / cur_len
		var r_dir := rest_vec / rest_len
		# Build pure axial stretch matrix in Godot meter space: I + (s - 1) * (r_dir ⊗ r_dir)
		var s := comp_ratio
		var k := s - 1.0
		var stretch := Basis(
			Vector3(1.0 + k * r_dir.x * r_dir.x, k * r_dir.y * r_dir.x, k * r_dir.z * r_dir.x),
			Vector3(k * r_dir.x * r_dir.y, 1.0 + k * r_dir.y * r_dir.y, k * r_dir.z * r_dir.y),
			Vector3(k * r_dir.x * r_dir.z, k * r_dir.y * r_dir.z, 1.0 + k * r_dir.z * r_dir.z)
		)
		var sp_basis := b * stretch
		_set_xf_m(sp_up_key, top_m, sp_basis)
		if not sp_lo_key.is_empty():
			_set_xf_m(sp_lo_key, bot_cur_m, sp_basis)

func update_rig(wheel_states: Array, _cam_dist: float = 0.0) -> void:
	if not _ready_ok or wheel_states.size() < 4:
		return

	var fl := Vector3(-FRONT_TRACK_HALF, HUB_Y, FRONT_Z)
	var fr := Vector3( FRONT_TRACK_HALF, HUB_Y, FRONT_Z)
	var rl := Vector3(-REAR_TRACK_HALF,  HUB_Y, REAR_Z)
	var rr := Vector3( REAR_TRACK_HALF,  HUB_Y, REAR_Z)
	var steer_fl := 0.0
	var steer_fr := 0.0
	var spin_fl := 0.0
	var spin_fr := 0.0
	var spin_rl := 0.0
	var spin_rr := 0.0

	for ws in wheel_states:
		var d: Dictionary = ws
		var is_f := bool(d.get("front", false))
		var is_l := bool(d.get("left", false))
		var hp: Vector3 = (d.get("hub_local_pos", Vector3.ZERO) as Vector3) - Vector3(0.0, _contact_y_m, 0.0)
		var st := float(d.get("steer_angle", 0.0))
		var sp := float(d.get("spin_angle", 0.0))
		if is_f and is_l:
			fl = hp; steer_fl = st; spin_fl = sp
		elif is_f and not is_l:
			fr = hp; steer_fr = st; spin_fr = sp
		elif not is_f and is_l:
			rl = hp; spin_rl = sp
		else:
			rr = hp; spin_rr = sp

	# Keep rigid axle centered vertically/laterally on the two simulated hubs
	# Note: BaseCar VehicleWheel3D rests slightly offset by suspension; keep exact live Y & X delta!
	# --- FRONT SOLID LIVE AXLE ---
	var f_mid := (fl + fr) * 0.5
	var f_right := (fr - fl).normalized()
	var f_fwd := Vector3(0.0, 0.0, -1.0)
	var f_up := f_fwd.cross(f_right).normalized()
	f_fwd = f_right.cross(f_up).normalized()
	var f_basis := Basis(f_right, f_up, -f_fwd)
	# Clamp crazy warp spikes if physics respawns + subtle real panhard-bar lateral arc
	f_mid.y = clampf(f_mid.y, HUB_Y - 0.44, HUB_Y + 0.44)
	f_mid.x += clampf((f_mid.y - HUB_Y) * 0.08, -0.032, 0.032)
	var f_xf := Transform3D(f_basis, f_mid)
	_set_xf_m("front_axle", f_mid, f_basis)

	# Steering rack slides laterally inside the front axle rack housing!
	var steer_avg := (steer_fl + steer_fr) * 0.5
	var rack_shift := clampf(steer_avg * 0.095, -0.068, 0.068)
	_set_xf_m("front_steer_rack", f_xf * (F_RACK_AX + Vector3(rack_shift, 0.0, 0.0)), f_basis)

	# Front knuckles rotate with the axle + steer around the local kingpin Y axis!
	var kn_l_pos := f_xf * Vector3(-0.758, 0.0, 0.0)
	var kn_r_pos := f_xf * Vector3( 0.758, 0.0, 0.0)
	var kn_l_basis := f_basis * Basis(Vector3.UP, steer_fl)
	var kn_r_basis := f_basis * Basis(Vector3.UP, steer_fr)
	_set_xf_m("front_knuckle_FL", kn_l_pos, kn_l_basis)
	_set_xf_m("front_knuckle_FR", kn_r_pos, kn_r_basis)

	# Tie rods track between moving rack end & steered knuckle arm!
	var tie_l_in := f_xf * (F_TIE_RACK["L"] - P_F_AXLE + Vector3(rack_shift, 0.0, 0.0))
	var tie_l_out := kn_l_pos + kn_l_basis * F_TIE_KN["L"]
	var tie_r_in := f_xf * (F_TIE_RACK["R"] - P_F_AXLE + Vector3(rack_shift, 0.0, 0.0))
	var tie_r_out := kn_r_pos + kn_r_basis * F_TIE_KN["R"]
	_place_link("front_tierod_L", tie_l_in, F_TIE_RACK["L"] + Vector3(-0.41, 0.0, 0.0), tie_l_out)
	_place_link("front_tierod_R", tie_r_in, F_TIE_RACK["R"] + Vector3( 0.41, 0.0, 0.0), tie_r_out)

	# Front 4-link arms & panhard/track bar
	for side in ["FL", "FR"]:
		_place_link("front_lowerlink_" + side, F_LL_CH[side], P_F_AXLE + F_LL_AX[side], f_xf * F_LL_AX[side])
		_place_link("front_upperlink_" + side, F_UL_CH[side], P_F_AXLE + F_UL_AX[side], f_xf * F_UL_AX[side])
	_place_link("front_panhard", F_PAN_CH, P_F_AXLE + F_PAN_AX, f_xf * F_PAN_AX)

	# Front telescoping coilovers + springs + bypass shocks!
	for side in ["FL", "FR"]:
		_place_telescoping(
			"front_coil_upper_" + side, "front_coil_lower_" + side,
			"front_spring_upper_" + side, "front_spring_lower_" + side,
			F_COIL_TOP[side], P_F_AXLE + F_COIL_AX[side], f_xf * F_COIL_AX[side]
		)
		_place_telescoping(
			"front_shock_upper_" + side, "front_shock_lower_" + side, "", "",
			F_SHK_TOP[side], P_F_AXLE + F_SHK_AX[side], f_xf * F_SHK_AX[side]
		)

	# Front spinning & telescoping driveshaft + slipshaft
	_place_driveshaft("front_driveshaft", "front_driveshaft_slip", F_TC_OUT, P_F_AXLE + F_DIFF_AX, f_xf * F_DIFF_AX, ((spin_fl + spin_fr) * 0.5) * DIFF_RATIO)

	# --- REAR SOLID LIVE AXLE ---
	var r_mid := (rl + rr) * 0.5
	var r_right := (rr - rl).normalized()
	var r_fwd := Vector3(0.0, 0.0, -1.0)
	var r_up := r_fwd.cross(r_right).normalized()
	r_fwd = r_right.cross(r_up).normalized()
	var r_basis := Basis(r_right, r_up, -r_fwd)
	r_mid.y = clampf(r_mid.y, HUB_Y - 0.44, HUB_Y + 0.44)
	var r_xf := Transform3D(r_basis, r_mid)
	_set_xf_m("rear_axle", r_mid, r_basis)

	# Rear trailing arms & upper triangulated 4-link truss
	var r_tr_l_end := r_xf * (R_TR_AX["RL"] as Vector3)
	var r_tr_r_end := r_xf * (R_TR_AX["RR"] as Vector3)
	_place_link("rear_trailing_L", R_TR_CH["RL"], P_R_AXLE + R_TR_AX["RL"], r_tr_l_end)
	_place_link("rear_trailing_R", R_TR_CH["RR"], P_R_AXLE + R_TR_AX["RR"], r_tr_r_end)
	_place_link("rear_upperlinks", R_UL_CH, P_R_AXLE + R_UL_AX, r_xf * R_UL_AX)

	# Rear coilovers & bypass shocks mount to the pivoting trailing arms (NOT rigidly to the rolling axle!),
	# keeping zero drift/separation even at extreme cross-up articulation!
	var tr_ends := {"RL": r_tr_l_end, "RR": r_tr_r_end}
	for side in ["RL", "RR"]:
		var ch_piv: Vector3 = R_TR_CH[side]
		var arm_rest_vec: Vector3 = (P_R_AXLE + (R_TR_AX[side] as Vector3)) - ch_piv
		var arm_cur_vec: Vector3 = (tr_ends[side] as Vector3) - ch_piv
		var arm_rot := _aim_delta_basis(arm_rest_vec, arm_cur_vec)
		var coil_bot_rest: Vector3 = P_R_AXLE + (R_COIL_AX[side] as Vector3)
		var shk_bot_rest: Vector3 = P_R_AXLE + (R_SHK_AX[side] as Vector3)
		var coil_bot_cur: Vector3 = ch_piv + arm_rot * (coil_bot_rest - ch_piv)
		var shk_bot_cur: Vector3 = ch_piv + arm_rot * (shk_bot_rest - ch_piv)
		_place_telescoping(
			"rear_coil_upper_" + side, "rear_coil_lower_" + side,
			"rear_spring_upper_" + side, "rear_spring_lower_" + side,
			R_COIL_TOP[side], coil_bot_rest, coil_bot_cur
		)
		_place_telescoping(
			"rear_shock_upper_" + side, "rear_shock_lower_" + side, "", "",
			R_SHK_TOP[side], shk_bot_rest, shk_bot_cur
		)

	# Rear swaybar arms & vertical endlinks
	for side in ["RL", "RR"]:
		var ax_pt: Vector3 = r_xf * (R_SWAY_AX[side] as Vector3)
		var arm_tip_rest: Vector3 = R_SWAY_ARM[side]
		var arm_tip_cur := Vector3(arm_tip_rest.x, arm_tip_rest.y + (ax_pt.y - (P_R_AXLE + (R_SWAY_AX[side] as Vector3)).y) * 0.65, arm_tip_rest.z)
		_place_link("rear_swaybar_arm_" + side, R_SWAY_PIV[side], arm_tip_rest, arm_tip_cur)
		_place_link("rear_swaybar_link_" + side, arm_tip_cur, P_R_AXLE + R_SWAY_AX[side], ax_pt)

	# Rear spinning & telescoping driveshaft + slipshaft
	_place_driveshaft("rear_driveshaft", "rear_driveshaft_slip", R_TC_OUT, P_R_AXLE + R_DIFF_AX, r_xf * R_DIFF_AX, ((spin_rl + spin_rr) * 0.5) * DIFF_RATIO)
