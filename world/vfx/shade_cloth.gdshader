shader_type spatial;
// THE HOLLOW ONE'S CLOTH (core/enemy/shade.gd): its robe, mantle, stole, hood, hood tail and prayer strips, skinned to its rig and
// the Cloth_ spring chains. Baked in Blender (tools/blender/shade_aaa.py): albedo with the tears in its alpha, normal, ORM.
//  - the weather's wind (core/weather/wind.gdshaderinc) ripples the cloth harder toward the hem (UV2.y: 0 at the collar .. 1 at the hem)
//  - the hem frays into smoke: below smoke_from the cloth is eaten by a drifting noise (the fog the Shade sheds comes from there)
//  - the inside of the cloth is near black (the void it wraps); a cold violet rim keeps the silhouette readable at night
//  - `dissolve` (per instance, 0..1): light burns it away from the hem up, with violet-white embers on the burning edge
render_mode cull_disabled, depth_draw_opaque;

#include "res://core/weather/wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 rim_col : source_color = vec3(0.34, 0.16, 0.85);
uniform float rim_energy = 0.55;
uniform vec3 burn_col = vec3(2.2, 0.9, 3.6);
uniform float smoke_from = 0.8;           // UV2.y where the hem starts to fray into smoke
uniform float flutter = 1.0;
uniform float inside_dark = 0.12;         // the back faces: the void it wraps
instance uniform float dissolve = 0.0;
instance uniform vec2 drift = vec2(0.0);  // the Shade's own motion (xz, m/s): the hem trails behind it

varying float hem;
varying vec2 pat;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	hem = clamp(UV2.y, 0.0, 1.0);
	pat = UV2;
	float k = hem * hem * flutter;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 wd = wx_dir();
	float ph = dot(wp.xz, wd) * 0.7 - wind_gust.x * 0.8 + UV2.x * 25.0;
	float amp = (0.05 + 0.2 * wind_strength) * (0.7 + 0.3 * sin(ph)) + 0.25 * wx_shear;
	mat3 to_local = inverse(mat3(MODEL_MATRIX));
	vec3 push = to_local * vec3(wd.x * amp - drift.x * 0.035, 0.0, wd.y * amp - drift.y * 0.035);
	VERTEX += push * k;
	// the ripple: a travelling wave across the cloth, harder in a turbulent wind
	float rip = sin(ph * 1.7 + TIME * (1.6 + 2.0 * wind_strength)) * (0.03 + 0.06 * wind_turbulence + 0.04 * wind_strength);
	VERTEX += NORMAL * rip * k;
	VERTEX.y += sin(TIME * 1.3 + UV2.x * 18.85) * 0.04 * k;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec2 q = vec2(pat.x * 34.0, pat.y * 9.0 - TIME * 0.18);
	float n = vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.1) * 0.4;
	float smoke = smoothstep(smoke_from, 1.0, hem);
	// light burns it from the hem up: the burn line climbs as dissolve rises
	float burn_line = 1.0 - dissolve * 1.35;
	float burn = smoothstep(burn_line, burn_line + 0.22, hem) + dissolve * 0.35;
	float edge = n - (smoke * 0.95 + burn);
	if (a.a < 0.5 || edge < 0.0) {
		discard;
	}
	vec3 orm = texture(orm_tex, UV).rgb;
	float inside = FRONT_FACING ? 1.0 : inside_dark;
	ALBEDO = a.rgb * inside * (1.0 - 0.5 * smoke);
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.6;
	SPECULAR = 0.35;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	float ember = (1.0 - smoothstep(0.0, 0.07, edge)) * step(0.02, dissolve);
	EMISSION = rim_col * rim_energy * fres * inside * (1.0 - 0.6 * hem) + burn_col * ember;
}
