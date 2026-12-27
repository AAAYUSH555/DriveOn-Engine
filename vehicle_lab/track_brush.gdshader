shader_type spatial;
render_mode cull_disabled;
uniform bool has_tracks = false;
uniform sampler2D bends : filter_nearest, repeat_disable;

void vertex() {
	if (has_tracks) {
		int id = int(round(UV.x));
		vec3 bend = texelFetch(bends,ivec2(id % 64,id / 64),0).rgb;
		float height = max(VERTEX.y-UV.y,0.0);
		// Rooted blades fold along the tyre's path, with the tips moving most.
		VERTEX.xz += (bend.rg*2.0-1.0) * (height*bend.b*0.82);
		VERTEX.y -= height*bend.b*0.91;
		NORMAL = normalize(mix(NORMAL,vec3(0,1,0),bend.b*0.8));
	}
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.88;
	SPECULAR = 0.16;
}
