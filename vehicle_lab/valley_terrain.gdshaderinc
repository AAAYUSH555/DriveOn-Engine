// Static island and streamed contact window use the same world-space materials.
uniform vec2 bog_center;
uniform sampler2D island_height : filter_nearest, repeat_disable;

#include "daylight.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_grass_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_sand_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_sand_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cliff_nrm : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D base_bed : filter_nearest, repeat_disable;
uniform sampler2D bed : filter_nearest, repeat_disable;
uniform sampler2D hydrology : filter_nearest, repeat_disable;
uniform sampler2D trail_mask : filter_linear, repeat_disable;

uniform vec3 window = vec3(18.0, 0.0, -30.0);
uniform vec2 win_half = vec2(10.5, 10.5);
#ifdef STREAMED_GROUND
const bool is_patch = true;
#else
const bool is_patch = false;
#endif
uniform float rain = 0.0;
uniform float seconds = 0.0;
uniform vec4 impacts[8];

varying vec3 wp;
uniform sampler2D river_level : filter_linear, repeat_disable;
varying float shore_height;
varying vec3 wnorm;
varying vec3 soil;
varying vec3 water;
varying float surf_id;
varying float patch_edge;

float elevation(ivec2 at) {
	return texelFetch(bed, clamp(at, ivec2(0), textureSize(bed, 0) - ivec2(1)), 0).r;
}

float base_elev(ivec2 at) {
	return texelFetch(base_bed, clamp(at, ivec2(0), textureSize(base_bed, 0) - ivec2(1)), 0).r;
}

// Follow the coarse mesh triangle at the outer edge. The outer skirt
// sits below it, preventing a gap or coincident faces as the window moves.
float island_surface(vec2 p) {
	vec2 coord = clamp((p/220.0+0.5)*160.0,vec2(0.0),vec2(159.9999));
	ivec2 cell = ivec2(coord);
	vec2 f = fract(coord);
	float b = texelFetch(island_height,cell+ivec2(1,0),0).r;
	float c = texelFetch(island_height,cell+ivec2(0,1),0).r;
	if (f.x+f.y<=1.0) {
		float a = texelFetch(island_height,cell,0).r;
		return a*(1.0-f.x-f.y)+b*f.x+c*f.y;
	}
	float d = texelFetch(island_height,cell+ivec2(1),0).r;
	return d*(f.x+f.y-1.0)+b*(1.0-f.y)+c*(1.0-f.x);
}

void vertex() {
	vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	#ifdef STREAMED_GROUND
		ivec2 size = textureSize(bed, 0);
		vec2 local_xz = VERTEX.xz;
		ivec2 texel = ivec2(round(local_xz * 7.0 + vec2(size - 1) * 0.5));
		bool active_cell = all(greaterThanEqual(texel, ivec2(0))) && all(lessThan(texel, size));
		float b_y = active_cell ? base_elev(texel) : 0.0;
		float disp = active_cell ? elevation(texel) : 0.0;
		vec4 clim = active_cell ? texelFetch(hydrology, texel, 0) : vec4(0.18, 0.0, 0.0, 1.0);
		vec2 edge_d = max(vec2(0.0), win_half - abs(local_xz));
		float taper = smoothstep(0.0, 1.8, min(edge_d.x, edge_d.y));
		patch_edge = smoothstep(0.0, 2.4, min(edge_d.x, edge_d.y));
		disp *= taper;
		float margin = min(edge_d.x,edge_d.y);
		if (margin<2.0) {
			b_y = mix(island_surface(world_v.xz), b_y, smoothstep(0.58,2.0,margin));
			b_y -= 0.36*(1.0-smoothstep(0.0,0.52,margin));
		}
		VERTEX.y = b_y + disp;
		if (active_cell) {
			float bdx = base_elev(texel - ivec2(1, 0)) - base_elev(texel + ivec2(1, 0));
			float bdz = base_elev(texel - ivec2(0, 1)) - base_elev(texel + ivec2(0, 1));
			float dx = (elevation(texel - ivec2(1, 0)) - elevation(texel + ivec2(1, 0))) * taper;
			float dz = (elevation(texel - ivec2(0, 1)) - elevation(texel + ivec2(0, 1))) * taper;
			NORMAL = normalize(vec3((bdx + dx) * 3.5, 1.0, (bdz + dz) * 3.5));
		}
		soil = vec3(world_v.x, disp, world_v.z);
		water = clim.rgb;
		water.y *= 0.20 * taper;
		surf_id = round(clim.a * 3.0);
		VERTEX.y += water.y;
		wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#else
		wp = world_v;
		soil = vec3(world_v.x, 0.0, world_v.z);
		water = vec3(0.0, 0.0, 0.0);
		surf_id = 3.0;
		patch_edge = 0.0;
#endif
	shore_height = wp.y - textureLod(river_level,(wp.xz/1.375+vec2(80.5))/161.0,0.0).r;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	a += dot(a, a.yzx + 33.33);
	return fract((a.x + a.y) * a.z);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash21(cell), hash21(cell + vec2(1, 0)), t.x),
		mix(hash21(cell + vec2(0, 1)), hash21(cell + vec2(1, 1)), t.x), t.y);
}

