shader_type sky;
#include "daylight.gdshaderinc"
uniform float shower = 0.0;
void sky() {
	vec3 daylight_color = EYEDIR.y < 0.0 ? mix(vec3(0.16,0.22,0.16),vec3(0.59,0.855,1.04),exp(EYEDIR.y*8.0)) : daylight(EYEDIR);
	vec3 haze = vec3(0.32,0.42,0.53) * (0.87+0.24*daylight_color.g);
	COLOR = mix(daylight_color,haze,0.68*shower);
}
