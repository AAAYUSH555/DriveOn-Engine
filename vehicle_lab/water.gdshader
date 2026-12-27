shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
#include "daylight.gdshaderinc"
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform vec4 axles[2];
uniform float wake = 0.0;
uniform vec2 travel;
varying vec3 pos;
varying float depth;

void vertex(){
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	depth = UV.x;
}

void fragment(){
	vec2 p = pos.xz;
	float t = TIME;
	vec4 n1 = texture(detail,p*vec2(0.16,0.34)+vec2(0.014,-0.026)*t);
	vec4 n2 = texture(detail,p.yx*vec2(0.12,-0.079)+vec2(0.011,0.018)*t);
	vec2 slope = n1.xy + n2.yx - 1.0;
	float h = depth + (n2.b-0.5)*0.030;
	float disturbance = 0.0;
	if (wake > 0.01) {
		for (int i=0; i<2; i++) {
			vec2 v = p - axles[i].xy;
			float back = clamp(-dot(v,travel),0.0,2.7);
			float width = abs(dot(v,vec2(-travel.y,travel.x)));
			float dist = abs(width - axles[i].z - back*0.31);
			dist += abs(dot(v,travel)+back);
			disturbance += axles[i].w * (1.0-smoothstep(0.02,0.36,dist))*(1.0-back*0.37);
		}
		disturbance *= wake;
	}
	vec3 n = normalize(vec3(slope.x, 5.8, slope.y) + vec3(slope.y,0.0,-slope.x)*disturbance*4.0);
	vec3 eye = normalize(CAMERA_POSITION_WORLD-pos);
	vec3 ray = reflect(-eye,n);
	float grazing = 1.0-max(0.0,dot(n,eye));
	float fresnel = 0.035+0.36*pow(grazing,4.0);
	vec3 sky = daylight(vec3(ray.x,abs(ray.y),ray.z));
	sky = mix(vec3(0.041,0.17,0.14),sky,smoothstep(0.02,0.24,abs(ray.y)));
	float deep = smoothstep(0.23,0.98,h);
	vec3 body = mix(vec3(0.003,0.44,0.343),vec3(0.001,0.078,0.29),deep);
	body *= 0.88+0.23*n2.b;
	// Reduce sky light under the chassis, even at rest.
	if (axles[0].w + axles[1].w > 0.01) {
		vec2 f = (axles[0].xy-axles[1].xy)*0.36;
		vec2 offset = p - 0.5*(axles[0].xy+axles[1].xy);
		vec2 local = vec2(dot(offset,f)*0.52,dot(offset,vec2(f.y,-f.x)));
		body *= 0.43+0.57*smoothstep(0.34,1.68,dot(local,local));
	}
	float sun = pow(max(dot(ray,SUN),0.0),480.0);
	float wash = smoothstep(0.01,0.04,h)*(1.0-smoothstep(0.033,0.083,h));
	float foam = clamp((wash*0.62+disturbance)*smoothstep(0.37,0.73,n1.a*0.56+n2.b*0.44),0.,1.);
	vec3 col = mix(body,sky,fresnel)+vec3(1.0,0.96,0.83)*sun*2.3;
	ALBEDO = mix(col,vec3(0.87,1.0,1.0),foam);
	ALPHA = smoothstep(0.0,0.032,h)*clamp(0.08+smoothstep(0.0,0.32,h)*0.68+deep*0.23+fresnel+foam*0.6,0.0,1.0);
}
