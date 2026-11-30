shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Realm ground, High tier, with the look-dev switches (dbg_skip: drop a library layer; dbg_view: the heaviest layer in a false
// colour). Not shipped in any tier (30 Nov, the visuals audit LL-39); zz/free_shots swaps it in for its --var views.
#define GROUND_TIER 2
#define GROUND_COVER
#define GROUND_DEBUG
#include "res://world/realm/realm_ground.gdshaderinc"
