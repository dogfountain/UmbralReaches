shader_type spatial;
// grunt_pbr for two-sided cloth (a shared body's robes, hoods, kilts): both faces drawn, each lit by its own normal (Godot
// turns a back face's normal round when culling is off), so a robe's inside reads as the same cloth, not see-through.
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_disabled;
#define CL_LIFT 1.15
#define AAA_TWO_SIDED
#include "res://core/vfx/char_look.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"   // the weather on them (cover_character)
#include "res://core/enemy/grunt_pbr_body.gdshaderinc"
