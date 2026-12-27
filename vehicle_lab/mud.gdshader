shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The same metre elevations feed Jolt's height maps. Read by position so
// plane UV orientation cannot mirror the tracks.
uniform sampler2D bed : filter_nearest, repeat_disable;
#include "daylight.gdshaderinc"
uniform sampler2D hydrology : filter_nearest, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform float rain = 0.0;
uniform vec3 window;
varying vec3 strata;
varying vec3 soil;
uniform vec4 impacts[8];
uniform float seconds;
varying vec3 water;

float elevation(ivec2 at) {
	return texelFetch(bed, clamp(at, ivec2(0), textureSize(bed,0)-ivec2(1)), 0).r;
}

void vertex() {
	ivec2 size = textureSize(bed,0);
	ivec2 texel = ivec2(round((VERTEX.xz-window.xz)*7.0+vec2(size-1)*0.5));
	bool active_cell = all(greaterThanEqual(texel,ivec2(0))) && all(lessThan(texel,size));
	vec4 climate = active_cell ? texelFetch(hydrology,texel,0) : vec4(0.58,0.0,0.0,COLOR.r);
	float region = round(climate.a*3.0);
	strata = vec3(float(region==1.0),float(region==2.0),float(region==3.0));
	float displacement = active_cell ? elevation(texel) : 0.0;
	VERTEX.y += displacement;
	if (active_cell) {
		float dx = elevation(texel-ivec2(1,0))-elevation(texel+ivec2(1,0));
		float dz = elevation(texel-ivec2(0,1))-elevation(texel+ivec2(0,1));
		NORMAL = normalize(NORMAL/max(0.001,NORMAL.y)+vec3(dx*3.5,0.0,dz*3.5));
	}
	soil = vec3(VERTEX.x,displacement,VERTEX.z);
	water = climate.rgb;
	water.y *= 0.20;
	// Only lift the visual surface inside depressions. Physics still
	// contacts the original, hardened height field beneath the water.
	VERTEX.y += water.y;
}

float hash21(vec2 p) {
	vec3 a = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	a += dot(a, a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	return mix(mix(hash21(cell),hash21(cell+vec2(1,0)),t.x),
		mix(hash21(cell+vec2(0,1)),hash21(cell+vec2(1,1)),t.x),t.y);
}

float cracks(vec2 uv) {
	vec2 id = floor(uv);
	vec2 at = fract(uv);
	vec2 d = vec2(8.0);
	for (int x=-1;x<=1;x++) {
		for (int y=-1;y<=1;y++) {
			vec2 off = vec2(float(x),float(y));
			vec2 v = off + vec2(hash21(id+off),hash21(id+off+12.7))*0.80+0.1-at;
			float r = dot(v,v);
			d = vec2(min(d.x,r),min(d.y,max(d.x,r)));
		}
	}
	float gap = d.y-d.x;
	float aa = max(0.01,fwidth(gap));
	return (1.0-smoothstep(0.005,0.044+0.44*aa,gap))*min(1.0,0.13/aa);
}
void fragment() {
	float mottling = grain(soil.xz * 1.3);
	// Use the lab's existing filtered noise atlas for sub-pixel aggregates.
	float clod = texture(detail,soil.xz*0.092).b;
	float grit = texture(detail,soil.xz*0.44).a;
	float rut = smoothstep(0.002,0.063,-soil.y);
	float ridge = smoothstep(0.002,0.021,soil.y);
	float wet = clamp(0.04+0.84*water.x+rut*0.08+0.37*(mottling-0.5)-0.12*ridge,0.0,1.0);
	vec3 loam = mix(vec3(0.179,0.099,0.046),vec3(0.038,0.018,0.009),wet);
	loam = mix(loam,vec3(0.50,0.32,0.153)*(1.0-0.62*wet),strata.x);
	loam = mix(loam,vec3(0.82,0.9,1.0)*(1.0-0.3*wet),strata.y);
	loam = mix(loam,vec3(0.245,0.138,0.069)*(1.0-0.54*wet),strata.z);
	ALBEDO = loam * (0.42 + clod*0.50 + grit*0.44 + ridge*0.65) * (1.0-rut*0.46);
	ROUGHNESS = clamp(0.94-0.48*wet + (clod-0.5)*0.18,0.25,1.0);
	SPECULAR = 0.25 + 0.20*wet;
	// Small exposed aggregates break up the edge of a thin water film softly.
	float bank = 0.0012 + 0.013 * smoothstep(0.20,0.82,0.38*mottling+0.48*clod+0.14*grit);
	float edge = bank+0.011*clod+0.003*grit;
	float pool = smoothstep(edge*0.06,edge*1.35,water.y);
	float rim = smoothstep(0.0001,0.004,water.y)*(1.0-smoothstep(0.005,0.036,water.y));
	ALBEDO *= 1.0-0.36*rim;
	ROUGHNESS *= 1.0-0.48*rim;
	if (water.z>0.0) {
		float clay = smoothstep(0.0,0.92,water.z) * smoothstep(0.000,0.032+0.012*clod,-soil.y) * (1.0-smoothstep(0.15,0.48,water.x));
		float crack_mask = smoothstep(0.002,0.034+0.014*mottling,-soil.y);
		float fissure = cracks(soil.xz*7.5+clod*0.26+grit*0.04) * crack_mask;
		vec3 dry = vec3(0.28,0.166,0.085)*(0.44+clod*0.3+grit*0.28);
		ALBEDO = mix(ALBEDO,dry*(1.0-0.70*fissure),clay);
		ROUGHNESS = mix(ROUGHNESS,0.96,clay);
	}
	vec3 dirt = vec3(0.5+0.15*(clod-0.5),0.5+0.16*(grit-0.5),1.0);
	NORMAL_MAP = mix(dirt,vec3(0.5,0.5,1.0),pool);
	if (pool > 0.0) {
		vec2 drift = vec2(0.034,-0.019)*TIME;
		vec2 breeze = texture(detail,soil.xz*0.125+drift).rg-0.5;
		vec2 slope = breeze*0.115+0.014*sin(soil.zx*vec2(19.3,27.1)+drift*84.0);
		for (int i=0;i<8;i++) {
			vec4 hit = impacts[i];
			float age = seconds-hit.z;
			if (hit.w>0.0 && age>=0.0 && age<1.05) {
				vec2 delta = soil.xz-hit.xy;
				float dist = length(delta);
				float offset = (dist-age*hit.w)*58.0;
				float ring_env = exp(-0.10*offset*offset)*(1.0-age/1.05);
				slope += delta/max(dist,0.001)*sin(offset)*ring_env*0.38;
			}
		}
		vec3 n = normalize(vec3(slope.x,1.0,slope.y));
		vec3 eye = mat3(INV_VIEW_MATRIX)*VIEW;
		vec3 reflected = reflect(-eye,n);
		vec3 sky = daylight(vec3(reflected.x,abs(reflected.y),reflected.z));
		float glint = 0.030+0.21*pow(1.0-clamp(dot(n,eye),0.0,1.0),3.0);
		EMISSION = sky * pool * glint * (1.0-0.32*rain);
		NORMAL = normalize(mix(NORMAL,mat3(VIEW_MATRIX)*n,pool));
		ALBEDO = mix(ALBEDO,vec3(0.024,0.028,0.024),pool);
		ROUGHNESS = mix(ROUGHNESS,0.29+0.09*rain,pool);
		SPECULAR = mix(SPECULAR,0.12,pool);
	}
}
