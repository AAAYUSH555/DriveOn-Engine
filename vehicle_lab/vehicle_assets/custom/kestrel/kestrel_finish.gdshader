shader_type spatial;
uniform sampler2D grit : source_color, repeat_enable, filter_linear_mipmap;
// AAA automotive dual-lobe metallic clearcoat with grounded off-road dust/grit weathering.
uniform vec3 u_paint_color : source_color = vec3(0.018, 0.22, 0.115);
uniform vec3 u_fresnel_color : source_color = vec3(0.075, 0.48, 0.26);
uniform float u_metallic : hint_range(0.0, 1.0) = 0.72;
uniform float u_roughness : hint_range(0.05, 0.8) = 0.14;
uniform float u_clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float u_clearcoat_roughness : hint_range(0.02, 0.4) = 0.036;
uniform float u_flake_strength : hint_range(0.0, 1.0) = 0.62;

varying vec3 local;
varying vec3 facing;

float _kestrel_flake_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	// Convert baked mm Blender Z-up vertices back to meter-space Y-up so dirt/grit matches Astra 6.3 Lab.gd
	vec3 m = vec3(VERTEX.x, VERTEX.z, -VERTEX.y) * 0.001;
	local = vec3(m.x, m.y - 0.995, m.z);
	facing = normalize(vec3(NORMAL.x, NORMAL.z, -NORMAL.y));
}

void fragment() {
	vec3 blend = pow(abs(facing), vec3(4.0));
	blend /= max(dot(blend, vec3(1.0)), 0.001);
	vec3 p = local * 1.8;
	float grain = texture(grit, p.yz).g * blend.x + texture(grit, p.xz).g * blend.y + texture(grit, p.xy).g * blend.z;
	float dust = texture(grit, vec2(local.z + local.x * 0.6, local.y - local.x * 0.45) * 0.7).r;
	// Keep upper hood/fenders/roof clean so metallic clearcoat gleams while lower sills catch grit.
	float grit_level = clamp(0.18 + 0.56 * dust + 1.15 * grain - local.y * 1.55, 0.0, 1.0);
	float soil = smoothstep(0.42, 0.92, grit_level);

	// Grounded underbody, sill & wheel-arch cavity AO (zero extra draw calls!)
	float sill_ao = smoothstep(-0.62, -0.04, local.y);
	float arch_f = length(vec2(abs(local.z - 1.38) * 1.15, (local.y + 0.28) * 1.25));
	float arch_r = length(vec2(abs(local.z + 1.38) * 1.15, (local.y + 0.28) * 1.25));
	float arch_ao = smoothstep(0.42, 0.86, min(arch_f, arch_r));
	float under_ao = smoothstep(0.05, 0.55, abs(facing.y) * 0.4 + max(0.0, facing.y + 0.45));
	float cavity_ao = clamp(mix(0.44, 1.0, sill_ao) * mix(0.56, 1.0, arch_ao) * mix(0.52, 1.0, under_ao), 0.28, 1.0);

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float inv_f = max(1e-4, 1.0 - ndotv);
	float flop = pow(inv_f, 3.0);

	// Fine sub-millimetre automotive metallic flake (no blocky grid squares up close!)
	float f_fade = 1.0 - smoothstep(0.0025, 0.014, length(fwidth(local)));
	float fh = _kestrel_flake_hash(floor(local * 1250.0));
	float fh_m = _kestrel_flake_hash(floor(local * 720.0) + 13.7);
	float glint = (smoothstep(0.84, 0.995, fh) * 0.24 + smoothstep(0.90, 0.995, fh_m) * 0.14) * u_flake_strength * f_fade * (1.0 - soil);

	vec3 base_core = u_paint_color * mix(1.0, 0.78, u_metallic * (1.0 - flop));
	vec3 metallic_paint = mix(base_core, u_fresnel_color, clamp(flop * 0.70, 0.0, 0.85));
	metallic_paint += u_fresnel_color * (glint * (0.35 + 0.45 * ndotv));

	vec3 soil_col = vec3(0.115, 0.082, 0.056) * (0.68 + grain * 2.1);
	ALBEDO = mix(metallic_paint, soil_col, soil);

	// Geometric specular anti-aliasing keeps rounded fenders razor-smooth without flickering.
	float variance = min(0.024, 0.14 * (dot(dFdx(NORMAL), dFdx(NORMAL)) + dot(dFdy(NORMAL), dFdy(NORMAL))));
	float coat_fres = mix(0.44, 0.98, pow(inv_f, 4.0));
	float base_r = clamp(u_roughness + grain * 0.035 - glint * 0.04, 0.08, 0.65);
	METALLIC = mix(u_metallic, 0.0, soil);
	SPECULAR = mix(0.62, 0.32, soil);
	ROUGHNESS = mix(sqrt(base_r * base_r + variance), 0.86, soil);
	CLEARCOAT = u_clearcoat * coat_fres * (1.0 - soil) * mix(0.42, 1.0, cavity_ao);
	CLEARCOAT_ROUGHNESS = mix(sqrt(u_clearcoat_roughness * u_clearcoat_roughness + variance * 0.6), 0.52, soil);
	AO = cavity_ao;
	AO_LIGHT_AFFECT = 0.68;
}
