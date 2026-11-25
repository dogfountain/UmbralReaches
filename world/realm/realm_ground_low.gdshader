shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Realm ground, Low tier (LightingQuality.TERRAIN_*: 2 height-blended layers, no parallax). Body: realm_ground.gdshaderinc.
#define GROUND_TIER 0
#define GROUND_COVER   // the weather cover (docs/world_aaa/terrain_surfaces.md, merged 25 Nov)
#include "res://world/realm/realm_ground.gdshaderinc"
