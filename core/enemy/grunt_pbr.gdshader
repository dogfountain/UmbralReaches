shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque;
#define CL_LIFT 1.15
#include "res://core/vfx/char_look.gdshaderinc"
#include "res://core/weather/surface_cover.gdshaderinc"   // the weather on them (cover_character)
#include "res://core/enemy/grunt_pbr_body.gdshaderinc"
