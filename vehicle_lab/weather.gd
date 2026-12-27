extends Node
# One low-frequency weather clock for the lab, independent of collision publication.
var bed
var rain := false
var fast := false
var drying := false
var status := "Dry"
var spray := preload("res://spray.gd").new()
var drops := MeshInstance3D.new()
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var sunny_energy: float
var readout := Label.new()
var clock := 0.0
var probe := Vector3(18.83,0,-35)
var monitor := false

func setup(lab,layer):
	bed = lab.mud
	sun = lab.lagoon.find_children("*","DirectionalLight3D",false,false)[0]
	sunny_energy = sun.light_energy
	sky_material = lab.cam.environment.sky.sky_material
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 418
	for i in spray.DROP_COUNT:
		var p := Vector3(rng.randf()*26,11.0*i/spray.DROP_COUNT,rng.randf()*26)
		spray.drops.append(p)
		for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
			st.set_uv(uv)
			st.add_vertex(p)
		for j in [0,1,2,1,3,2]: st.add_index(i*4+j)
	drops.mesh = st.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://rain.gdshader")
	drops.material_override = material
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.extra_cull_margin = 35
	lab.cam.add_child(drops)
	add_child(spray)
	spray.setup(lab)
	layer.add_child(readout)
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.position = Vector2(734,20)
	readout.size = Vector2(522,100)
	readout.add_theme_font_size_override("font_size",16)
	readout.add_theme_constant_override("outline_size",4)
	if lab.hill:
		status = "Hollow"
		sky()
	else:
		preset(0)

func sky():
	drops.visible = rain
	sky_material.set_shader_parameter("shower",1.0 if rain else 0.0)
	sun.light_energy = sunny_energy*(0.53 if rain else 1.0)
	bed.mat.set_shader_parameter("rain",1.0 if rain else 0.0)
	clock = 0.0

func preset(mode: int):
	bed.set_soil_preset(mode)
	bed.sync_water()
	rain = mode == 1
	drying = false
	fast = false
	status = ["Dry","Soaked","Sun-baked"][mode]
	sky()

func toggle_rain():
	rain = not rain
	drying = not rain
	fast = false
	status = "Rain" if rain else "Drying"
	sky()

func handle(key: Key):
	match key:
		KEY_G: toggle_rain()
		KEY_5: preset(0)
		KEY_6: preset(1)
		KEY_7: preset(2)
		KEY_F:
			if rain: toggle_rain()
			fast = not fast
			drying = true
			status = "Drying"
		KEY_P:
			monitor = not monitor
			if monitor:
				var best := 0.0
				for j in 39:
					for i in 61:
						var point := Vector3(18+(i-30)/7.0,0,-35+(j-19)*6.0/7.0)
						var d: float = bed.get_rut_depth(point)
						if d > best:
							probe = point
							best = d
		KEY_BACKSPACE:
			bed.reset_soil()
			bed.sync_water()
		KEY_C, KEY_V, KEY_R, KEY_1, KEY_2, KEY_3, KEY_4: monitor = false

func _physics_process(dt: float):
	spray.step(dt,rain)
	if not rain and not drying and not bed.hill: return
	clock += dt
	if clock + 0.000001 < 0.2: return
	clock -= 0.2
	bed.weather_step(2.4 if fast else 0.2,rain,0.0 if rain or not drying else sun.light_energy/sunny_energy)

func refresh(telemetry: Array[Dictionary]):
	# Report the deepest supported cell or remember the last track after exit.
	var max_depth := 0.0
	if not monitor:
		for w in telemetry:
			if not w.contact: continue
			var depth: float = bed.get_rut_depth(w.contact_point)
			if depth > max_depth:
				max_depth = depth
				probe = w.contact_point
	var state: Vector3 = bed.soil_at(probe)
	# Check a tight neighborhood around the tyre so adjacent puddle water isn't missed!
	var max_water := state.y
	var max_wet := state.x
	for oz in [-0.28, 0.0, 0.28]:
		for ox in [-0.28, 0.0, 0.28]:
			var s_n: Vector3 = bed.soil_at(probe + Vector3(ox, 0.0, oz))
			max_water = maxf(max_water, s_n.y)
			max_wet = maxf(max_wet, s_n.x)
	var label := status
	if drying and max_wet <= 0.041 and max_water <= 0.0005:
		label = "Sun-baked" if state.z >= 0.98 else "Dry"
	readout.text = "%s%s    Soil %d%%    Puddle %.1f mm" % [label,"  12×" if fast else "",roundi(100*max_wet),1000*max_water]
	readout.text += "\nG  Rain     F  Fast sun     P  Rut camera"
	readout.text += "\n5  Dry     6  Soaked     7  Sun-baked"
	readout.text += "\n%s    Rut %.1f mm    Crust %d%%" % ["Contact" if max_depth > 0 else "Track probe",1000*bed.get_rut_depth(probe),roundi(100*state.z)]
