extends RefCounted
# Local metres, lane centre at (0,0). The same pure function provides the
# collision samples, procedural surface zones and the static distant silhouette.
static func sample(x: float, z: float) -> Vector2:
	var edge := 1.0-smoothstep(1.7,4.5,absf(x))
	var crest := maxf(0.0,1.0-pow((z-10.0+0.42*x)/16.0,2))
	var banks := smoothstep(1.1,3.2,absf(x))*(1.0-smoothstep(15.0,25.0,absf(z)))
	var pool := maxf(0.0,1.0-pow((z+8.4)/6.7,2)-pow((x+0.15)/3.15,2))
	var h := (2.45*crest*crest+0.45*banks*(1.0+0.36*sin(z*0.88+x))-0.159*pool*pool)*edge
	var zone := z+sin(x*1.7)+0.35*sin(z*0.82+x)
	var kind := 3 if zone>3.5 or zone < -20 else (1 if zone < -13 else 0)
	return Vector2(h,kind)
