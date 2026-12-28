extends RefCounted
## Steady, terrain-following open channels. Each survey station defines
## X, surface elevation, Z and half-width in metres, ordered downstream.
const RUN := [
	Vector4(-79,16.1,16,3.7),Vector4(-68,15.5,17,3.9),
	Vector4(-62,13.5,20,3.1),Vector4(-54,5.05,26,3.4),
	Vector4(-49,4.72,27,4.7),Vector4(-44,4.52,28,5.1),
	Vector4(-39,4.32,27,4.6),Vector4(-32,3.78,23,3.5),
	Vector4(-25,2.65,22,4.3),Vector4(-19,1.63,23,4.5),
	Vector4(-12,0.19,21,4.0),Vector4(-8,0,19,5.7),Vector4(3,0,16,9.5)]
const CREEK := [
	Vector4(-39,6.08,-9,3.3),Vector4(-32,4.62,-6,3.15),
	Vector4(-26,3.57,-7,2.8),Vector4(-20,2.48,-4,3.5),
	Vector4(-14,1.14,1,3.0),Vector4(-10,0.08,3,3.5),
	Vector4(-7,0,3,4.8),Vector4(2,0,6,7.5)]

static func section(stations: Array, x: float) -> Vector4:
	for i in range(1,stations.size()):
		var a: Vector4 = stations[i-1]
		var b: Vector4 = stations[i]
		if x<=b.x: return a.lerp(b,clampf((x-a.x)/(b.x-a.x),0,1))
	return stations.back()

static func carve(h: PackedFloat32Array, materials: PackedByteArray, n: int, step: float) -> PackedVector4Array:
	var field := PackedVector4Array()
	field.resize(n*n)
	for run in [RUN,CREEK]:
		var main: bool = run == RUN
		var start: float = run.front().x
		var finish: float = run.back().x
		for i in n:
			var x := (i-0.5*(n-1))*step
			if x<start-4.0 or x>finish: continue
			var bank := section(run,x)
			var tangent := section(run,x+1.6)-section(run,x-1.6)
			var dir := Vector2(3.2,tangent.z).normalized()
			var fall := maxf(0.0,-tangent.y/3.2)
			var width := bank.w
			var ford := 1.0-smoothstep(4.5,11.0,absf(x+44)) if main else 0.0
			var depth := lerpf((0.86 if main else 0.59)+0.16*sin(x*0.5),0.38,ford)
			var head := smoothstep(start-3.0,start+1.0,x)
			var mouth := smoothstep(-9.0,finish,x)
			# Approximate discharge per cross-section. Slow at the banks,
			# accelerate in constrictions and limit velocity on the steep chute.
			var area := maxf(0.8,1.32*width*depth*dir.x)
			var speed := minf(4.8,(4.7 if main else 2.25)/area+sqrt(9.81*fall*depth)*0.92)
			for j in n:
				var z := (j-0.5*(n-1))*step
				var u := absf(z-bank.z)/width
				if u>=1.95: continue
				var idx := j*n+i
				var blend := (1.0-smoothstep(1.18,1.95,u))*head*(1.0-mouth)
				var channel := bank.y-depth*(1.0-minf(2.0,u*u))
				if u>1.0: channel += (u-1.0)*0.34
				# Open the outlet without damming the receiving lagoon.
				if bank.y<=0.01: channel = minf(channel,h[idx])
				h[idx] = lerpf(h[idx],channel,blend)
				var level := bank.y*head*(1.0-smoothstep(1.15,1.9,u))
				var flow := dir*speed*head*(1.0-mouth)*(1.0-smoothstep(0.36,1.06,u))
				if level>0 or flow.length_squared()>0.001:
					field[idx] = Vector4(flow.x,level,flow.y,level-h[idx])
					if level>0 and h[idx]<level+0.14: materials[idx] = 1
	return field

# Fill in the sea and the outlet across the original shallow coastal ford.
# The inland puddle remains exclusively under the soil solver's control.
static func connect_coast(field: PackedVector4Array, heights: PackedFloat32Array, coast: PackedByteArray, n: int, step: float) -> void:
	for j in n:
		var z := (j-0.5*(n-1))*step
		for i in n:
			var k := j*n+i
			var s := field[k]
			if s.y>0: continue
			s.w = -heights[k] if coast[k] else minf(-0.05,-heights[k])
			if coast[k]:
				var x := (i-0.5*(n-1))*step
				var width := 6.5+9.0*smoothstep(0.0,34.0,absf(x-44.0))
				var u := absf(z-(16.0+4.0*sin(0.036*x)))/width
				var flow := smoothstep(-8.0,8.0,x)*(1.0-smoothstep(55.0,88.0,x))*(1.0-smoothstep(0.2,1.05,u))
				s.x += flow*minf(2.3,5.6/(width*maxf(0.38,s.w)))
				s.z += s.x*0.144*cos(0.036*x)
			field[k] = s

# Reuse the terrain grid's diagonal. Drop dry triangles and extend just the
# outside edge into the sea, keeping the channels and coast in one draw.
static func mesh(field: PackedVector4Array, n: int, step: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var size := n+2
	var depths := PackedFloat32Array()
	for j in size:
		for i in size:
			var x := (i-0.5*(size-1))*step
			var z := (j-0.5*(size-1))*step
			var s := Vector4(0,0,0,2.4)
			if i>0 and i<=n and j>0 and j<=n:
				s = field[(j-1)*n+i-1]
			else:
				if i==0 or i>n: x = signf(x)*180.0
				if j==0 or j>n: z = signf(z)*180.0
			st.set_uv(Vector2(s.w,0))
			st.set_uv2(Vector2(s.x,s.z))
			st.add_vertex(Vector3(x,s.y,z))
			depths.append(s.w)
			if i==0 or j==0: continue
			var d := j*size+i
			var a := d-size-1
			var b := a+1
			var c := d-1
			var wet := maxf(depths[b],depths[c])
			if maxf(wet,depths[a])>0:
				st.add_index(a)
				st.add_index(b)
				st.add_index(c)
			if maxf(wet,depths[d])>0:
				st.add_index(b)
				st.add_index(d)
				st.add_index(c)
	return st.commit()
