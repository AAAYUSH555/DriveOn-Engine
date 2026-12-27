extends DriveOnMud3D

const Trail = preload("res://trail.gd")
var hill := false
var grid: Vector2i
var texture: ImageTexture
var last_revision := -1
var water_map: ImageTexture
var mat := ShaderMaterial.new()

func sync_water():
	var image := Image.create_from_data(grid.x,grid.y,false,Image.FORMAT_RGBA8,get_moisture_map())
	if water_map:
		water_map.update(image)
	else:
		water_map = ImageTexture.create_from_image(image)
		mat.set_shader_parameter("hydrology",water_map)

func weather_step(seconds: float, raining: bool, solar: float):
	if advance_weather(seconds,raining,solar):
		sync_water()

func _ready() -> void:
	if hill:
		configure_ground(Trail.sample,Vector2i(3,12),-0.012)
		stream_ground(to_global(Vector3(0,0,9)))
	grid = get_grid_size()
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(9,54)
	plane.subdivide_width = 62
	plane.subdivide_depth = 377
	mat.shader = preload("res://mud.gdshader")
	sync_water()
	mat.set_shader_parameter("cloud_map",preload("res://cloud.res"))
	mat.set_shader_parameter("detail",preload("res://surface.res"))
	_sync()
	mat.set_shader_parameter("bed", texture)
	surface.mesh = terrain_preview(plane) if hill else plane
	mat.set_shader_parameter("window",get_window_center())
	surface.material_override = mat
	surface.extra_cull_margin = 3.0 if hill else 0.3
	add_child(surface)

func _sync() -> void:
	var next := get_revision()
	if next == last_revision:
		return
	last_revision = next
	var image := Image.create_from_data(grid.x,grid.y,false, Image.FORMAT_RF, get_heights().to_byte_array())
	if texture:
		texture.update(image)
	else:
		texture = ImageTexture.create_from_image(image)

# The native bed only requests internal physics processing while dirty.
# Its publish runs before this notification. Coalesce uploads until idle.
func _notification(what: int) -> void:
	if what == NOTIFICATION_INTERNAL_PHYSICS_PROCESS and is_node_ready() and not is_physics_processing_internal():
		_sync()

# Only the undeformed static backdrop extends beyond the simulation window.
# This short course uses one immutable vertex buffer covering both approaches.
func terrain_preview(plane: PlaneMesh) -> ArrayMesh:
	var a := plane.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	colors.resize(v.size())
	var stride := plane.subdivide_width+2
	for i in v.size():
		var s := Trail.sample(v[i].x,v[i].z)
		v[i].y = s.x
		colors[i] = Color(s.y/3.0,0,0)
	for i in v.size():
		var dx := v[i+1 if i%stride<stride-1 else i]-v[i-1 if i%stride else i]
		var dz := v[i+stride if i+stride<v.size() else i]-v[i-stride if i>=stride else i]
		var normal := dz.cross(dx).normalized()
		n[i] = normal if normal.y>0 else -normal
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	return result

func follow(world_pos: Vector3):
	var z := clampf(to_local(world_pos).z,-9.0,9.0)
	if stream_ground(to_global(Vector3(0,0,z))):
		mat.set_shader_parameter("window",get_window_center())
		sync_water()
		_sync()
