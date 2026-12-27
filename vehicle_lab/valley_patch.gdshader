shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define STREAMED_GROUND
#include "valley_terrain.gdshaderinc"
