shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable;
uniform int kind = 0;
varying vec3 wp;
varying vec3 geom;
void vertex() {geom = NORMAL;wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 p = wp.xz + wp.y*vec2(0.39,0.83);
	vec4 a = texture(detail,p*0.084);
	vec4 b = texture(detail,p*0.013);
	vec4 c = texture(detail,p*0.58);
	float field = a.b*0.36 + b.b*0.54 + c.a*0.10;
	vec3 ground = mix(vec3(0.044,0.108,0.027),vec3(0.23,0.36,0.058),smoothstep(0.27,0.76,field));
	float grit = c.a-0.5;
	float wet = 0.;
	if (kind == 1) {
		vec3 grass = ground;
		float fringe = smoothstep(21.0,24.0+a.b*2.0,wp.x);
		float waterline = 1.0-smoothstep(-0.067,0.0,wp.y);
		float sand = max(waterline,smoothstep(-0.10,0.007,-wp.y+0.13*(a.b-0.5)));
		ground = mix(vec3(0.31,0.207,0.119),mix(ground,vec3(0.59,0.462,0.253),sand),fringe);
		ground = mix(ground,mix(vec3(0.059,0.16,0.099),vec3(0.264,0.35,0.182),a.b*0.75+c.a*0.25),waterline);
		float border = min(min(-62.0-wp.z,wp.z+102.0),62.5-wp.x);
		ground = mix(ground,grass,(1.0-smoothstep(0.,5.4,border+(b.a-0.5)*1.35))*smoothstep(22.5,24.0,wp.x));
		wet = waterline;
	} else if (kind == 2) {
		vec3 weight = pow(abs(geom),vec3(4.0));
		weight /= max(0.001,dot(weight,vec3(1.0)));
		vec2 tc = texture(detail,wp.zy*0.038).ba * weight.x + texture(detail,wp.xy*0.038).ba * weight.z + texture(detail,wp.xz*0.035).ba*weight.y;
		float cliff = smoothstep(0.18,0.51,1.0-geom.y + 0.37*(tc.x-0.5)+0.18*(tc.y-0.5));
		ground = mix(vec3(0.026,0.082,0.032),vec3(0.195,0.36,0.047),tc.x);
		a.b = tc.x; b.a = tc.y; grit = 0.0;
		ground = mix(ground * COLOR.rgb, mix(vec3(0.059,0.081,0.069),vec3(0.30,0.275,0.219),a.b),cliff);
	} else if (kind == 3) {
		ground = mix(vec3(0.165,0.159,0.127),vec3(0.61,0.55,0.43),field) * COLOR.rgb;
		wet = 1.0-smoothstep(-0.04,0.20,wp.y);
	} else if (kind == 4) {
		ground = vec3(0.095,0.109,0.114)*(0.89+0.22*b.b);
	} else if (kind == 5) {
		ground = vec3(0.37,0.22,0.112);
	}
	ALBEDO = ground*(0.62+0.48*a.b+0.27*b.a+grit*0.62)*(1.0-0.23*wet);
	ROUGHNESS = 0.89-wet*0.49;
	NORMAL_MAP = vec3(0.5+(c.xy-0.5)*0.21,1.0);
}