float cracks(vec2 uv) {
	vec2 id = floor(uv);
	vec2 at = fract(uv);
	vec2 d = vec2(8.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 off = vec2(float(x), float(y));
			vec2 v = off + vec2(hash21(id + off), hash21(id + off + 12.7)) * 0.80 + 0.1 - at;
			float r = dot(v, v);
			d = vec2(min(d.x, r), min(d.y, max(d.x, r)));
		}
	}
	float gap = d.y - d.x;
	float aa = max(0.01, fwidth(gap));
	return (1.0 - smoothstep(0.005, 0.044 + 0.44 * aa, gap)) * min(1.0, 0.13 / aa);
}

void fragment() {
#ifndef STREAMED_GROUND
	{
		vec2 rel = abs(wp.xz - window.xz);
		if (rel.x < win_half.x - 0.55 && rel.y < win_half.y - 0.55) {
			discard;
		}
	}
#endif

	vec2 p = wp.xz;
	vec4 a = texture(detail, p * 0.075);
	vec4 b = texture(detail, p * 0.019);
	vec4 c = texture(detail, p * 0.42);
	float mottle = grain(p * 0.85);
	float clod = a.b;
	float grit = c.a;

	// Identical trail_mask lookup on BOTH static island AND mud hollow patch!
	vec2 uv_p = clamp(wp.xz / 220.0 + 0.5, vec2(0.0), vec2(1.0));
	float t_raw = texture(trail_mask, uv_p).r;
	float t_edge = clamp(t_raw + (a.b - 0.5) * 0.46 + (c.a - 0.5) * 0.20, 0.0, 1.0);
	float t_w = smoothstep(0.08, 0.84, t_edge);

	// Organic noise-warped radial mud bog mask around (18, -30) — ZERO straight rectangle cutoff!
	vec2 bog_rel = (wp.xz - bog_center) / vec2(8.6, 7.2);
	float bog_n = (a.b - 0.5) * 0.44 + (b.b - 0.5) * 0.24 + (grit - 0.5) * 0.14;
	float bog_mask = (1.0 - smoothstep(0.42, 1.02, length(bog_rel) + bog_n));

	float w_sand = 1.0 - smoothstep(0.10,1.02 + (a.b - 0.5) * 0.62, shore_height);
	float w_cliff = smoothstep(0.19, 0.44, 1.0 - wnorm.y + (b.b - 0.5) * 0.16);
	// Explicit screen gradients keep the mip selection stable on blend edges.
	vec3 gx = dFdx(wp);
	vec3 gy = dFdy(wp);

	vec3 grass_col = vec3(0.0);
	vec3 g_nrm = vec3(0.0);
	if (w_sand < 1.0 && w_cliff < 1.0) {
		// Dual-scale anti-tiling PBR samples (breaks up repetition cleanly on Intel UHD!)
		vec2 g_uv1 = p * 0.145;
		vec2 g_uv2 = p * 0.041 + vec2(0.37, 0.61);
		vec3 g_raw = mix(textureGrad(tex_grass_alb, g_uv1, gx.xz * 0.145, gy.xz * 0.145).rgb, textureGrad(tex_grass_alb, g_uv2, gx.xz * 0.041, gy.xz * 0.041).rgb, 0.36);
		g_nrm = normalize(mix(textureGrad(tex_grass_nrm, g_uv1, gx.xz * 0.145, gy.xz * 0.145).rgb, textureGrad(tex_grass_nrm, g_uv2, gx.xz * 0.041, gy.xz * 0.041).rgb, 0.32));

		// Calibrated deep tropical jungle emerald-olive turf (matches palm canopy & rocks, zero neon lawn!)
		float meadow = smoothstep(0.22, 0.80, b.b * 0.62 + a.b * 0.38);
		vec3 lush_tint = mix(vec3(0.22, 0.42, 0.13), vec3(0.46, 0.60, 0.22), meadow);
		grass_col = g_raw * lush_tint * 0.88 + vec3(0.012, 0.032, 0.006);
	}

	vec3 sand_col = vec3(0.0);
	vec3 s_nrm = vec3(0.0);
	vec3 dirt_col = vec3(0.0);
	if ((w_sand > 0.0 || t_w > 0.0) && w_cliff < 1.0) {
		// Warm coral beach sand + scattered pebbles
		vec2 s_uv1 = p * 0.165;
		vec2 s_uv2 = p * 0.052 + vec2(0.19, 0.43);
		vec3 s_raw = mix(textureGrad(tex_sand_alb, s_uv1, gx.xz * 0.165, gy.xz * 0.165).rgb, textureGrad(tex_sand_alb, s_uv2, gx.xz * 0.052, gy.xz * 0.052).rgb, 0.34);
		s_nrm = normalize(mix(textureGrad(tex_sand_nrm, s_uv1, gx.xz * 0.165, gy.xz * 0.165).rgb, textureGrad(tex_sand_nrm, s_uv2, gx.xz * 0.052, gy.xz * 0.052).rgb, 0.32));
		sand_col = s_raw * vec3(0.98, 0.84, 0.62) * 0.72;

		// Warm sun-baked tropical earth & gravel trail (blends naturally into grass shoulders!)
		dirt_col = s_raw * vec3(0.72, 0.50, 0.30) * (0.82 + 0.28 * clod);
		// Subtle worn twin track darkening where dirt meets trail noise
		float track_var = smoothstep(0.24, 0.82, grain(p * 0.45 + vec2(a.b * 0.6, b.b * 0.6)));
		dirt_col *= mix(0.84, 1.08, track_var);
	}

	vec3 cliff_col = vec3(0.0);
	vec3 c_nrm = vec3(0.0);
	if (w_cliff > 0.0) {
		// Triplanar stratified volcanic cliff rock (dark basalt + warm ochre)
		vec3 wt = wnorm * wnorm;
		wt *= wt;
		wt /= max(0.001, dot(wt, vec3(1.0)));
		vec3 c_alb = textureGrad(tex_cliff_alb, wp.zy * 0.09, gx.zy * 0.09, gy.zy * 0.09).rgb * wt.x +
		             textureGrad(tex_cliff_alb, wp.xy * 0.09, gx.xy * 0.09, gy.xy * 0.09).rgb * wt.z +
		             textureGrad(tex_cliff_alb, wp.xz * 0.09, gx.xz * 0.09, gy.xz * 0.09).rgb * wt.y;
		cliff_col = c_alb * vec3(0.70, 0.66, 0.58);
		c_nrm = normalize(textureGrad(tex_cliff_nrm, wp.zy * 0.09, gx.zy * 0.09, gy.zy * 0.09).rgb * wt.x +
		                       textureGrad(tex_cliff_nrm, wp.xy * 0.09, gx.xy * 0.09, gy.xy * 0.09).rgb * wt.z +
		                       textureGrad(tex_cliff_nrm, wp.xz * 0.09, gx.xz * 0.09, gy.xz * 0.09).rgb * wt.y);
	}

	float rut = smoothstep(0.002, 0.062, -soil.y) * patch_edge;
	float ridge = smoothstep(0.002, 0.022, soil.y) * patch_edge;

	// Mud darkness only lives inside the organic bog_mask or carved ruts (NEVER as a sliding square tint!)
	float saturation = mix(0.58,water.x,patch_edge);
	float mud_wet = clamp(saturation * bog_mask + rut * 0.38, 0.0, 1.0);
	vec3 mud_col = mix(vec3(0.155, 0.092, 0.044), vec3(0.042, 0.024, 0.012), clamp(0.22 + 0.78 * mud_wet, 0.0, 1.0));
	mud_col *= (0.76 + 0.38 * clod + 0.22 * grit);

	float wet_shore = 1.0 - smoothstep(-0.08, 0.30 + (a.b - 0.5) * 0.16, shore_height);
	float wet = max(wet_shore, max(mud_wet * 0.92, rain * 0.62));

	vec3 base_col = mix(grass_col, sand_col, w_sand);
	vec3 nrm = mix(g_nrm, s_nrm, w_sand);

	// Blend dirt trail organically across grass & lightly across sand
	float trail_blend = t_w * (1.0 - w_sand * 0.58) * (1.0 - w_cliff * 0.75);
	base_col = mix(base_col, dirt_col, trail_blend);
	nrm = mix(nrm, s_nrm, trail_blend * 0.75);

	// Blend organic mud bog smoothly over trail & surrounding soil
	float mud_blend = clamp(max(bog_mask * 0.92, rut * (1.0-smoothstep(0.0,1.0,surf_id))), 0.0, 1.0) * (1.0 - w_cliff * 0.7);
	base_col = mix(base_col, mud_col, mud_blend);

	// Triplanar volcanic rock cliffs
	base_col = mix(base_col, cliff_col, w_cliff);
	nrm = mix(nrm, c_nrm, w_cliff);

	// Submerged lagoon floor tint
	float under = 1.0 - smoothstep(-0.26, 0.02, shore_height);
	base_col = mix(base_col, mix(vec3(0.07, 0.20, 0.16), vec3(0.28, 0.33, 0.20), clod), under * 0.62);

	ALBEDO = base_col * (0.86 + 0.22 * mottle + ridge * 0.22) * (1.0 - wet * 0.30 - rut * 0.24);
	ROUGHNESS = clamp(0.92 - 0.48 * wet + (clod - 0.5) * 0.14, 0.22, 1.0);
	SPECULAR = 0.20 + 0.22 * wet;

#ifdef STREAMED_GROUND
	// Feathered sun-baked clay cracks inside dried mud ruts
	if (is_patch && water.z > 0.0 && bog_mask > 0.05) {
		float clay = smoothstep(0.0, 0.92, water.z) * smoothstep(0.000, 0.032 + 0.012 * clod, -soil.y) * (1.0 - smoothstep(0.15, 0.48, water.x)) * bog_mask;
		float crack_mask = smoothstep(0.002, 0.034 + 0.014 * mottle, -soil.y);
		float fissure = cracks(soil.xz * 7.5 + clod * 0.26 + grit * 0.04) * crack_mask;
		vec3 dry_clay = vec3(0.26, 0.16, 0.08) * (0.48 + clod * 0.30 + grit * 0.24);
		ALBEDO = mix(ALBEDO, dry_clay * (1.0 - 0.68 * fissure), clay);
		ROUGHNESS = mix(ROUGHNESS, 0.96, clay);
	}

	// Shallow muddy rain puddles with live concentric wheel ripple rings!
	float bank = 0.0012 + 0.013 * smoothstep(0.20, 0.82, 0.38 * mottle + 0.48 * clod + 0.14 * grit);
	float edge = bank + 0.011 * clod + 0.003 * grit;
	float pool = is_patch ? smoothstep(edge * 0.06, edge * 1.35, water.y) * patch_edge * smoothstep(0.05, 0.45, bog_mask + rut) : 0.0;
	if (pool > 0.0) {
		vec2 drift = vec2(0.034, -0.019) * TIME;
		vec2 breeze = texture(detail, soil.xz * 0.14 + drift).rg - 0.5;
		vec2 breeze2 = texture(detail, soil.xz * 0.31 - drift * 1.4).rg - 0.5;
		vec2 slope = breeze * 0.11 + breeze2 * 0.05;
		for (int i = 0; i < 8; i++) {
			vec4 hit = impacts[i];
			float age = seconds - hit.z;
			if (hit.w > 0.0 && age >= 0.0 && age < 1.05) {
				vec2 delta = soil.xz - hit.xy;
				float dist = length(delta);
				float offset = (dist - age * hit.w) * 58.0;
				float ring_env = exp(-0.10 * offset * offset) * (1.0 - age / 1.05);
				slope += delta / max(dist, 0.001) * sin(offset) * ring_env * 0.38;
			}
		}
		vec3 n = normalize(vec3(slope.x, 1.0, slope.y));
		vec3 eye = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 reflected = reflect(-eye, n);
		// Subtle dark wet-earth reflection (no checkerboard waves, no milky PBR specular slab!)
		vec3 sky = min(daylight(vec3(reflected.x, abs(reflected.y), reflected.z)), vec3(0.65)) * 0.24;
		float fresnel = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 3.6);
		float glint = 0.010 + 0.095 * fresnel;
		float sun_spec = pow(max(dot(reflected, SUN), 0.0), 220.0) * 0.65;
		EMISSION = (sky * glint + vec3(1.0, 0.94, 0.80) * sun_spec) * pool * (1.0 - 0.35 * rain);
		NORMAL = normalize(mix(NORMAL, mat3(VIEW_MATRIX) * n, pool));
		vec3 murky = mix(vec3(0.036, 0.024, 0.012), vec3(0.062, 0.041, 0.020), clod * 0.65 + mottle * 0.35);
		ALBEDO = mix(ALBEDO, murky, pool * 0.72);
		ROUGHNESS = mix(ROUGHNESS, 0.27 + 0.10 * rain, pool);
		SPECULAR = mix(SPECULAR, 0.14, pool);
	} else {
		NORMAL_MAP = nrm;
		NORMAL_MAP_DEPTH = 0.85;
	}
#else
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.85;
#endif
}
