uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
const vec3 SUN = vec3(0.557,0.766,0.321);

vec3 daylight(vec3 dir) {
	float y = clamp(dir.y,0.0,1.0);
	float sun = max(dot(dir,SUN),0.0);
	vec3 blue = mix(vec3(0.43,0.77,1.04),vec3(0.008,0.145,0.51),1.0-exp(-6.1*y));
	blue += vec3(0.48,0.41,0.29)*pow(sun,8.0);
	vec2 uv = vec2(0.5 + atan(dir.x,-dir.z)*0.15915494,clamp(asin(y)*0.63661977,0.003,0.998));
	vec2 cloud = textureLod(cloud_map,uv,0.0).rg;
	vec3 white = mix(vec3(0.40,0.55,0.74),vec3(1.64,1.57,1.42),cloud.x);
	return mix(blue,white,smoothstep(0.28,1.0,cloud.y)) + vec3(1.0,0.91,0.76)*(pow(sun,250.0)*0.75+smoothstep(0.99991,0.99997,sun)*4.0);
}
