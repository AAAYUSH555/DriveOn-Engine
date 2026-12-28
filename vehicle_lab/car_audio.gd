extends Node
# Procedural multi-layer off-road audio (engine rumble, tyre slip/mud, water wade, suspension bumps).
# Zero external sound files; silently idles when running headless (Dummy audio driver).

const MIX_RATE := 22050.0
var _player: AudioStreamPlayer
var _pb: AudioStreamGeneratorPlayback
var _active := false

var _phase_a := 0.0
var _phase_b := 0.0
var _lpf_noise := 0.0
var _lpf_mud := 0.0
var _lpf_water := 0.0
var _bump_env := 0.0
var _bump_phase := 0.0
var _prev_comp := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _prev_throttle := 0.0
var _crackle_env := 0.0
var _rng := RandomNumberGenerator.new()

# Smoothed live telemetry written each frame from valley.gd
var rpm := 850.0
var throttle := 0.0
var slip := 0.0
var wetness := 0.0
var immersion := 0.0
var speed := 0.0
var _s_rpm := 850.0
var _s_thr := 0.0

func _ready() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = MIX_RATE
	stream.buffer_length = 0.08
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.volume_db = -7.0
	add_child(_player)
	_player.play()
	_pb = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	_active = _pb != null
	_rng.seed = 907

func update_state(p_rpm: float, p_throttle: float, telemetry: Array, p_immersion: float, p_speed: float, dt: float) -> void:
	if not _active:
		return
	rpm = clampf(p_rpm, 700.0, 6200.0)
	throttle = clampf(p_throttle, 0.0, 1.0)
	if _prev_throttle > 0.45 and throttle < 0.12 and rpm > 2100.0:
		_crackle_env = 1.0
	_prev_throttle = throttle
	immersion = clampf(p_immersion, 0.0, 1.2)
	speed = maxf(0.0, p_speed)

	var max_slip := 0.0
	var wet_sum := 0.0
	var wet_n := 0.0
	for i in mini(4, telemetry.size()):
		var st: Dictionary = telemetry[i]
		if not st.get("contact", false):
			_prev_comp[i] = 0.0
			continue
		var comp := float(st.get("compression_m", 0.0))
		var dcomp := absf(comp - _prev_comp[i]) / maxf(dt, 0.008)
		_prev_comp[i] = comp
		if dcomp > 1.35:
			_bump_env = maxf(_bump_env, clampf((dcomp - 1.35) * 0.28, 0.0, 1.0))
		max_slip = maxf(max_slip, absf(float(st.get("slip_m_s", 0.0))))
		wet_sum += float(st.get("soil_wet", 0.0))
		wet_n += 1.0
	slip = clampf(max_slip / 7.5, 0.0, 1.0)
	wetness = (wet_sum / wet_n) if wet_n > 0.0 else 0.0
	_fill(dt)

func _fill(dt: float) -> void:
	if _pb == null:
		return
	var frames := _pb.get_frames_available()
	if frames <= 0:
		return
	_s_rpm = lerpf(_s_rpm, rpm, 1.0 - exp(-14.0 * dt))
	_s_thr = lerpf(_s_thr, throttle, 1.0 - exp(-10.0 * dt))
	# V8 rock bouncer firing frequency (~4 pulses per rev, slightly uneven lope at idle)
	var base_hz := (_s_rpm / 60.0) * 2.0
	var load_gain := 0.34 + 0.66 * _s_thr
	var inv_rate := 1.0 / MIX_RATE
	var slip_gain := slip * (0.18 + 0.14 * (1.0 - wetness))
	var mud_gain := slip * wetness * 0.28
	var water_gain := clampf(immersion * 1.4, 0.0, 1.0) * clampf(speed / 4.5, 0.0, 1.0) * 0.24

	for _i in frames:
		_phase_a = fmod(_phase_a + base_hz * inv_rate, 1.0)
		_phase_b = fmod(_phase_b + base_hz * 0.503 * inv_rate, 1.0)
		var pa := _phase_a * TAU
		var pb := _phase_b * TAU
		# Layered V8 pulse + mild odd harmonics + asymmetric growl
		var raw_eng := (
			sin(pa) * 0.52 +
			sin(pa * 2.0) * (0.28 + 0.22 * _s_thr) +
			sin(pa * 3.0) * (0.12 + 0.18 * _s_thr) +
			sin(pb) * 0.26 +
			sin(pb * 3.0) * 0.10
		)
		var x := raw_eng * (1.25 + 1.35 * _s_thr)
		var eng := (x / (1.0 + absf(x))) * 0.28 * load_gain
		# Quiet rumble at idle, richer presence at revs
		eng *= 0.65 + 0.35 * clampf((_s_rpm - 850.0) / 3800.0, 0.0, 1.0)

		var n := _rng.randf_range(-1.0, 1.0)
		_lpf_noise = lerpf(_lpf_noise, n, 0.18)
		_lpf_mud = lerpf(_lpf_mud, n, 0.06)
		_lpf_water = lerpf(_lpf_water, n, 0.28)

		var exhaust_pop := 0.0
		if _crackle_env > 0.01:
			_crackle_env *= 0.9995
			if _rng.randf() < 0.004 * _crackle_env:
				exhaust_pop = n * 0.16 * _crackle_env

		var bump := 0.0
		if _bump_env > 0.004:
			_bump_phase = fmod(_bump_phase + 58.0 * inv_rate, 1.0)
			bump = (sin(_bump_phase * TAU) + _lpf_mud * 0.5) * _bump_env * 0.36
			_bump_env *= 0.9986

		var s := eng + (_lpf_noise - _lpf_mud) * slip_gain + _lpf_mud * mud_gain + (_lpf_water - _lpf_mud * 0.5) * water_gain + exhaust_pop + bump
		s = clampf(s, -0.92, 0.92)
		_pb.push_frame(Vector2(s, s))
