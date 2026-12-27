shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// XYZ points into the contact plane in spinning wheel space. W is the
// interpolated hub distance to the supporting plane. The rim is a separate rigid mesh.
uniform vec4 patch = vec4(0.0,-1.0,0.0,0.0);
uniform float coating;
uniform sampler2D soil_pattern : filter_linear_mipmap, repeat_enable;
varying vec3 rubber;
varying float shoulder;
void vertex() {
	rubber = VERTEX;
	float r = length(VERTEX.yz);
	shoulder = smoothstep(0.36, 0.393, r);
	if (patch.w > 0.0) {
		float h = dot(VERTEX,patch.xyz);
		float wall = smoothstep(0.235,0.31,r) * (1.0-smoothstep(0.34,0.387,r));
		float bulge = smoothstep(0.12,0.34,h) * wall * max(0.0,0.4-patch.w);
		VERTEX.x += sign(VERTEX.x)*bulge*0.52;
		// Blend into a flat patch, retaining shallow tread grooves at load.
		float inset = min(0.006,max(0.0,0.4-r)*0.4);
		float excess = dot(VERTEX,patch.xyz) - (patch.w-inset-0.0006);
		float blend = clamp(0.5+excess/0.026,0.0,1.0);
		VERTEX -= patch.xyz * (max(excess,blend*excess + 0.013*blend*(1.0-blend)));
		NORMAL = normalize(mix(NORMAL,patch.xyz,blend*max(0.0,dot(NORMAL,patch.xyz))));
	}
}
void fragment() {
	ALBEDO = mix(vec3(0.016,0.020,0.024),vec3(0.028,0.03,0.033),shoulder);
	ROUGHNESS = 0.82;
	SPECULAR = 0.28;
	if (coating>0.001) {
		vec2 uv = rubber.zy + rubber.x*vec2(0.69,0.82);
		vec4 flecks = texture(soil_pattern,uv*1.63);
		float grain = clamp(flecks.b*0.86+flecks.a*0.64-0.25,0.,1.);
		float coverage = smoothstep(0.0,0.34,coating*(0.71+shoulder*0.58)-grain*0.68);
		ALBEDO = mix(ALBEDO,vec3(0.194,0.086,0.032)*(0.54+0.78*grain),coverage);
		ROUGHNESS = mix(0.82,0.55,coverage);
	}
}
