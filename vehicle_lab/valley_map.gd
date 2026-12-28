extends RefCounted
## Pure deterministic height & surface sampler for the JC2-inspired Tropical Valley.
## Shared identically by DriveOnMud3D v2 (deformable collision/soil), the static
## island mesh, foliage placement, and trail validation.
##
## Driving loop (~260 m circuit, counter-clockwise around the turquoise cove):
##   Start beach overlook -> sandy cove crossing (shallow turquoise water) ->
##   muddy jungle hollow (rain-filled puddle!) -> curved ridge climb (~9.2 m) ->
##   loose sand wash -> back down to the sunlit lagoon beach.

const WATER_Y := 0.0
const LOOP_PTS := [
	Vector2(0.0, 48.0),     # 0: Start — sunny beach dirt overlook facing the cove!
	Vector2(28.0, 44.0),    # 1: Wide sandy shoreline sweep
	Vector2(44.0, 20.0),    # 2: Into the shallow turquoise lagoon ford!
	Vector2(38.0, -8.0),    # 3: Exiting lagoon onto wet sandy spit
	Vector2(18.0, -30.0),   # 4: Muddy jungle hollow (natural puddle depression)
	Vector2(-10.0, -40.0),  # 5: Deep mud exit climbing into foothills
	Vector2(-38.0, -28.0),  # 6: Ridge climb hairpin
	Vector2(-52.0, -2.0),   # 7: High sunlit scenic ridge (~9.2 m overlook!)
	Vector2(-44.0, 28.0),   # 8: Loose sand descent wash
	Vector2(-24.0, 44.0),   # 9: Return sandy curve into start
]
# Target elevation at each control node (m)
const LOOP_H := [1.45, 0.72, -0.26, 0.42, -0.09, 2.35, 6.20, 9.10, 4.60, 1.85]
# Surface material ID at each control node (0=mud, 1=loose_sand, 2=snow, 3=dirt)
const LOOP_MAT := [3, 1, 1, 1, 0, 0, 3, 3, 1, 3]

static func _hash2(x: float, z: float) -> float:
	var s := sin(x * 127.1 + z * 311.7) * 43758.5453
	return s - floor(s)

static func _noise(x: float, z: float) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var fx := x - ix
	var fz := z - iz
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz)
	var b := _hash2(ix + 1.0, iz)
	var c := _hash2(ix, iz + 1.0)
	var d := _hash2(ix + 1.0, iz + 1.0)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)

static func _fbm(x: float, z: float) -> float:
	return _noise(x, z) * 0.55 + _noise(x * 2.1 + 7.3, z * 2.1 - 4.1) * 0.30 + _noise(x * 4.4 - 2.7, z * 4.4 + 9.2) * 0.15

static var _cache_ok := false
static var _seg_a := PackedVector2Array()
static var _seg_b := PackedVector2Array()
static var _seg_ha := PackedFloat32Array()
static var _seg_hb := PackedFloat32Array()
static var _seg_mat := PackedInt32Array()

static func _ensure_cache() -> void:
	if _cache_ok:
		return
	_cache_ok = true
	var n := LOOP_PTS.size()
	var sub := 4
	var total := n * sub
	var prev_p := _catmull_pt(0.0)
	var prev_h := _catmull_h(0.0)
	for s in range(1, total + 1):
		var u := float(s) / float(sub)
		var cur_p := _catmull_pt(u)
		var cur_h := _catmull_h(u)
		_seg_a.append(prev_p)
		_seg_b.append(cur_p)
		_seg_ha.append(prev_h)
		_seg_hb.append(cur_h)
		_seg_mat.append(LOOP_MAT[int(floorf((float(s - 1) / float(total)) * float(n))) % n])
		prev_p = cur_p
		prev_h = cur_h

static func smooth_loop_query(x: float, z: float) -> Dictionary:
	_ensure_cache()
	var best_d2 := 1.0e12
	var best_h := 0.0
	var best_t := 0.0
	var best_m := 3
	var total := _seg_a.size()
	var p_vec := Vector2(x, z)
	for s in total:
		var a := _seg_a[s]
		var seg := _seg_b[s] - a
		var l2 := seg.length_squared()
		var f := clampf((p_vec - a).dot(seg) / maxf(l2, 0.0001), 0.0, 1.0)
		var d2 := p_vec.distance_squared_to(a + seg * f)
		if d2 < best_d2:
			best_d2 = d2
			best_h = lerpf(_seg_ha[s], _seg_hb[s], f)
			best_t = (float(s) + f) / float(total)
			best_m = _seg_mat[s]
	return {"dist": sqrt(best_d2), "h": best_h, "t": best_t, "mat": best_m}

