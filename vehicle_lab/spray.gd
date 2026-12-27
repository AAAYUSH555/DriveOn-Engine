extends Node
const FALL := Vector3(0.92,-14,0.38)
const DROP_COUNT := 1750
const DROP_RATE := DROP_COUNT * 14.0/11.0
var rain_mat: ShaderMaterial
var bed
var drops := PackedVector3Array()
var hit_count := 0
var now := 0.0
var last_eye := Vector3.ZERO
var rings := PackedVector4Array()
var ring := 0
var last_hit := -10.0
var camera: Camera3D
var rain_time := 0.0
var next_drop := 0
var gravity: float

func setup(lab):
	bed = lab.mud
	camera = lab.cam
	gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
	rain_mat = lab.weather.drops.material_override
	rain_mat.set_shader_parameter("wind_fall",FALL)
	rings.resize(8)

func impacts(dt: float):
	rain_time += dt
	# Match the analytical plane crossing of each rendered streak. A drop
	# can only make a ripple if the local water column actually exists.
	var eye := camera.global_position
	while next_drop < rain_time*DROP_RATE:
		var index := next_drop%DROP_COUNT
		var time := next_drop/DROP_RATE
		next_drop += 1
		var q := drops[index]+FALL*time
		q.x = wrapf(q.x,eye.x-13,eye.x+13)
		q.z = wrapf(q.z,eye.z-13,eye.z+13)
		q.y = 0
		var d: float = bed.soil_at(q).y
		if d <= 0.0005: continue
		var y: float = d-bed.get_rut_depth(q)
		q += FALL*(minf(y,0.0)/FALL.y)
		var hit_depth: float = bed.soil_at(q).y
		if hit_depth <= 0.0005: continue
		q.y = hit_depth-bed.get_rut_depth(q)
		rings[ring] = Vector4(q.x-bed.position.x,q.z-bed.position.z,now,sqrt(gravity*hit_depth))
		ring = (ring+1)%8
		last_hit = now
		hit_count += 1

var last_wheel := PackedFloat32Array([-1,-1,-1,-1])
var next_upload := 0.0

func wheel_ring(index: int, state: Dictionary):
	var speed := absf(state.patch_speed)
	if speed<0.06 or now-last_wheel[index]<clampf(0.23/speed,0.072,0.22): return
	var p: Vector3 = state.contact_point
	var depth: float = bed.soil_at(p).y
	if depth<=0.0005: return
	last_wheel[index] = now
	var local: Vector3 = bed.to_local(p)
	rings[ring] = Vector4(local.x,local.z,now,sqrt(gravity*depth))
	ring = (ring+1)%8
	last_hit = now
	if now>=next_upload:
		next_upload = now+0.05
		bed.sync_water()

func step(dt: float,raining: bool):
	now += dt
	if raining: impacts(dt)

func draw(dt: float, raining: bool):
	var eye := camera.global_position
	if raining:
		var relative := FALL-(eye-last_eye)/maxf(dt,0.001)
		rain_mat.set_shader_parameter("relative_velocity",relative.limit_length(48))
		rain_mat.set_shader_parameter("seconds",rain_time)
	last_eye = eye
	if now-last_hit < 0.83:
		bed.mat.set_shader_parameter("impacts",rings)
		bed.mat.set_shader_parameter("seconds",now)
