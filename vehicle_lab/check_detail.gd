extends SceneTree

func _initialize() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(21,21)
	plane.subdivide_depth = 146
	plane.subdivide_width = 146
	var result := preload("res://ground_detail.gd").make(plane)
	var arrays := result.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var edges := {}
	var bad := 0
	var area := 0.0
	for i in range(0,indices.size(),3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i+1]]
		var c := vertices[indices[i+2]]
		var dy := (c-a).cross(b-a).y
		if dy <= 0: bad += 1
		area += dy*0.5
		for j in 3:
			var x := indices[i+j]
			var y := indices[i+(j+1)%3]
			var key := Vector2i(mini(x,y),maxi(x,y))
			edges[key] = edges.get(key,0)+1
	var border := 0
	for edge: Vector2i in edges:
		var a := vertices[edge.x]
		var b := vertices[edge.y]
		if edges[edge] == 1:
			if not ((is_equal_approx(absf(a.x),10.5) and a.x==b.x) or (is_equal_approx(absf(a.z),10.5) and a.z==b.z)): bad += 1
			border += 1
		elif edges[edge] != 2: bad += 1
		if maxf(absf(a.x),absf(a.z)) < 5.5 and a.distance_to(b) > 0.203: bad += 1
	print("DETAIL triangles ",indices.size()/3," area ",area," boundary ",border," errors ",bad)
	quit(0 if bad==0 and border==588 and absf(area-441)<0.01 and indices.size()<3*30000 else 1)