static func _catmull_pt(u: float) -> Vector2:
	var n := LOOP_PTS.size()
	var i1 := int(floorf(u)) % n
	var i0 := (i1 - 1 + n) % n
	var i2 := (i1 + 1) % n
	var i3 := (i1 + 2) % n
	var t := u - floorf(u)
	var t2 := t * t
	var t3 := t2 * t
	var p0: Vector2 = LOOP_PTS[i0]
	var p1: Vector2 = LOOP_PTS[i1]
	var p2: Vector2 = LOOP_PTS[i2]
	var p3: Vector2 = LOOP_PTS[i3]
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

static func _catmull_h(u: float) -> float:
	var n := LOOP_H.size()
	var i1 := int(floorf(u)) % n
	var i0 := (i1 - 1 + n) % n
	var i2 := (i1 + 1) % n
	var i3 := (i1 + 2) % n
	var t := u - floorf(u)
	var t2 := t * t
	var t3 := t2 * t
	var h0: float = LOOP_H[i0]
	var h1: float = LOOP_H[i1]
	var h2: float = LOOP_H[i2]
	var h3: float = LOOP_H[i3]
	return 0.5 * ((2.0 * h1) + (-h0 + h2) * t + (2.0 * h0 - 5.0 * h1 + 4.0 * h2 - h3) * t2 + (-h0 + 3.0 * h1 - 3.0 * h2 + h3) * t3)

static func _base_land_height(x: float, z: float) -> float:
	# 1. Turquoise lagoon bay nestled in the center-east (+X/+Z opening out to sea!)
	var bay_d := Vector2((x - 16.0) * 0.92, (z - 10.0) * 1.05).length()
	var sea_open := smoothstep(26.0, 95.0, x + maxf(0.0, z - 10.0) * 0.35)
	var n1 := _fbm(x * 0.022 + 3.1, z * 0.022 - 1.7)
	var n2 := _fbm(x * 0.065 - 5.4, z * 0.065 + 2.2)

	# Island shelf rising gently west/north into scenic jungle ridges
	var bay_cut := 1.0 - smoothstep(14.0, 34.0, bay_d + (n1 - 0.5) * 10.0)
	var hill_west := smoothstep(-10.0, -78.0, x) * 20.0
	var hill_north := smoothstep(-18.0, -82.0, z) * 16.5
	var rim_r := Vector2(x + 6.0, z - 4.0).length()
	var amphitheatre := smoothstep(66.0, 128.0, rim_r) * (1.0 - smoothstep(0.15, 0.72, (x + 15.0) / maxf(rim_r, 1.0)) * 0.92) * 28.0

	var base_y := 1.65 + (n1 - 0.42) * 3.4 + (n2 - 0.5) * 0.85
	base_y += (hill_west + hill_north + amphitheatre) * (0.62 + 0.72 * n1)
	# Carve natural turquoise lagoon basin & ocean opening east
	base_y = lerpf(base_y, -1.55 - (n2 - 0.5) * 0.25, bay_cut)
	base_y = lerpf(base_y, -2.4, sea_open * 0.85)
	return base_y

const LUT_N := 161
const LUT_SIZE := 220.0
const LUT_HALF := 110.0
const LUT_STEP := 220.0 / 160.0
const LUT_FILE := "res://valley_lut.dat"
const Rivers = preload("res://valley_rivers.gd")
static var water := PackedVector4Array()

# Both cache paths hold the unmodified island. Carve once in memory so an
# existing valley_lut.dat and a clean checkout produce the same channel bed.
static func _open_channels() -> void:
	water = Rivers.carve(_lut_h,_lut_mat,LUT_N,LUT_STEP)
	_lut_ready = true

static func river_bank(x: float,z: float) -> bool:
	var ix := roundi((x+LUT_HALF)/LUT_STEP)
	var iz := roundi((z+LUT_HALF)/LUT_STEP)
	if ix<0 or iz<0 or ix>=LUT_N or iz>=LUT_N: return false
	var s := water[iz*LUT_N+ix]
	return s.y>0 and s.w > -0.10

static var _lut_ready := false
static var _lut_h := PackedFloat32Array()
static var _lut_mat := PackedByteArray()
static var _lut_trail := PackedByteArray()

