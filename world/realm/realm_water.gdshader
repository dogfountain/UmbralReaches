shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, ambient_light_disabled;
// The pools, the lake, the river and the falls' pool (core/world/realm/realm_land.gd, art/materials/realm_ground_water.tres): the
// body is world/realm/realm_water.gdshaderinc. This is the Low tier's draw; Medium and High draw realm_water_ssr.gdshader (the same
// body with the scene's reflection: it reads the screen), swapped in by core/world/realm/water_flow.gd.
#include "res://world/realm/realm_water.gdshaderinc"
