shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Realm ground, High tier (LightingQuality.TERRAIN_*: 4 height-blended layers, parallax occlusion near the camera).
// The body is realm_ground.gdshaderinc; realm_ground_medium.gdshader and realm_ground_low.gdshader are the other tiers.
#define GROUND_TIER 2
#include "res://world/realm/realm_ground.gdshaderinc"
