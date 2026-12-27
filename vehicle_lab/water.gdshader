shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
#include "daylight.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D coast : filter_nearest, repeat_disable;
uniform bool use_coast = false;
uniform vec4 axles[2];
uniform float wake = 0.0;
uniform vec2 travel;

varying vec3 pos;
varying float hint_depth;
varying float vz;

float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

// Fast dual-layer Voronoi caustic shimmer (Intel UHD-friendly, zero loops > 3x3).
float caustics(vec2 uv) {
	vec2 id = floor(uv);
	vec2 at = fract(uv);
	float min_d = 1.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 off = vec2(float(x), float(y));
			float h = hash21(id + off);
			vec2 pt = off + 0.5 + 0.36 * sin(TIME * 1.15 + 6.2831 * vec2(h, fract(h * 17.3)));
			min_d = min(min_d, length(pt - at));
		}
	}
	return pow(clamp(min_d, 0.0, 1.0), 3.6);
}

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hint_depth = UV.x;
	vec4 view_v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vz = -view_v.z;
}

void fragment() {
	vec2 p = pos.xz;
	if (use_coast && max(abs(p.x),abs(p.y)) < 110.0) {
		ivec2 cell = ivec2(round((p/220.0+0.5)*160.0));
		if (texelFetch(coast,cell,0).r < 0.5) {
			discard;
		}
	}
	float t = TIME;

	// Dual-octave drifting wave normals (smooth organic swells + fine capillary ripples)
	vec4 n1 = texture(detail, p * vec2(0.095, 0.14) + vec2(0.018, -0.024) * t);
	vec4 n2 = texture(detail, p.yx * vec2(0.16, -0.115) + vec2(-0.014, 0.021) * t);
	vec4 n3 = texture(detail, p * 0.38 + vec2(0.028, 0.016) * t);
	vec2 slope = (n1.xy - 0.5) * 0.70 + (n2.yx - 0.5) * 0.55 + (n3.xy - 0.5) * 0.25;

	float disturbance = 0.0;
	if (wake > 0.01) {
		for (int i = 0; i < 2; i++) {
			vec2 v = p - axles[i].xy;
			float back = clamp(-dot(v, travel), 0.0, 3.6);
			float width = abs(dot(v, vec2(-travel.y, travel.x)));
			float dist = abs(width - axles[i].z - back * 0.36);
			dist += abs(dot(v, travel) + back);
			disturbance += axles[i].w * (1.0 - smoothstep(0.02, 0.48, dist)) * (1.0 - back * 0.26);
		}
		disturbance *= wake;
	}

	vec3 n = normalize(vec3(slope.x * 1.15, 3.8, slope.y * 1.15) + vec3(slope.y, 0.0, -slope.x) * disturbance * 3.8);

	// True scene depth below the water surface (handles Godot 4.7 reversed-Z cleanly!)
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	vp.xyz /= max(abs(vp.w), 0.0001);
	float depth_real = max(0.0, (-vp.z) - vz);
	float h = mix(depth_real, max(depth_real, hint_depth), 0.15);

	// Safe shoreline-clamped refraction of real underwater sand, rocks & submerged tyres!
	float refr_amt = clamp(depth_real * 0.032 + disturbance * 0.008, 0.0, 0.020);
	vec2 refr_uv = clamp(SCREEN_UV + n.xz * refr_amt, vec2(0.002), vec2(0.998));
	float raw_d2 = texture(depth_tex, refr_uv).r;
	vec4 vp2 = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, raw_d2, 1.0);
	vp2.xyz /= max(abs(vp2.w), 0.0001);
	float d_refr = (-vp2.z) - vz;
	if (d_refr < 0.0 || d_refr > 250.0) {
		refr_uv = SCREEN_UV;
		d_refr = depth_real;
	}
	vec3 bed_col = texture(screen_tex, refr_uv).rgb;

	// Beer-Lambert tropical lagoon absorption: crystal clear aqua -> turquoise -> deep cobalt sea
	float shallow = clamp(d_refr, 0.0, 6.0);
	vec3 transmit = exp(-shallow * vec3(1.85, 0.42, 0.24));
	float deep = smoothstep(0.35, 3.2, h);
	vec3 scatter = mix(vec3(0.022, 0.34, 0.31), vec3(0.003, 0.068, 0.22), deep);

	// Animated sunlit underwater caustics dancing on shallow sandbed!
	float c_fade = smoothstep(0.03, 0.22, shallow) * (1.0 - smoothstep(0.9, 2.4, shallow));
	if (c_fade > 0.01) {
		vec2 cuv = p * 0.92 + n.xz * 0.35;
		float c_val = caustics(cuv) * 0.65 + caustics(cuv * 1.45 - vec2(0.3, 0.2) * t) * 0.35;
		bed_col += vec3(0.55, 0.88, 0.80) * c_val * c_fade * 0.62;
	}

	// Subtle chassis occlusion darkening under vehicle when wading
	float occ = 1.0;
	if (axles[0].w + axles[1].w > 0.01) {
		vec2 f = (axles[0].xy - axles[1].xy) * 0.38;
		vec2 offset = p - 0.5 * (axles[0].xy + axles[1].xy);
		vec2 local = vec2(dot(offset, f) * 0.52, dot(offset, vec2(f.y, -f.x)));
		occ = 0.55 + 0.45 * smoothstep(0.35, 1.8, dot(local, local));
	}

	vec3 underwater = mix(scatter, bed_col, transmit) * occ;

	// Fresnel reflection of daylight sky + crisp solar specular glints
	vec3 eye = normalize(CAMERA_POSITION_WORLD - pos);
	vec3 refl_ray = reflect(-eye, n);
	float ndv = max(0.0, dot(n, eye));
	float fresnel = 0.03 + 0.62 * pow(1.0 - ndv, 4.0);
	vec3 sky = daylight(vec3(refl_ray.x, abs(refl_ray.y), refl_ray.z));
	sky = mix(vec3(0.05, 0.20, 0.22), sky, smoothstep(0.02, 0.26, abs(refl_ray.y)));
	float sun_spec = pow(max(dot(refl_ray, SUN), 0.0), 420.0) * 2.6;

	// Animated shoreline lapping foam + tyre wake foam
	float lap = 0.5 + 0.5 * sin(t * 2.2 - h * 18.0 + n1.b * 4.5);
	float shore = (1.0 - smoothstep(0.02, 0.24 + 0.14 * n2.b, h)) * smoothstep(0.002, 0.04, h);
	float foam_tex = smoothstep(0.34, 0.78, n1.a * 0.52 + n3.b * 0.48);
	float foam = clamp(shore * (0.38 + 0.52 * lap) * foam_tex + disturbance * (0.35 + 0.55 * foam_tex), 0.0, 0.88);

	vec3 col = mix(underwater, sky, fresnel * (0.35 + 0.65 * smoothstep(0.0, 0.22, h))) + vec3(1.0, 0.96, 0.84) * sun_spec;
	ALBEDO = mix(col, vec3(0.86, 0.95, 0.96), foam);
	// Soft seamless shoreline contact alpha
	ALPHA = smoothstep(0.0, 0.045, max(depth_real, hint_depth * 0.5));
}
