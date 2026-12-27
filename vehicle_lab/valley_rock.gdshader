shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform int kind = 2; // 2 = far volcanic peaks, 3 = island boulders

varying vec3 wp;
varying vec3 geom;

void vertex() {
	geom = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 weight = pow(abs(geom), vec3(4.0));
	weight /= max(0.001, dot(weight, vec3(1.0)));
	vec4 a = texture(detail, wp.xz * 0.084);
	if (kind == 2) {
		vec3 rock_alb = texture(tex_cliff_alb, wp.zy * 0.022).rgb * weight.x +
		                texture(tex_cliff_alb, wp.xy * 0.022).rgb * weight.z +
		                texture(tex_cliff_alb, wp.xz * 0.022).rgb * weight.y;
		vec2 tc = texture(detail, wp.zy * 0.038).ba * weight.x +
		          texture(detail, wp.xy * 0.038).ba * weight.z +
		          texture(detail, wp.xz * 0.035).ba * weight.y;
		float cliff = smoothstep(0.13, 0.42, 1.0 - geom.y + 0.30 * (tc.x - 0.5) + 0.14 * (tc.y - 0.5));
		vec3 canopy = mix(vec3(0.018, 0.062, 0.020), vec3(0.095, 0.185, 0.032), tc.x) * COLOR.rgb;
		vec3 basalt = rock_alb * vec3(0.62, 0.58, 0.52);
		ALBEDO = mix(canopy, basalt, cliff) * (0.76 + 0.30 * tc.y);
		ROUGHNESS = 0.94;
	} else {
		vec3 rock_alb = texture(tex_cliff_alb, wp.zy * 0.28).rgb * weight.x +
		                texture(tex_cliff_alb, wp.xy * 0.28).rgb * weight.z +
		                texture(tex_cliff_alb, wp.xz * 0.28).rgb * weight.y;
		vec3 rock_nrm = normalize(texture(tex_cliff_nrm, wp.zy * 0.28).rgb * weight.x +
		                          texture(tex_cliff_nrm, wp.xy * 0.28).rgb * weight.z +
		                          texture(tex_cliff_nrm, wp.xz * 0.28).rgb * weight.y);
		float moss = smoothstep(0.56, 0.88, geom.y + (a.b - 0.5) * 0.35) * smoothstep(0.35, 1.8, wp.y);
		vec3 moss_col = vec3(0.055, 0.135, 0.026);
		float wet = 1.0 - smoothstep(-0.04, 0.24, wp.y);
		ALBEDO = mix(rock_alb * COLOR.rgb * 1.05, moss_col, moss * 0.50) * (1.0 - 0.32 * wet);
		ROUGHNESS = clamp(0.88 - wet * 0.48, 0.28, 0.98);
		NORMAL_MAP = rock_nrm;
		NORMAL_MAP_DEPTH = 0.92;
	}
}
