shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 wind_fall;
uniform vec3 relative_velocity;
uniform float seconds;
void vertex() {
	vec3 anchor = CAMERA_POSITION_WORLD;
	vec3 span = vec3(26.0,11.0,26.0);
	vec3 p = mod(VERTEX+wind_fall*seconds-anchor+span*0.5,span)-span*0.5;
	p -= relative_velocity*(0.014*UV.y);
	p += INV_VIEW_MATRIX[0].xyz*0.010*(UV.x-0.5);
	POSITION = PROJECTION_MATRIX*vec4(mat3(VIEW_MATRIX)*p,1.0);
}
void fragment() {
	ALBEDO = vec3(0.63,0.79,0.89);
	ALPHA = 0.34*(1.0-abs(UV.y*2.0-1.0));
}