static func bake_lut() -> void:
	if _lut_ready:
		return
	if FileAccess.file_exists(LUT_FILE):
		var f := FileAccess.open(LUT_FILE, FileAccess.READ)
		if f != null:
			var n_pts := LUT_N * LUT_N
			_lut_h = f.get_buffer(n_pts * 4).to_float32_array()
			_lut_mat = f.get_buffer(n_pts)
			_lut_trail = f.get_buffer(n_pts)
			if _lut_h.size() == n_pts and _lut_mat.size() == n_pts and _lut_trail.size() == n_pts:
				_open_channels()
				return
	_ensure_cache()
	_lut_h.resize(LUT_N * LUT_N)
	_lut_mat.resize(LUT_N * LUT_N)
	_lut_trail.resize(LUT_N * LUT_N)
	for j in LUT_N:
		var z := -LUT_HALF + float(j) * LUT_STEP
		for i in LUT_N:
			var x := -LUT_HALF + float(i) * LUT_STEP
			var idx := j * LUT_N + i
			var q := smooth_loop_query(x, z)
			var res := _sample_exact_with_q(x, z, q)
			_lut_h[idx] = res.x
			_lut_mat[idx] = int(res.y)
			var tw := 1.0 - smoothstep(3.2, 6.2, float(q.dist))
			_lut_trail[idx] = clampi(int(tw * 255.0 + 0.5), 0, 255)
	var fw := FileAccess.open(LUT_FILE, FileAccess.WRITE)
	if fw != null:
		fw.store_buffer(_lut_h.to_byte_array())
		fw.store_buffer(_lut_mat)
		fw.store_buffer(_lut_trail)
	_open_channels()

static func make_trail_texture() -> ImageTexture:
	bake_lut()
	var img := Image.create_from_data(LUT_N, LUT_N, false, Image.FORMAT_L8, _lut_trail)
	return ImageTexture.create_from_image(img)

static func sample(x: float, z: float) -> Vector2:
	if not _lut_ready:
		bake_lut()
	var u := (x + LUT_HALF) / LUT_STEP
	var v := (z + LUT_HALF) / LUT_STEP
	if u < 0.0 or v < 0.0 or u >= float(LUT_N - 1) or v >= float(LUT_N - 1):
		return Vector2(-2.2, 1.0)
	var ix := int(u)
	var iz := int(v)
	var fx := u - float(ix)
	var fz := v - float(iz)
	var row0 := iz * LUT_N + ix
	var row1 := row0 + LUT_N
	var h0 := lerpf(_lut_h[row0], _lut_h[row0 + 1], fx)
	var h1 := lerpf(_lut_h[row1], _lut_h[row1 + 1], fx)
	var h := lerpf(h0, h1, fz)
	var ni := row0 + (1 if fx > 0.5 else 0) + (LUT_N if fz > 0.5 else 0)
	return Vector2(h, float(_lut_mat[ni]))

static func _sample_exact(x: float, z: float) -> Vector2:
	return _sample_exact_with_q(x, z, smooth_loop_query(x, z))

static func _sample_exact_with_q(x: float, z: float, q: Dictionary) -> Vector2:
	var raw_h := _base_land_height(x, z)
	var d: float = q.dist
	var target_h: float = q.h
	var t_loop: float = q.t

	# Natural undulating trail cross-slope & gentle surface bumps (never a dead-flat paved strip!)
	var bump := (_noise(x * 0.26, z * 0.26) - 0.5) * 0.14
	var trail_mask := 1.0 - smoothstep(3.6, 10.5, d)
	var h := lerpf(raw_h, target_h + bump * (1.0 - smoothstep(1.8, 5.2, d)), trail_mask)

	# Natural shallow puddle basin at the muddy jungle bend (~node 4)
	var mud_d := Vector2((x - 18.0) / 6.2, (z + 30.0) / 4.8).length()
	if mud_d < 1.15:
		var dip := (1.0 - smoothstep(0.0, 1.15, mud_d))
		h -= 0.11 * dip * dip

	# Determine surface material ID (0=mud, 1=loose_sand, 2=snow, 3=dirt)
	var mat := int(q.mat)
	var n_edge := _noise(x * 0.14 + 4.0, z * 0.14 - 2.0) * 1.4
	if d > 4.2 + n_edge:
		# Outside trail: sandy near waterline, lush dirt/grass inland
		mat = 1 if h < 0.65 else 3
	elif h < 0.28 and t_loop > 0.12 and t_loop < 0.42:
		mat = 1 # Lagoon sandy bed
	return Vector2(h, float(mat))

static func sample_height(x: float, z: float) -> float:
	return sample(x, z).x

static func sample_normal(x: float, z: float) -> Vector3:
	var e := 0.45
	var hl := sample_height(x - e, z)
	var hr := sample_height(x + e, z)
	var hd := sample_height(x, z - e)
	var hu := sample_height(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()

static func is_clear_for_prop(x: float, z: float, min_road_dist: float) -> bool:
	return smooth_loop_query(x, z).dist >= min_road_dist
