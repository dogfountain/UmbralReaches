shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Realm ground, Medium tier (LightingQuality.TERRAIN_*: 3 height-blended layers, no parallax). Body: realm_ground.gdshaderinc.
#define GROUND_TIER 1
#include "res://world/realm/realm_ground.gdshaderinc"
