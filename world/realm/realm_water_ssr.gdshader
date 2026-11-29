shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, ambient_light_disabled;
// The realm water with the scene's reflection (Medium and High: core/world/realm/water_flow.gd swaps it in). Body:
// world/realm/realm_water.gdshaderinc, the reflection under WATER_SSR.
#define WATER_SSR
#include "res://world/realm/realm_water.gdshaderinc"
