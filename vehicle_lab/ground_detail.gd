extends RefCounted
## A single indexed mesh follows the contact window. The physics grid and all
## height textures retain their native resolution, even outside the fine ring.
const STEP := 3 # divides 21 cells per chunk, so coarse vertices stay world aligned
const INNER := 13 # 27 blocks = 11.57 m across the vehicle
const SKIRT := 2 # keep two full blocks at the join with the island

static func fine(x: int, z: int, n: int) -> bool:
	var mid := n >> 1
	return maxi(absi(x-mid),absi(z-mid)) <= INNER or mini(mini(x,z),n-1-maxi(x,z)) < SKIRT

static func quad(indices: PackedInt32Array, v: int, w: int, step: int) -> void:
	var b := v + w*step
	indices.append_array(PackedInt32Array([v,v+step,b,v+step,b+step,b]))

static func make(plane: PlaneMesh) -> Mesh:
	var w := plane.subdivide_width + 2
	if plane.subdivide_depth != w-2 or (w-1)%STEP != 0:
		return plane
	@warning_ignore("integer_division")
	var n := (w-1)/STEP
	if n <= INNER*2 + 2*SKIRT + 1:
		return plane
	var arrays := plane.get_mesh_arrays()
	var indices := PackedInt32Array()
	for z in n:
		for x in n:
			var v := STEP*(z*w+x)
			if fine(x,z,n):
				for j in STEP:
					for i in STEP:
						quad(indices,v+j*w+i,w,1)
				continue
			var split := [fine(x,z-1,n),fine(x+1,z,n),fine(x,z+1,n),fine(x-1,z,n)]
			if not split.has(true):
				quad(indices,v,w,STEP)
				continue
			# Stitch every vertex on a fine neighbour's edge. The fan centre
			# is another real sample rather than a synthetic half-cell.
			var center := v+w+1
			for edge in 4:
				var stride: int = [1,w,-1,-w][edge]
				var step := 1 if split[edge] else STEP
				for k in range(0,STEP,step):
					indices.append_array(PackedInt32Array([center,v,v+step*stride]))
					v += step*stride
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
